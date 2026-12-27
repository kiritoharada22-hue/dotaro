import 'package:uuid/uuid.dart';

import '../domain/models.dart';

class ParsedMediaLink {
  const ParsedMediaLink({
    required this.platform,
    required this.normalizedUrl,
    required this.suggestedTitle,
    required this.subtitle,
    this.embedUrl,
    this.isDirectAudio = false,
  });

  final FocusMediaPlatform platform;
  final String normalizedUrl;
  final String suggestedTitle;
  final String subtitle;
  final String? embedUrl;
  final bool isDirectAudio;
}

/// Smart pure-Dart recognizer for YouTube / YouTube Music, Spotify, SoundCloud,
/// direct MP3/M4A/M3U8 audio streams, and local audio files.
class MediaLinkParser {
  const MediaLinkParser._();
  static const _uuid = Uuid();

  static ParsedMediaLink parse(String rawInput, {String? customTitle}) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return ParsedMediaLink(
        platform: FocusMediaPlatform.stream,
        normalizedUrl: '',
        suggestedTitle: customTitle?.trim().isNotEmpty == true
            ? customTitle!.trim()
            : 'Audio Stream',
        subtitle: 'Paste a YouTube, Spotify, or direct audio URL',
        isDirectAudio: false,
      );
    }
    final withScheme = trimmed.startsWith('http://') ||
            trimmed.startsWith('https://') ||
            trimmed.startsWith('file://') ||
            trimmed.startsWith('/')
        ? trimmed
        : 'https://$trimmed';

    final uri = Uri.tryParse(withScheme);
    final host = (uri?.host ?? '').toLowerCase();
    final path = uri?.path ?? '';
    final lower = withScheme.toLowerCase();

    // 1. Local file path
    if (trimmed.startsWith('/') ||
        trimmed.startsWith('file://') ||
        RegExp(r'^[A-Za-z]:[\\/]').hasMatch(trimmed)) {
      final name = trimmed.split(RegExp(r'[\\/]')).last;
      return ParsedMediaLink(
        platform: FocusMediaPlatform.local,
        normalizedUrl: trimmed,
        suggestedTitle:
            customTitle?.trim().isNotEmpty == true ? customTitle!.trim() : name,
        subtitle: 'Offline local audio file',
        isDirectAudio: true,
      );
    }

    // 2. YouTube / YouTube Music
    if (host.contains('youtube.com') || host.contains('youtu.be')) {
      final listId = uri?.queryParameters['list'];
      String? videoId = uri?.queryParameters['v'];
      if (videoId == null && host.contains('youtu.be')) {
        final segs = uri?.pathSegments ?? const [];
        if (segs.isNotEmpty) videoId = segs.first;
      }
      if (videoId == null && path.contains('/shorts/')) {
        final idx = path.indexOf('/shorts/');
        videoId = path.substring(idx + 8).split('/').first;
      }
      if (videoId == null && path.contains('/live/')) {
        final idx = path.indexOf('/live/');
        videoId = path.substring(idx + 6).split('/').first;
      }
      String? embed;
      String sub = host.contains('music.') ? 'YouTube Music' : 'YouTube';
      if (videoId != null && videoId.isNotEmpty) {
        embed = listId != null && listId.isNotEmpty
            ? 'https://www.youtube-nocookie.com/embed/$videoId?list=$listId&rel=0'
            : 'https://www.youtube-nocookie.com/embed/$videoId?rel=0';
        sub = listId != null ? '$sub Playlist' : '$sub Video / Stream';
      } else if (listId != null && listId.isNotEmpty) {
        embed =
            'https://www.youtube-nocookie.com/embed/videoseries?list=$listId&rel=0';
        sub = '$sub Playlist';
      }
      return ParsedMediaLink(
        platform: FocusMediaPlatform.youtube,
        normalizedUrl: withScheme,
        suggestedTitle: customTitle?.trim().isNotEmpty == true
            ? customTitle!.trim()
            : (listId != null ? 'YouTube Focus Playlist' : 'YouTube Focus Track'),
        subtitle: sub,
        embedUrl: embed,
      );
    }

    // 3. Spotify (track, album, playlist, episode — including mobile short links!)
    if (host.contains('spotify.com') ||
        host.contains('spotify.link') ||
        host.contains('spoti.fi')) {
      final match = RegExp(
        r'/(track|album|playlist|episode|show)/([A-Za-z0-9]+)',
      ).firstMatch(path);
      final kind = match?.group(1);
      final id = match?.group(2);
      final embed = (kind != null && id != null)
          ? 'https://open.spotify.com/embed/$kind/$id?utm_source=generator&theme=0'
          : null;
      final kindLabel = kind != null
          ? '${kind[0].toUpperCase()}${kind.substring(1)}'
          : 'Track';
      return ParsedMediaLink(
        platform: FocusMediaPlatform.spotify,
        normalizedUrl: withScheme,
        suggestedTitle: customTitle?.trim().isNotEmpty == true
            ? customTitle!.trim()
            : 'Spotify $kindLabel',
        subtitle: 'Spotify $kindLabel · In-app Lock Screen audio',
        embedUrl: embed,
        isDirectAudio: false,
      );
    }

    // 4. SoundCloud
    if (host.contains('soundcloud.com')) {
      final encoded = Uri.encodeComponent(withScheme);
      final segs = (uri?.pathSegments ?? const [])
          .where((s) => s.isNotEmpty)
          .toList();
      final slugTitle = segs.isNotEmpty
          ? segs.last.replaceAll('-', ' ').trim()
          : 'SoundCloud Track';
      return ParsedMediaLink(
        platform: FocusMediaPlatform.soundcloud,
        normalizedUrl: withScheme,
        suggestedTitle: customTitle?.trim().isNotEmpty == true
            ? customTitle!.trim()
            : slugTitle,
        subtitle: 'SoundCloud · Embedded player',
        embedUrl:
            'https://w.soundcloud.com/player/?url=$encoded&color=%23D96452&auto_play=false&hide_related=true&show_comments=false&show_user=true&show_reposts=false&show_teaser=false',
      );
    }

    // 5. Direct Audio Stream (.mp3, .m4a, .aac, .ogg, .wav, .m3u8, icecast)
    final isAudio = lower.endsWith('.mp3') ||
        lower.endsWith('.m4a') ||
        lower.endsWith('.aac') ||
        lower.endsWith('.ogg') ||
        lower.endsWith('.wav') ||
        lower.endsWith('.m3u8') ||
        lower.contains('stream') ||
        lower.contains('radio') ||
        lower.contains('somafm');
    final fallbackName = (uri?.pathSegments.isNotEmpty == true &&
            uri!.pathSegments.last.isNotEmpty)
        ? uri.pathSegments.last
        : (host.isNotEmpty ? host : 'Audio Stream');
    return ParsedMediaLink(
      platform: FocusMediaPlatform.stream,
      normalizedUrl: withScheme,
      suggestedTitle: customTitle?.trim().isNotEmpty == true
          ? customTitle!.trim()
          : fallbackName,
      subtitle: isAudio ? 'Direct audio stream · Plays in-app' : 'Web audio link',
      isDirectAudio: true,
    );
  }

  static FocusMediaLink buildModel(String rawInput, {String? customTitle}) {
    final parsed = parse(rawInput, customTitle: customTitle);
    return FocusMediaLink(
      id: _uuid.v4(),
      title: parsed.suggestedTitle,
      url: parsed.normalizedUrl,
      platform: parsed.platform,
      subtitle: parsed.subtitle,
    );
  }
}
