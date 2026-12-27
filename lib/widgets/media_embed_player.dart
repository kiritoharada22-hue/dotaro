import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/models.dart';
import '../services/focus_audio_service.dart';
import '../services/media_link_parser.dart';
import '../services/sound_haptics.dart';
import '../theme/tempo_theme.dart';
import 'clay_glass.dart';
import 'media_embed_stub.dart'
    if (dart.library.js_interop) 'media_embed_web.dart' as embed_impl;

/// Active player card for a user-saved link or local audio file on the
/// "My Links" Vinyl Shelf tab.
/// - Direct audio streams & local MP3/M4A files play directly in Dotaro's
///   native audio engine (`AVPlayer`/`MediaPlayer`/Web Audio).
/// - YouTube / Spotify / SoundCloud links render an embedded ceramic player on
///   Web AND always offer a crisp 1-tap "Open in App" handoff (mixing softly
///   with Dotaro's built-in Ambient soundscape!).
class ActiveMediaLinkPlayer extends StatelessWidget {
  const ActiveMediaLinkPlayer({
    super.key,
    required this.link,
    required this.audioService,
    required this.onClose,
  });

  final FocusMediaLink link;
  final FocusAudioService audioService;
  final VoidCallback onClose;

  Color _platformColor(TempoPalette p) {
    switch (link.platform) {
      case FocusMediaPlatform.spotify:
        return p.routine;
      case FocusMediaPlatform.youtube:
        return p.deadline;
      case FocusMediaPlatform.soundcloud:
        return p.warning;
      case FocusMediaPlatform.local:
        return p.accent;
      case FocusMediaPlatform.stream:
        return p.schedule;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final parsed = MediaLinkParser.parse(link.url, customTitle: link.title);
    final accent = _platformColor(p);
    final embedHeight =
        link.platform == FocusMediaPlatform.spotify ? 152.0 : 196.0;
    final webEmbed = parsed.embedUrl != null
        ? embed_impl.buildWebMediaEmbed(
            embedUrl: parsed.embedUrl!,
            height: embedHeight,
          )
        : null;

    return ListenableBuilder(
      listenable: audioService,
      builder: (context, _) {
        final isThisPlaying =
            audioService.activeId == link.id && audioService.isPlaying;
        final isThisBuffering =
            audioService.activeId == link.id && audioService.isBuffering;

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.clayWell,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: accent.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: p.isDark ? 0.25 : 0.15),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      parsed.isDirectAudio
                          ? LucideIcons.disc3
                          : LucideIcons.play,
                      size: 16,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          link.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          link.platform.label,
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(color: accent),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close player',
                    visualDensity: VisualDensity.compact,
                    onPressed: onClose,
                    icon: Icon(LucideIcons.x, size: 16, color: p.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (parsed.isDirectAudio) ...[
                Row(
                  children: [
                    ClayButton(
                      label: isThisBuffering
                          ? 'Connecting...'
                          : (isThisPlaying ? 'Stop' : 'Play In-App'),
                      icon: isThisPlaying
                          ? LucideIcons.square
                          : LucideIcons.play,
                      color: accent,
                      compact: true,
                      loading: isThisBuffering,
                      onPressed: () {
                        SoundHaptics.tap();
                        if (isThisPlaying || isThisBuffering) {
                          audioService.stop();
                        } else {
                          audioService.playDirectStream(
                            id: link.id,
                            title: link.title,
                            url: link.url,
                          );
                        }
                      },
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isThisPlaying
                            ? 'Playing directly inside Dotaro'
                            : 'Screen-off capable audio stream',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ] else if (webEmbed != null) ...[
                Container(
                  height: embedHeight,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: p.claySurface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: p.clayBorder),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.disc3, size: 24, color: accent),
                          const SizedBox(height: 6),
                          Text(
                            'Connecting ${link.platform.label} player...',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                      webEmbed,
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Official ${link.platform.label} player · Ambient mixes softly underneath.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(width: 8),
                    ClayChip(
                      label: 'Open App',
                      icon: LucideIcons.externalLink,
                      selected: false,
                      color: accent,
                      onTap: () => _openExternal(link.url),
                    ),
                  ],
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: ClayButton(
                        label: 'Open in ${link.platform.label}',
                        icon: LucideIcons.externalLink,
                        color: accent,
                        compact: true,
                        expanded: true,
                        onPressed: () => _openExternal(link.url),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Your ${link.platform.label} app plays in full quality while Dotaro’s timer & offline Ambient stay active.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _openExternal(String rawUrl) async {
    final trimmed = rawUrl.trim();
    final normalized = trimmed.contains('://') ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(normalized);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Keep non-fatal if target scheme/app is unavailable
    }
  }
}
