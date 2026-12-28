import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../domain/models.dart';
import 'media_link_parser.dart';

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
    this.youtubeVideoId,
    this.searchQuery,
  });

  final String id;
  final String title;
  final String artist;
  final FocusMediaPlatform platform;
  final String sourceUrl;
  final String? artworkUrl;
  final double durationSeconds;
  final String? streamUrl;
  final String? youtubeVideoId;
  final String? searchQuery;

  ResolvedSongTrack copyWith({
    String? title,
    String? artist,
    String? artworkUrl,
    double? durationSeconds,
    String? streamUrl,
    String? youtubeVideoId,
  }) =>
      ResolvedSongTrack(
        id: id,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        platform: platform,
        sourceUrl: sourceUrl,
        artworkUrl: artworkUrl ?? this.artworkUrl,
        durationSeconds: durationSeconds ?? this.durationSeconds,
        streamUrl: streamUrl ?? this.streamUrl,
        youtubeVideoId: youtubeVideoId ?? this.youtubeVideoId,
        searchQuery: searchQuery,
      );
}

@immutable
class SongResolveResult {
  const SongResolveResult({
    required this.tracks,
    this.useInlineWebView = false,
    this.note,
  });

  final List<ResolvedSongTrack> tracks;
  final bool useInlineWebView;
  final String? note;
}

/// "Discord Bot"-style audio resolver for Dotaro:
/// - YouTube / YT Music video or playlist -> extracts direct audio-only `.m4a`
///   stream + title + artist + artwork + duration via `youtube_explode_dart`.
/// - Spotify track or playlist -> fetches public metadata (zero login) from
///   Spotify's public embed/oEmbed page and matches the full audio via YouTube
///   audio stream so tracks play full-length with Lock Screen artwork & controls!
/// - Direct MP3/M4A/AAC stream or local file -> passes straight through.
/// - Graceful fallback -> sets `useInlineWebView = true` so Dotaro STILL plays
///   inside the app via inline WebView and NEVER kicks the user out to another app!
class SongResolverService {
  SongResolverService._();

  static Future<SongResolveResult> resolveLink(FocusMediaLink link) async {
    final parsed = MediaLinkParser.parse(link.url, customTitle: link.title);

    // 1. Direct audio streams or local audio files play immediately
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
      );
    }

    // On Web, browser CORS prevents direct YouTube stream extraction, so play inline
    if (kIsWeb) {
      return SongResolveResult(
        tracks: const [],
        useInlineWebView: true,
        note: 'Playing inline inside Dotaro.',
      );
    }

    final yt = YoutubeExplode();
    try {
      if (parsed.platform == FocusMediaPlatform.youtube) {
        final uri = Uri.tryParse(link.url.trim());
        final listId = uri?.queryParameters['list'];
        final hasVideo = parsed.embedUrl != null &&
            !parsed.embedUrl!.contains('videoseries');

        // YouTube Playlist
        if (listId != null && listId.isNotEmpty && !hasVideo) {
          final videos = await yt.playlists
              .getVideos(listId)
              .take(25)
              .toList()
              .timeout(const Duration(seconds: 12));
          if (videos.isNotEmpty) {
            final tracks = <ResolvedSongTrack>[];
            int firstPlayableIdx = -1;
            for (var i = 0; i < videos.length; i++) {
              final v = videos[i];
              String? stream;
              // Try up to first 4 videos until we find a playable stream
              // (so a private/age-gated track #1 never aborts the entire playlist!)
              if (firstPlayableIdx == -1 && i < 4) {
                stream = await _extractBestAudioUrl(
                  yt,
                  v.id.value,
                  isLive: v.isLive,
                );
                if (stream != null) firstPlayableIdx = i;
              }
              tracks.add(
                ResolvedSongTrack(
                  id: '${link.id}_${v.id.value}',
                  title: v.title,
                  artist: v.author,
                  platform: FocusMediaPlatform.youtube,
                  sourceUrl: 'https://youtu.be/${v.id.value}',
                  artworkUrl: v.thumbnails.highResUrl,
                  durationSeconds:
                      (v.duration?.inSeconds ?? 0).toDouble(),
                  streamUrl: stream,
                  youtubeVideoId: v.id.value,
                ),
              );
            }
            if (firstPlayableIdx >= 0) {
              if (firstPlayableIdx > 0) {
                final playable = tracks.removeAt(firstPlayableIdx);
                tracks.insert(0, playable);
              }
              return SongResolveResult(tracks: tracks);
            }
          }
        }

        // Single YouTube video (or video inside playlist)
        final videoId = _extractYoutubeVideoId(link.url);
        if (videoId != null) {
          final video = await yt.videos
              .get(videoId)
              .timeout(const Duration(seconds: 10));
          final stream = await _extractBestAudioUrl(
            yt,
            video.id.value,
            isLive: video.isLive,
          );
          if (stream != null) {
            final tracks = <ResolvedSongTrack>[
              ResolvedSongTrack(
                id: '${link.id}_${video.id.value}',
                title: video.title,
                artist: video.author,
                platform: FocusMediaPlatform.youtube,
                sourceUrl: link.url,
                artworkUrl: video.thumbnails.highResUrl,
                durationSeconds:
                    (video.duration?.inSeconds ?? 0).toDouble(),
                streamUrl: stream,
                youtubeVideoId: video.id.value,
              ),
            ];
            // If link ALSO had a playlist id, queue up to 15 follow-up tracks!
            if (listId != null && listId.isNotEmpty) {
              try {
                final more = await yt.playlists
                    .getVideos(listId)
                    .take(16)
                    .toList()
                    .timeout(const Duration(seconds: 8));
                for (final v in more) {
                  if (v.id.value == video.id.value) continue;
                  tracks.add(
                    ResolvedSongTrack(
                      id: '${link.id}_${v.id.value}',
                      title: v.title,
                      artist: v.author,
                      platform: FocusMediaPlatform.youtube,
                      sourceUrl: 'https://youtu.be/${v.id.value}',
                      artworkUrl: v.thumbnails.highResUrl,
                      durationSeconds:
                          (v.duration?.inSeconds ?? 0).toDouble(),
                      youtubeVideoId: v.id.value,
                    ),
                  );
                }
              } catch (_) {}
            }
            return SongResolveResult(tracks: tracks);
          }
        }
      } else if (parsed.platform == FocusMediaPlatform.spotify) {
        final spotifyTracks = await _fetchSpotifyPublicTracks(link);
        if (spotifyTracks.isNotEmpty) {
          final first = await resolveTrackStream(spotifyTracks.first, yt: yt);
          if (first.streamUrl != null) {
            final queue = [first, ...spotifyTracks.skip(1)];
            return SongResolveResult(tracks: queue);
          }
        }
      }
    } catch (e) {
      debugPrint('SongResolverService fallback to inline WebView: $e');
    } finally {
      yt.close();
    }

    return const SongResolveResult(
      tracks: [],
      useInlineWebView: true,
      note: 'Using inline Dotaro player for this link.',
    );
  }

  /// Lazily extracts the direct audio stream URL for the next track in a queue.
  static Future<ResolvedSongTrack> resolveTrackStream(
    ResolvedSongTrack track, {
    YoutubeExplode? yt,
  }) async {
    if (track.streamUrl != null && track.streamUrl!.isNotEmpty) return track;
    if (kIsWeb) return track;
    final owned = yt == null;
    final client = yt ?? YoutubeExplode();
    try {
      String? vid = track.youtubeVideoId;
      double dur = track.durationSeconds;
      String? art = track.artworkUrl;
      String title = track.title;
      String artist = track.artist;

      if (vid == null || vid.isEmpty) {
        final query = track.searchQuery ?? '${track.title} ${track.artist} audio';
        final results = await client.search
            .search(query)
            .timeout(const Duration(seconds: 10));
        if (results.isEmpty) return track;
        final match = results.first;
        vid = match.id.value;
        if (dur <= 1.0) dur = (match.duration?.inSeconds ?? 0).toDouble();
        art ??= match.thumbnails.highResUrl;
        if (title.isEmpty) title = match.title;
        if (artist.isEmpty) artist = match.author;
      }

      final stream = await _extractBestAudioUrl(client, vid);
      return track.copyWith(
        title: title,
        artist: artist,
        artworkUrl: art,
        durationSeconds: dur,
        streamUrl: stream,
        youtubeVideoId: vid,
      );
    } catch (_) {
      return track;
    } finally {
      if (owned) client.close();
    }
  }

  static Future<String?> _extractBestAudioUrl(
    YoutubeExplode yt,
    String videoId, {
    bool isLive = false,
  }) async {
    try {
      // Support 24/7 YouTube Live Streams (e.g. Lofi Girl) via native HLS .m3u8!
      if (isLive) {
        final hlsUrl = await yt.videos.streamsClient
            .getHttpLiveStreamUrl(VideoId(videoId))
            .timeout(const Duration(seconds: 10));
        if (hlsUrl.isNotEmpty) return hlsUrl;
      }
      StreamManifest? manifest;
      try {
        manifest = await yt.videos.streamsClient
            .getManifest(videoId)
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        // Live streams can throw on getManifest when isLive wasn't known upfront;
        // try HLS live stream directly before failing!
        final hlsUrl = await yt.videos.streamsClient
            .getHttpLiveStreamUrl(VideoId(videoId))
            .timeout(const Duration(seconds: 8));
        return hlsUrl.isNotEmpty ? hlsUrl : null;
      }
      final audioOnly = manifest.audioOnly.toList();
      if (audioOnly.isEmpty) {
        final muxed = manifest.muxed.toList();
        if (muxed.isEmpty) {
          // Fallback to HLS live stream if manifest had no VOD streams
          final hlsUrl = await yt.videos.streamsClient
              .getHttpLiveStreamUrl(VideoId(videoId))
              .timeout(const Duration(seconds: 8));
          return hlsUrl.isNotEmpty ? hlsUrl : null;
        }
        muxed.sort((a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond));
        return muxed.first.url.toString();
      }
      // Prefer MP4/M4A (AAC) container because iOS AVPlayer hardware-decodes AAC
      // reliably screen-off without WebM/Opus format rejections!
      final mp4Audio = audioOnly
          .where((s) => s.container.name.toLowerCase().contains('mp4'))
          .toList();
      final pool = mp4Audio.isNotEmpty ? mp4Audio : audioOnly;
      pool.sort(
        (a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
      );
      return pool.first.url.toString();
    } catch (_) {
      return null;
    }
  }

  static String? _extractYoutubeVideoId(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    if (host.contains('youtu.be') && uri.pathSegments.isNotEmpty) {
      return uri.pathSegments.first;
    }
    final v = uri.queryParameters['v'];
    if (v != null && v.isNotEmpty) return v;
    if (uri.pathSegments.length >= 2 &&
        (uri.pathSegments.first == 'shorts' ||
            uri.pathSegments.first == 'live' ||
            uri.pathSegments.first == 'embed')) {
      return uri.pathSegments[1];
    }
    return null;
  }

  /// Reads public Spotify track / playlist metadata with ZERO login required!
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

    // 1. Try Spotify's public embed page (`__NEXT_DATA__` contains full trackList!)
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
            final root = jsonDecode(nextDataMatch.group(1)!) as Map<String, dynamic>;
            final entity = ((((root['props'] as Map?)?['pageProps'] as Map?)?['state']
                as Map?)?['data'] as Map?)?['entity'] as Map?;
            if (entity != null) {
              String? coverArt;
              final images = (entity['visualIdentity'] as Map?)?['image'] as List? ??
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
                final t = (entity['name'] ?? entity['title'])?.toString().trim() ?? '';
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

    // 2. Fallback to Spotify public oEmbed API (using resolved open.spotify.com URI!)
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
