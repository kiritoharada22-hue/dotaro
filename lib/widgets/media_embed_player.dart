import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import '../services/focus_audio_service.dart';
import '../services/media_link_parser.dart';
import '../services/run_route_service.dart';
import '../services/sound_haptics.dart';
import '../theme/tempo_theme.dart';
import 'clay_glass.dart';
import 'media_embed_stub.dart'
    if (dart.library.js_interop) 'media_embed_web.dart' as embed_impl;

/// Flagship In-App Song & Playlist Player inside Dotaro:
/// - Plays YouTube, YT Music, Spotify, & direct audio links DIRECTLY inside
///   Dotaro via our Discord-bot native audio extractor (`AVPlayer`/`MediaPlayer`)
///   with full Spotify-style Lock Screen cover artwork, live scrubber bar, and
///   AirPods Prev / Play-Pause / Next controls!
/// - Seamlessly falls back to (or toggles to) an inline embedded WebView right
///   inside Dotaro — NEVER forces you out to YouTube or Spotify!
class ActiveMediaLinkPlayer extends StatefulWidget {
  const ActiveMediaLinkPlayer({
    super.key,
    required this.link,
    required this.audioService,
    required this.onClose,
  });

  final FocusMediaLink link;
  final FocusAudioService audioService;
  final VoidCallback onClose;

  @override
  State<ActiveMediaLinkPlayer> createState() => _ActiveMediaLinkPlayerState();
}

class _ActiveMediaLinkPlayerState extends State<ActiveMediaLinkPlayer> {
  bool _forceInlineView = false;

  @override
  void initState() {
    super.initState();
    _kickOffNativeIfNeeded();
  }

  @override
  void didUpdateWidget(covariant ActiveMediaLinkPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.link.id != widget.link.id) {
      _forceInlineView = false;
      _kickOffNativeIfNeeded();
    }
  }

  void _kickOffNativeIfNeeded() {
    if (kIsWeb) return;
    if (widget.audioService.activeSourceLinkId != widget.link.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.audioService.playSavedLink(widget.link);
        }
      });
    }
  }

  Color _platformColor(TempoPalette p) {
    switch (widget.link.platform) {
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
    final link = widget.link;
    final audio = widget.audioService;
    final parsed = MediaLinkParser.parse(link.url, customTitle: link.title);
    final accent = _platformColor(p);
    final embedHeight =
        link.platform == FocusMediaPlatform.spotify ? 156.0 : 204.0;

    return ListenableBuilder(
      listenable: audio,
      builder: (context, _) {
        final isThisLink = audio.activeSourceLinkId == link.id ||
            audio.activeId == link.id;
        final isPlaying = isThisLink && audio.isPlaying;
        final isBuffering = isThisLink &&
            (audio.isBuffering || audio.isResolvingLink);
        final useInline = _forceInlineView ||
            (isThisLink && audio.shouldUseInlineWebView) ||
            (kIsWeb && !parsed.isDirectAudio);
        final dur = isThisLink ? audio.durationSeconds : 0.0;
        final displayTitle =
            (isThisLink && audio.activeTitle.isNotEmpty)
                ? audio.activeTitle
                : link.title;
        final displayArtist =
            (isThisLink && audio.activeArtist.isNotEmpty)
                ? audio.activeArtist
                : link.platform.label;
        final artUrl = isThisLink ? audio.activeArtworkUrl : null;
        final queue = isThisLink ? audio.queue : const [];

        final inlineWidget = (useInline && parsed.embedUrl != null)
            ? embed_impl.buildWebMediaEmbed(
                embedUrl: parsed.embedUrl!,
                height: embedHeight,
              )
            : null;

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
              // Album Artwork + Track Title + Artist + Close
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 46,
                      height: 46,
                      color: accent.withValues(alpha: p.isDark ? 0.25 : 0.14),
                      child: (artUrl != null && artUrl.isNotEmpty)
                          ? Image.network(
                              artUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Icon(
                                LucideIcons.disc3,
                                size: 20,
                                color: accent,
                              ),
                            )
                          : Icon(
                              parsed.isDirectAudio
                                  ? LucideIcons.disc3
                                  : LucideIcons.music,
                              size: 20,
                              color: accent,
                            ),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isBuffering
                              ? (audio.isResolvingLink
                                  ? 'Loading audio stream...'
                                  : 'Buffering...')
                              : (useInline
                                  ? '$displayArtist · Playing in Dotaro'
                                  : '$displayArtist · Lock Screen ready'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(color: accent),
                        ),
                      ],
                    ),
                  ),
                  if (!kIsWeb && parsed.embedUrl != null && !parsed.isDirectAudio)
                    IconButton(
                      tooltip: useInline
                          ? 'Switch to Lock Screen Audio'
                          : 'Open inline player view',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        SoundHaptics.tap();
                        setState(() => _forceInlineView = !_forceInlineView);
                        if (!_forceInlineView) {
                          audio.playSavedLink(link);
                        } else {
                          audio.stop();
                        }
                      },
                      icon: Icon(
                        useInline ? LucideIcons.headphones : LucideIcons.tv,
                        size: 16,
                        color: p.textSecondary,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Close player',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      if (isThisLink) audio.stop();
                      widget.onClose();
                    },
                    icon: Icon(LucideIcons.x, size: 16, color: p.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (inlineWidget != null) ...[
                if (kIsWeb)
                  inlineWidget
                else
                  Container(
                    height: embedHeight,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: p.claySurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: p.clayBorder),
                    ),
                    child: inlineWidget,
                  ),
                const SizedBox(height: 8),
                Text(
                  'Playing directly inside Dotaro · Ambient mixes softly underneath.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ] else if (useInline && parsed.embedUrl == null) ...[
                Text(
                  'Could not extract direct audio from this short link — paste the full YouTube or Spotify URL to play in-app.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: p.warning,
                      ),
                ),
                const SizedBox(height: 8),
                ClayButton(
                  label: 'Retry In-App Audio',
                  icon: LucideIcons.refreshCw,
                  color: accent,
                  compact: true,
                  onPressed: () {
                    SoundHaptics.tap();
                    setState(() => _forceInlineView = false);
                    audio.playSavedLink(link);
                  },
                ),
              ] else ...[
                // Live Scrubber Bar (scoped to positionNotifier -> 0 full-tree rebuilds!)
                if (dur > 1.0) ...[
                  ValueListenableBuilder<double>(
                    valueListenable: audio.positionNotifier,
                    builder: (context, rawPos, _) {
                      final pos = isThisLink ? rawPos.clamp(0.0, dur) : 0.0;
                      return Column(
                        children: [
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3.5,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 12,
                              ),
                            ),
                            child: Slider(
                              value: pos,
                              min: 0.0,
                              max: dur,
                              activeColor: accent,
                              inactiveColor: p.clayBorder,
                              onChanged: (v) => audio.seekTo(v),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  RunRouteService.formatDuration(pos.round()),
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                                Text(
                                  RunRouteService.formatDuration(dur.round()),
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                ],

                // Spotify-Style Transport Row (Prev · Play/Pause · Next · Stop)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (queue.length > 1)
                      IconButton(
                        tooltip: 'Previous track',
                        onPressed: () {
                          SoundHaptics.tap();
                          audio.skipPrevious();
                        },
                        icon: Icon(
                          LucideIcons.skipBack,
                          size: 19,
                          color: p.textPrimary,
                        ),
                      ),
                    const SizedBox(width: 6),
                    ClayButton(
                      label: isBuffering
                          ? 'Loading...'
                          : (isPlaying ? 'Pause' : 'Play In-App'),
                      icon: isPlaying ? LucideIcons.pause : LucideIcons.play,
                      color: accent,
                      compact: true,
                      loading: isBuffering,
                      onPressed: () {
                        SoundHaptics.tap();
                        if (!isThisLink) {
                          audio.playSavedLink(link);
                        } else {
                          audio.togglePlayPause();
                        }
                      },
                    ),
                    const SizedBox(width: 6),
                    if (queue.length > 1)
                      IconButton(
                        tooltip: 'Next track',
                        onPressed: () {
                          SoundHaptics.tap();
                          audio.skipNext();
                        },
                        icon: Icon(
                          LucideIcons.skipForward,
                          size: 19,
                          color: p.textPrimary,
                        ),
                      ),
                  ],
                ),

                // Compact Playlist Queue Preview (rolling 5-track window centered on active track!)
                if (queue.length > 1) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Up Next (${audio.queueIndex + 1}/${queue.length})',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: p.textMuted,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 6),
                  ...() {
                    final maxStart = math.max(0, queue.length - 5);
                    final startIdx = (audio.queueIndex - 1).clamp(0, maxStart);
                    final endIdx = math.min(queue.length, startIdx + 5);
                    return [
                      for (var idx = startIdx; idx < endIdx; idx++)
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            SoundHaptics.tap();
                            audio.playQueueTrackAt(idx);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 5,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  idx == audio.queueIndex
                                      ? LucideIcons.volume2
                                      : LucideIcons.music,
                                  size: 13,
                                  color: idx == audio.queueIndex
                                      ? accent
                                      : p.textMuted,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${queue[idx].title} · ${queue[idx].artist}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: idx == audio.queueIndex
                                              ? p.textPrimary
                                              : p.textSecondary,
                                          fontWeight: idx == audio.queueIndex
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ];
                  }(),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}
