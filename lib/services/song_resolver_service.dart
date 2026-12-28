import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../domain/models.dart';
import 'media_link_parser.dart';

/// Optional self-hosted Dotaro Tier 3 Private Audio Server configuration.
/// When configured, Dotaro streams native RFC 7233 HTTP 206 AAC `.m4a` audio
/// straight into iOS `AVPlayer` / Android `MediaPlayer` for ad-free Lock Screen
/// cover art, live scrubbing, AirPods Prev/Next, and screen-off playback.
@immutable
class AudioServerConfig {
  const AudioServerConfig({
    this.url = '',
    this.token = '',
  });

  final String url;
  final String token;

  String get normalizedBaseUrl {
    var trimmed = url.trim();
    if (trimmed.isEmpty) return '';
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'https://$trimmed';
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  bool get isConfigured => normalizedBaseUrl.isNotEmpty;

  String? get authHeader {
    final t = token.trim();
    return t.isEmpty ? null : 'Bearer $t';
  }

  Map<String, String> get headers {
    final auth = authHeader;
    return {
      'Authorization': ?auth,
    };
  }
}

@immutable
class AudioServerHealth {
  const AudioServerHealth({
    required this.ok,
    required this.message,
    this.ytDlpVersion,
    this.cookiesConfigured = false,
  });

  final bool ok;
  final String message;
  final String? ytDlpVersion;
  final bool cookiesConfigured;
}

@immutable
class ResolvedSongTrack {
  const ResolvedSongTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.platform,
    required this.sourceUrl,
    this.artworkUrl,
    this.durationSeconds = 0,
    this.streamUrl,
    this.authHeader,
    this.youtubeVideoId,
    this.fallbackYoutubeIds = const [],
    this.searchQuery,
    this.usedPrivateServer = false,
  });

  final String id;
  final String title;
  final String artist;
  final FocusMediaPlatform platform;
  final String sourceUrl;
  final String? artworkUrl;
  final double durationSeconds;
  final String? streamUrl;
  final String? authHeader;
  final String? youtubeVideoId;
  final List<String> fallbackYoutubeIds;
  final String? searchQuery;
  final bool usedPrivateServer;

  bool get hasDirectStream => streamUrl != null && streamUrl!.isNotEmpty;

  ResolvedSongTrack copyWith({
    String? title,
    String? artist,
    String? artworkUrl,
    double? durationSeconds,
    String? streamUrl,
    bool clearStreamUrl = false,
    String? authHeader,
    bool clearAuthHeader = false,
    String? youtubeVideoId,
    List<String>? fallbackYoutubeIds,
    bool? usedPrivateServer,
  }) =>
      ResolvedSongTrack(
        id: id,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        platform: platform,
        sourceUrl: sourceUrl,
        artworkUrl: artworkUrl ?? this.artworkUrl,
        durationSeconds: durationSeconds ?? this.durationSeconds,
        streamUrl: clearStreamUrl ? null : (streamUrl ?? this.streamUrl),
        authHeader: clearAuthHeader ? null : (authHeader ?? this.authHeader),
        youtubeVideoId: youtubeVideoId ?? this.youtubeVideoId,
        fallbackYoutubeIds: fallbackYoutubeIds ?? this.fallbackYoutubeIds,
        searchQuery: searchQuery,
        usedPrivateServer: usedPrivateServer ?? this.usedPrivateServer,
      );
}

@immutable
class SongResolveResult {
  const SongResolveResult({
    required this.tracks,
    this.useInlineWebView = false,
    this.usedPrivateServer = false,
    this.note,
  });

  final List<ResolvedSongTrack> tracks;
  final bool useInlineWebView;
  final bool usedPrivateServer;
  final String? note;
}

class _YtSearchCandidate {
  const _YtSearchCandidate({
    required this.videoId,
    required this.title,
    required this.artist,
    required this.durationSeconds,
    required this.artworkUrl,
  });

  final String videoId;
  final String title;
  final String artist;
  final double durationSeconds;
  final String artworkUrl;
}

/// Dotaro 2-Tier Audio Resolver:
/// - **Tier 3 (Optional Private Audio Server):** When configured in Settings,
///   resolves YouTube & Spotify-matched tracks through the user's private
///   `dotaro_audio_server` -> streams native RFC 7233 HTTP 206 AAC `.m4a`
///   directly into iOS `AVPlayer` / Android `MediaPlayer` with full Lock Screen
///   cover artwork, scrubbing, AirPods Prev/Next, ad-free & screen-off support.
/// - **Tier 1 (Zero-Setup Full-Length In-App Player):** Works out of the box
///   with ZERO server and ZERO login:
///   - Reads full Spotify tracks, albums, & playlists and matches each track to
///     duration-matched full-length YouTube audio (never a 30s Spotify preview!).
///   - Resolves YouTube videos & playlists into a full Up Next queue played
///     inside Dotaro's Referer-fixed in-app player (never Error 153 "Open YT").
/// - **Direct Streams & Local Offline Files:** Always play 100% natively!
class SongResolverService {
  SongResolverService._();

  static const List<String> _badMatchWords = [
    'karaoke',
    'instrumental',
    'sped up',
    'slowed',
    'reverb',
    'nightcore',
    '8d audio',
    'cover',
    'piano version',
    '1 hour',
    '10 hours',
    'reaction',
    '#shorts',
  ];

  /// Tests reachability & API token authentication against a user's Tier 3 server.
  static Future<AudioServerHealth> testServerConnection(
    AudioServerConfig config,
  ) async {
    final base = config.normalizedBaseUrl;
    if (base.isEmpty) {
      return const AudioServerHealth(
        ok: false,
        message: 'Enter your server URL first.',
      );
    }
    try {
      final healthRes = await http
          .get(Uri.parse('$base/health'))
          .timeout(const Duration(seconds: 45));
      if (healthRes.statusCode != 200) {
        return AudioServerHealth(
          ok: false,
          message: 'Server returned HTTP ${healthRes.statusCode} on /health.',
        );
      }
      final healthJson =
          jsonDecode(healthRes.body) as Map<String, dynamic>? ?? const {};
      final ytVer = healthJson['yt_dlp_version']?.toString();
      final cookies = healthJson['cookies_configured'] == true;
      final authRequired = healthJson['auth_required'] == true;

      if (authRequired || config.token.trim().isNotEmpty) {
        final authRes = await http
            .get(Uri.parse('$base/auth-check'), headers: config.headers)
            .timeout(const Duration(seconds: 15));
        if (authRes.statusCode == 401) {
          return const AudioServerHealth(
            ok: false,
            message: 'Server reached, but API Token was rejected (401).',
          );
        }
        if (authRes.statusCode != 200) {
          return AudioServerHealth(
            ok: false,
            message: 'Auth check failed (HTTP ${authRes.statusCode}).',
          );
        }
      }

      return AudioServerHealth(
        ok: true,
        ytDlpVersion: ytVer,
        cookiesConfigured: cookies,
        message: 'Connected · yt-dlp ${ytVer ?? 'ready'}'
            '${cookies ? ' · cookies active' : ''}',
      );
    } catch (e) {
      return AudioServerHealth(
        ok: false,
        message: 'Could not reach server (${e.runtimeType}). Check URL & network.',
      );
    }
  }

  static Future<SongResolveResult> resolveLink(
    FocusMediaLink link, {
    AudioServerConfig server = const AudioServerConfig(),
    void Function(String status)? onStatus,
  }) async {
    final parsed = MediaLinkParser.parse(link.url, customTitle: link.title);

    // 1. Direct audio streams or local offline audio files ALWAYS play 100% natively!
    if (parsed.isDirectAudio) {
      return SongResolveResult(
        tracks: [
          ResolvedSongTrack(
            id: link.id,
            title: link.title,
            artist: link.platform == FocusMediaPlatform.local
                ? 'Local Audio'
                : 'Direct Stream',
            platform: link.platform,
            sourceUrl: link.url,
            streamUrl: link.url,
          ),
        ],
        note: 'Native Lock Screen ready',
      );
    }

    // 2. YouTube / YouTube Music (Single Video, Live Stream, or Playlist)
    if (parsed.platform == FocusMediaPlatform.youtube) {
      return _resolveYoutubeLink(link, parsed, server: server, onStatus: onStatus);
    }

    // 3. Spotify (Single Track, Album, Playlist, or Mobile Short Link)
    if (parsed.platform == FocusMediaPlatform.spotify) {
      return _resolveSpotifyLink(link, server: server, onStatus: onStatus);
    }

    // 4. SoundCloud / other embeddable links
    return const SongResolveResult(
      tracks: [],
      useInlineWebView: true,
      note: 'Playing inside Dotaro',
    );
  }

  static Future<SongResolveResult> _resolveYoutubeLink(
    FocusMediaLink link,
    ParsedMediaLink parsed, {
    required AudioServerConfig server,
    void Function(String status)? onStatus,
  }) async {
    final uri = Uri.tryParse(parsed.normalizedUrl);
    final listId = uri?.queryParameters['list'];
    final videoId = extractYoutubeVideoId(parsed.normalizedUrl);
    final tracks = <ResolvedSongTrack>[];

    // A. Pure YouTube Playlist (no specific videoId in URL)
    if (listId != null && listId.isNotEmpty && videoId == null) {
      onStatus?.call('Loading YouTube playlist...');
      if (server.isConfigured) {
        final srvTracks = await _fetchPlaylistViaServer(
          server,
          parsed.normalizedUrl,
          link.id,
        );
        tracks.addAll(srvTracks);
      }
      if (tracks.isEmpty && !kIsWeb) {
        final yt = YoutubeExplode();
        try {
          final videos = await yt.playlists
              .getVideos(listId)
              .take(25)
              .toList()
              .timeout(const Duration(seconds: 12));
          for (final v in videos) {
            tracks.add(
              ResolvedSongTrack(
                id: '${link.id}_${v.id.value}',
                title: v.title,
                artist: v.author,
                platform: FocusMediaPlatform.youtube,
                sourceUrl: 'https://youtu.be/${v.id.value}',
                artworkUrl: v.thumbnails.highResUrl,
                durationSeconds: (v.duration?.inSeconds ?? 0).toDouble(),
                youtubeVideoId: v.id.value,
              ),
            );
          }
        } catch (e) {
          debugPrint('YT playlist list fallback: $e');
        } finally {
          yt.close();
        }
      }

      if (tracks.isNotEmpty) {
        final first = await resolveTrackStream(
          tracks.first,
          server: server,
          onStatus: onStatus,
        );
        final queue = [first, ...tracks.skip(1)];
        return SongResolveResult(
          tracks: queue,
          useInlineWebView: !first.hasDirectStream,
          usedPrivateServer: first.usedPrivateServer,
          note: first.usedPrivateServer
              ? 'Lock Screen Audio · Server'
              : 'Full Playlist · In-App Player',
        );
      }

      return const SongResolveResult(
        tracks: [],
        useInlineWebView: true,
        note: 'Playing playlist inside Dotaro',
      );
    }

    // B. Single YouTube Video (optionally inside a playlist)
    if (videoId != null && videoId.isNotEmpty) {
      var baseTrack = ResolvedSongTrack(
        id: '${link.id}_$videoId',
        title: link.title,
        artist: 'YouTube',
        platform: FocusMediaPlatform.youtube,
        sourceUrl: parsed.normalizedUrl,
        artworkUrl: 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg',
        youtubeVideoId: videoId,
      );

      // Quick official YouTube oEmbed lookup (~150ms) so title & channel name are always real
      final oembed = await _fetchYoutubeOembed(videoId);
      if (oembed != null) {
        baseTrack = baseTrack.copyWith(
          title: oembed.title,
          artist: oembed.artist,
          artworkUrl: oembed.artworkUrl,
        );
      }

      final resolvedFirst = await resolveTrackStream(
        baseTrack,
        server: server,
        onStatus: onStatus,
      );
      tracks.add(resolvedFirst);

      // If URL also carried a playlist (`list=`), queue up to 15 follow-up songs
      if (listId != null && listId.isNotEmpty) {
        if (server.isConfigured) {
          final more = await _fetchPlaylistViaServer(
            server,
            'https://www.youtube.com/playlist?list=$listId',
            link.id,
          );
          for (final t in more) {
            if (t.youtubeVideoId == videoId) continue;
            tracks.add(t);
            if (tracks.length >= 16) break;
          }
        } else if (!kIsWeb) {
          final yt = YoutubeExplode();
          try {
            final more = await yt.playlists
                .getVideos(listId)
                .take(16)
                .toList()
                .timeout(const Duration(seconds: 8));
            for (final v in more) {
              if (v.id.value == videoId) continue;
              tracks.add(
                ResolvedSongTrack(
                  id: '${link.id}_${v.id.value}',
                  title: v.title,
                  artist: v.author,
                  platform: FocusMediaPlatform.youtube,
                  sourceUrl: 'https://youtu.be/${v.id.value}',
                  artworkUrl: v.thumbnails.highResUrl,
                  durationSeconds: (v.duration?.inSeconds ?? 0).toDouble(),
                  youtubeVideoId: v.id.value,
                ),
              );
            }
          } catch (_) {} finally {
            yt.close();
          }
        }
      }

      return SongResolveResult(
        tracks: tracks,
        useInlineWebView: !resolvedFirst.hasDirectStream,
        usedPrivateServer: resolvedFirst.usedPrivateServer,
        note: resolvedFirst.usedPrivateServer
            ? 'Lock Screen Audio · Server'
            : 'Full Track · In-App Player',
      );
    }

    return const SongResolveResult(
      tracks: [],
      useInlineWebView: true,
      note: 'Playing inside Dotaro',
    );
  }

  static Future<SongResolveResult> _resolveSpotifyLink(
    FocusMediaLink link, {
    required AudioServerConfig server,
    void Function(String status)? onStatus,
  }) async {
    onStatus?.call('Reading Spotify track info...');
    final spotifyTracks = await _fetchSpotifyPublicTracks(link);
    if (spotifyTracks.isEmpty) {
      return const SongResolveResult(
        tracks: [],
        useInlineWebView: true,
        note: 'Could not read Spotify track list — using inline view.',
      );
    }

    final first = await resolveTrackStream(
      spotifyTracks.first,
      server: server,
      onStatus: onStatus,
    );

    // Even without a Tier 3 server, if we matched a YouTube video ID, return the
    // full Spotify track queue so Dotaro plays the FULL-LENGTH song inside our
    // in-app player instead of Spotify's 30-second preview widget!
    if (first.hasDirectStream ||
        (first.youtubeVideoId != null && first.youtubeVideoId!.isNotEmpty)) {
      final queue = [first, ...spotifyTracks.skip(1)];
      return SongResolveResult(
        tracks: queue,
        useInlineWebView: !first.hasDirectStream,
        usedPrivateServer: first.usedPrivateServer,
        note: first.usedPrivateServer
            ? 'Lock Screen Audio · Server'
            : 'Full Track · Matched Audio',
      );
    }

    return const SongResolveResult(
      tracks: [],
      useInlineWebView: true,
      note: 'Using inline Spotify view.',
    );
  }

  /// Resolves the active track's YouTube match (for Spotify) AND — when a Tier 3
  /// private server is configured — prepares its direct HTTP 206 AAC stream.
  static Future<ResolvedSongTrack> resolveTrackStream(
    ResolvedSongTrack track, {
    AudioServerConfig server = const AudioServerConfig(),
    void Function(String status)? onStatus,
  }) async {
    if (track.hasDirectStream) return track;

    var vid = track.youtubeVideoId;
    var fallbacks = track.fallbackYoutubeIds;
    var dur = track.durationSeconds;
    var art = track.artworkUrl;
    var title = track.title;
    var artist = track.artist;

    // Step 1: Match Spotify track to full-length YouTube audio candidates
    if (vid == null || vid.isEmpty) {
      onStatus?.call('Matching full-length audio...');
      final query = track.searchQuery ?? '${track.title} ${track.artist} official audio';
      List<_YtSearchCandidate> candidates = const [];
      if (server.isConfigured) {
        candidates = await _searchViaServer(
          server,
          query,
          targetDurationSec: dur,
        );
      }
      if (candidates.isEmpty && !kIsWeb) {
        candidates = await _searchYoutubeInnertube(
          query,
          targetDurationSec: dur,
        );
      }
      if (candidates.isNotEmpty) {
        final best = candidates.first;
        vid = best.videoId;
        fallbacks = candidates.skip(1).take(3).map((c) => c.videoId).toList();
        if (dur <= 1.0 && best.durationSeconds > 1.0) {
          dur = best.durationSeconds;
        }
        art ??= best.artworkUrl;
        if (title.isEmpty) title = best.title;
        if (artist.isEmpty) artist = best.artist;
      }
    }

    if (vid == null || vid.isEmpty) {
      return track;
    }

    // Step 2 (Tier 3): If Private Audio Server is configured, fetch native HTTP 206 stream!
    if (server.isConfigured) {
      onStatus?.call('Connecting to private audio server...');
      final srv = await _resolveViaServer(server, vid);
      if (srv != null) {
        return track.copyWith(
          title: title.isNotEmpty ? title : srv.title,
          artist: artist.isNotEmpty ? artist : srv.artist,
          artworkUrl: art ?? srv.artworkUrl,
          durationSeconds: dur > 1.0 ? dur : srv.durationSeconds,
          streamUrl: srv.streamUrl,
          authHeader: srv.authHeader,
          youtubeVideoId: vid,
          fallbackYoutubeIds: fallbacks,
          usedPrivateServer: true,
        );
      }
    }

    // Step 3 (Tier 1): Return full-length matched YouTube video ID + fallback IDs
    // so ActiveMediaLinkPlayer plays the FULL song inside Dotaro's in-app player!
    return track.copyWith(
      title: title,
      artist: artist,
      artworkUrl: art ?? 'https://i.ytimg.com/vi/$vid/hqdefault.jpg',
      durationSeconds: dur,
      youtubeVideoId: vid,
      fallbackYoutubeIds: fallbacks,
      usedPrivateServer: false,
    );
  }

  static Future<({
    String title,
    String artist,
    String artworkUrl,
    double durationSeconds,
    String streamUrl,
    String? authHeader,
  })?> _resolveViaServer(AudioServerConfig server, String videoId) async {
    final base = server.normalizedBaseUrl;
    if (base.isEmpty) return null;
    try {
      final uri = Uri.parse(
        '$base/resolve?v=${Uri.encodeQueryComponent(videoId)}&prepare=true',
      );
      // Generous 55s timeout handles free-tier cloud cold wake-ups gracefully!
      final res = await http
          .get(uri, headers: server.headers)
          .timeout(const Duration(seconds: 55));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final isLive = data['is_live'] == true;
      String? streamUrl;
      String? authHeader;
      if (isLive && data['hls_url'] is String) {
        streamUrl = data['hls_url'] as String;
      } else if (data['stream_path'] is String) {
        streamUrl = '$base${data['stream_path']}';
        authHeader = server.authHeader;
      }
      if (streamUrl == null || streamUrl.isEmpty) return null;
      return (
        title: (data['title'] ?? '').toString(),
        artist: (data['artist'] ?? 'YouTube').toString(),
        artworkUrl: (data['artwork_url'] ??
                'https://i.ytimg.com/vi/$videoId/hqdefault.jpg')
            .toString(),
        durationSeconds: (data['duration_seconds'] as num?)?.toDouble() ?? 0.0,
        streamUrl: streamUrl,
        authHeader: authHeader,
      );
    } catch (e) {
      debugPrint('Private audio server resolve fallback: $e');
      return null;
    }
  }

  static Future<List<_YtSearchCandidate>> _searchViaServer(
    AudioServerConfig server,
    String query, {
    double targetDurationSec = 0,
  }) async {
    final base = server.normalizedBaseUrl;
    if (base.isEmpty) return const [];
    try {
      final uri = Uri.parse(
        '$base/search?q=${Uri.encodeQueryComponent(query)}'
        '&duration=${targetDurationSec.round()}',
      );
      final res = await http
          .get(uri, headers: server.headers)
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) return const [];
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final raw = (data['matches'] as List?) ?? const [];
      return raw.whereType<Map>().map((m) {
        final vid = (m['video_id'] ?? '').toString();
        return _YtSearchCandidate(
          videoId: vid,
          title: (m['title'] ?? '').toString(),
          artist: (m['artist'] ?? 'YouTube').toString(),
          durationSeconds: (m['duration_seconds'] as num?)?.toDouble() ?? 0.0,
          artworkUrl: (m['artwork_url'] ??
                  'https://i.ytimg.com/vi/$vid/hqdefault.jpg')
              .toString(),
        );
      }).where((c) => c.videoId.length == 11).toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<List<ResolvedSongTrack>> _fetchPlaylistViaServer(
    AudioServerConfig server,
    String playlistUrl,
    String linkId,
  ) async {
    final base = server.normalizedBaseUrl;
    if (base.isEmpty) return const [];
    try {
      final uri = Uri.parse(
        '$base/playlist?url=${Uri.encodeQueryComponent(playlistUrl)}&limit=25',
      );
      final res = await http
          .get(uri, headers: server.headers)
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) return const [];
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final raw = (data['tracks'] as List?) ?? const [];
      return raw.whereType<Map>().map((m) {
        final vid = (m['video_id'] ?? '').toString();
        return ResolvedSongTrack(
          id: '${linkId}_$vid',
          title: (m['title'] ?? 'YouTube Track').toString(),
          artist: (m['artist'] ?? 'YouTube').toString(),
          platform: FocusMediaPlatform.youtube,
          sourceUrl: 'https://youtu.be/$vid',
          artworkUrl: (m['artwork_url'] ??
                  'https://i.ytimg.com/vi/$vid/hqdefault.jpg')
              .toString(),
          durationSeconds: (m['duration_seconds'] as num?)?.toDouble() ?? 0.0,
          youtubeVideoId: vid,
        );
      }).where((t) => (t.youtubeVideoId?.length ?? 0) == 11).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Pure-Dart direct YouTube Innertube search with duration-matched ranking.
  /// Never crashes on live-stream cards (unlike youtube_explode_dart's SearchPage).
  static Future<List<_YtSearchCandidate>> _searchYoutubeInnertube(
    String query, {
    double targetDurationSec = 0,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/search?prettyPrint=false'),
            headers: const {
              'Content-Type': 'application/json',
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB',
                  'clientVersion': '2.20250401.01.00',
                  'hl': 'en',
                  'gl': 'US',
                },
              },
              'query': query,
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return const [];
      final root = jsonDecode(res.body);
      final found = <_YtSearchCandidate>[];
      final seen = <String>{};

      void walk(dynamic node) {
        if (found.length >= 12) return;
        if (node is Map) {
          final vr = node['videoRenderer'];
          if (vr is Map) {
            final vid = vr['videoId']?.toString() ?? '';
            if (vid.length == 11 && seen.add(vid)) {
              final title = _readYtRuns(vr['title']);
              final artist = _readYtRuns(vr['ownerText']).isNotEmpty
                  ? _readYtRuns(vr['ownerText'])
                  : _readYtRuns(vr['longBylineText']);
              final durText = _readYtRuns(vr['lengthText']);
              final durSec = _parseDurationText(durText);
              found.add(
                _YtSearchCandidate(
                  videoId: vid,
                  title: title.isEmpty ? 'YouTube Audio' : title,
                  artist: artist.isEmpty ? 'YouTube' : artist,
                  durationSeconds: durSec,
                  artworkUrl: 'https://i.ytimg.com/vi/$vid/hqdefault.jpg',
                ),
              );
            }
          }
          for (final v in node.values) {
            if (v is Map || v is List) walk(v);
          }
        } else if (node is List) {
          for (final item in node) {
            if (item is Map || item is List) walk(item);
          }
        }
      }

      walk(root);
      if (found.isEmpty) return const [];

      final qLower = query.toLowerCase();
      double score(_YtSearchCandidate c) {
        final t = c.title.toLowerCase();
        final a = c.artist.toLowerCase();
        var s = 0.0;
        if (t.contains('official audio') || a.contains(' - topic')) {
          s += 35.0;
        } else if (t.contains('lyrics') || t.contains('audio')) {
          s += 22.0;
        }
        for (final bad in _badMatchWords) {
          if (t.contains(bad) && !qLower.contains(bad)) {
            s -= 45.0;
          }
        }
        if (c.durationSeconds > 0) {
          if (c.durationSeconds < 45) {
            s -= 55.0; // reject Shorts / 30s previews!
          }
          if (targetDurationSec > 30) {
            final diff = (c.durationSeconds - targetDurationSec).abs();
            if (diff <= 8) {
              s += 42.0;
            } else if (diff <= 22) {
              s += 22.0;
            } else if (diff > 90) {
              s -= 35.0;
            }
          }
        }
        return s;
      }

      found.sort((a, b) => score(b).compareTo(score(a)));
      return found.take(5).toList();
    } catch (e) {
      debugPrint('Direct Innertube search error: $e');
      return const [];
    }
  }

  static String _readYtRuns(dynamic obj) {
    if (obj is! Map) return '';
    final simple = obj['simpleText'];
    if (simple is String && simple.isNotEmpty) return simple.trim();
    final runs = obj['runs'];
    if (runs is List) {
      return runs
          .whereType<Map>()
          .map((r) => r['text']?.toString() ?? '')
          .join()
          .trim();
    }
    return '';
  }

  static double _parseDurationText(String text) {
    final clean = text.trim();
    if (clean.isEmpty || !clean.contains(':')) return 0.0;
    final parts = clean.split(':').map((p) => int.tryParse(p.trim())).toList();
    if (parts.any((p) => p == null)) return 0.0;
    if (parts.length == 2) {
      return (parts[0]! * 60 + parts[1]!).toDouble();
    }
    if (parts.length == 3) {
      return (parts[0]! * 3600 + parts[1]! * 60 + parts[2]!).toDouble();
    }
    return 0.0;
  }

  static Future<({String title, String artist, String artworkUrl})?>
      _fetchYoutubeOembed(String videoId) async {
    try {
      final uri = Uri.parse(
        'https://www.youtube.com/oembed?url='
        '${Uri.encodeComponent('https://www.youtube.com/watch?v=$videoId')}'
        '&format=json',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final t = (data['title'] ?? '').toString().trim();
      final a = (data['author_name'] ?? 'YouTube').toString().trim();
      final art = (data['thumbnail_url'] ??
              'https://i.ytimg.com/vi/$videoId/hqdefault.jpg')
          .toString();
      if (t.isEmpty) return null;
      return (title: t, artist: a.isEmpty ? 'YouTube' : a, artworkUrl: art);
    } catch (_) {
      return null;
    }
  }

  static String? extractYoutubeVideoId(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    if (host.contains('youtu.be') && uri.pathSegments.isNotEmpty) {
      final id = uri.pathSegments.first;
      return id.length == 11 ? id : null;
    }
    final v = uri.queryParameters['v'];
    if (v != null && v.length == 11) return v;
    if (uri.pathSegments.length >= 2 &&
        (uri.pathSegments.first == 'shorts' ||
            uri.pathSegments.first == 'live' ||
            uri.pathSegments.first == 'embed')) {
      final id = uri.pathSegments[1];
      return id.length == 11 ? id : null;
    }
    return null;
  }

  /// Reads public Spotify track / album / playlist metadata with ZERO login!
  static Future<List<ResolvedSongTrack>> _fetchSpotifyPublicTracks(
    FocusMediaLink link,
  ) async {
    final tracks = <ResolvedSongTrack>[];
    final initialUri = Uri.tryParse(link.url.trim());
    if (initialUri == null) return tracks;
    var uri = initialUri;

    // Resolve mobile Spotify short links (`spotify.link` / `spoti.fi`) via HTTP redirect
    final hostLower = uri.host.toLowerCase();
    if (hostLower.contains('spotify.link') || hostLower.contains('spoti.fi')) {
      try {
        final req = http.Request('GET', uri)..followRedirects = true;
        final streamed =
            await req.send().timeout(const Duration(seconds: 8));
        final resolvedUri = streamed.request?.url;
        await streamed.stream.drain<void>();
        if (resolvedUri != null &&
            resolvedUri.host.toLowerCase().contains('spotify.com')) {
          uri = resolvedUri;
        }
      } catch (_) {}
    }

    // 1. Spotify's public embed page (`__NEXT_DATA__` contains full trackList!)
    try {
      final segs = uri.pathSegments.where((s) => !s.startsWith('intl-')).toList();
      if (segs.length >= 2) {
        final kind = segs[0]; // track / playlist / album
        final id = segs[1];
        final embedUri = Uri.parse('https://open.spotify.com/embed/$kind/$id');
        final res = await http
            .get(embedUri, headers: const {'User-Agent': 'Mozilla/5.0'})
            .timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) {
          final nextDataMatch = RegExp(
            r'<script id="__NEXT_DATA__"[^>]*>([\s\S]*?)</script>',
          ).firstMatch(res.body);
          if (nextDataMatch != null) {
            final root =
                jsonDecode(nextDataMatch.group(1)!) as Map<String, dynamic>;
            final entity =
                ((((root['props'] as Map?)?['pageProps'] as Map?)?['state']
                        as Map?)?['data'] as Map?)?['entity'] as Map?;
            if (entity != null) {
              String? coverArt;
              final images =
                  (entity['visualIdentity'] as Map?)?['image'] as List? ??
                      (entity['coverArt'] as Map?)?['sources'] as List?;
              if (images != null && images.isNotEmpty && images.first is Map) {
                coverArt = (images.first as Map)['url']?.toString();
              }
              final trackList = entity['trackList'] as List?;
              if (trackList != null && trackList.isNotEmpty) {
                for (var i = 0; i < trackList.length && i < 25; i++) {
                  final row = trackList[i];
                  if (row is! Map) continue;
                  final t = row['title']?.toString().trim() ?? '';
                  final a = row['subtitle']?.toString().trim() ?? '';
                  final durMs = (row['duration'] as num?)?.toDouble() ?? 0;
                  if (t.isEmpty) continue;
                  tracks.add(
                    ResolvedSongTrack(
                      id: '${link.id}_sp_$i',
                      title: t,
                      artist: a.isEmpty ? 'Spotify' : a,
                      platform: FocusMediaPlatform.spotify,
                      sourceUrl: link.url,
                      artworkUrl: coverArt,
                      durationSeconds: durMs / 1000.0,
                      searchQuery: '$t $a official audio',
                    ),
                  );
                }
              } else {
                // Single Spotify track entity
                final t =
                    (entity['name'] ?? entity['title'])?.toString().trim() ?? '';
                final artists = (entity['artists'] as List?)
                        ?.whereType<Map>()
                        .map((m) => m['name']?.toString() ?? '')
                        .where((s) => s.isNotEmpty)
                        .join(', ') ??
                    '';
                final durMs = (entity['duration'] as num?)?.toDouble() ?? 0;
                if (t.isNotEmpty) {
                  tracks.add(
                    ResolvedSongTrack(
                      id: '${link.id}_sp_0',
                      title: t,
                      artist: artists.isEmpty ? 'Spotify' : artists,
                      platform: FocusMediaPlatform.spotify,
                      sourceUrl: link.url,
                      artworkUrl: coverArt,
                      durationSeconds: durMs / 1000.0,
                      searchQuery: '$t $artists official audio',
                    ),
                  );
                }
              }
            }
          }
        }
      }
    } catch (_) {}

    if (tracks.isNotEmpty) return tracks;

    // 2. Fallback to Spotify public oEmbed API
    try {
      final oembed = Uri.parse(
        'https://open.spotify.com/oembed?url=${Uri.encodeComponent(uri.toString())}',
      );
      final res = await http.get(oembed).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final t = data['title']?.toString().trim() ?? link.title;
        final art = data['thumbnail_url']?.toString();
        if (t.isNotEmpty) {
          tracks.add(
            ResolvedSongTrack(
              id: '${link.id}_oembed',
              title: t,
              artist: 'Spotify',
              platform: FocusMediaPlatform.spotify,
              sourceUrl: link.url,
              artworkUrl: art,
              searchQuery: '$t official audio',
            ),
          );
        }
      }
    } catch (_) {}

    return tracks;
  }
}
