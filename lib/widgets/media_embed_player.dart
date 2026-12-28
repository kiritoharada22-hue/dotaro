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

/// Flagship 2-Tier In-App Song & Playlist Player inside Dotaro:
/// - **Tier 3 (When Private Audio Server is set in Settings):** Native iOS
///   `AVPlayer` / Android `MediaPlayer` with full Spotify-style Lock Screen
///   cover artwork, live scrubber bar, AirPods Prev/Play-Pause/Next, ad-free &
///   screen-off playback.
/// - **Tier 1 (Zero-Setup Default):** Plays full-length YouTube videos &
///   duration-matched Spotify tracks right inside Dotaro's Referer-fixed in-app
///   player with full Up Next queue, Prev/Next buttons, auto-advance on track
///   end, and automatic in-app `m.youtube.com` fallback if a label blocks embeds
///   — NEVER traps you in a 30s Spotify preview or forces you to open YouTube!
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
  bool _forceMobileWebMode = false;
  String? _lastActiveYtId;

  @override
  void initState() {
    super.initState();
    _kickOffResolveIfNeeded();
  }

  @override
  void didUpdateWidget(covariant ActiveMediaLinkPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.link.id != widget.link.id) {
      _forceInlineView = false;
      _forceMobileWebMode = false;
      _kickOffResolveIfNeeded();
    }
  }

  void _kickOffResolveIfNeeded() {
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

    return ListenableBuilder(
      listenable: audio,
      builder: (context, _) {
        final isThisLink = audio.activeSourceLinkId == link.id ||
            audio.activeId == link.id;
        final isPlaying = isThisLink && audio.isPlaying;
        final isBuffering = isThisLink &&
            (audio.isBuffering || audio.isResolvingLink);
        final activeYtId = isThisLink ? audio.activeYoutubeVideoId : null;
        if (activeYtId != _lastActiveYtId) {
          _lastActiveYtId = activeYtId;
          if (_forceMobileWebMode) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _forceMobileWebMode) {
                setState(() => _forceMobileWebMode = false);
              }
            });
          }
        }
        final fallbackYtIds =
            isThisLink ? audio.activeFallbackYoutubeIds : const <String>[];
        final useInline = _forceInlineView ||
            (isThisLink && audio.shouldUseInlineWebView) ||
            (kIsWeb && !parsed.isDirectAudio && !audio.usedPrivateServer);
        final dur = isThisLink ? audio.durationSeconds : 0.0;
        final displayTitle = (isThisLink && audio.activeTitle.isNotEmpty)
            ? audio.activeTitle
            : link.title;
        final displayArtist = (isThisLink && audio.activeArtist.isNotEmpty)
            ? audio.activeArtist
            : link.platform.label;
        final artUrl = isThisLink ? audio.activeArtworkUrl : null;
        final queue = isThisLink ? audio.queue : const [];
        final hasMatchedYoutube = activeYtId != null && activeYtId.isNotEmpty;

        // Give m.youtube.com fallback extra height so video controls & play bar fit cleanly
        final embedHeight = _forceMobileWebMode
            ? 250.0
            : (hasMatchedYoutube
                ? 206.0
                : (link.platform == FocusMediaPlatform.spotify
                    ? 156.0
                    : 206.0));

        final effectiveEmbedUrl = hasMatchedYoutube
            ? 'https://www.youtube.com/embed/$activeYtId?autoplay=1&playsinline=1&rel=0'
            : (parsed.embedUrl ?? '');

        final inlineWidget =
            (useInline && !isBuffering && effectiveEmbedUrl.isNotEmpty)
                ? embed_impl.buildWebMediaEmbed(
                    embedUrl: effectiveEmbedUrl,
                    height: embedHeight,
                    youtubeVideoId: activeYtId,
                    fallbackYoutubeIds: fallbackYtIds,
                    forceMobileWebView: _forceMobileWebMode,
                    onTrackEnded: () => audio.handleInlineTrackEnded(),
                    onSwitchedToMobileWeb: (switched) {
                      if (switched && mounted && !_forceMobileWebMode) {
                        setState(() => _forceMobileWebMode = true);
                      }
                    },
                  )
                : null;

        final statusLine = isBuffering
            ? (audio.statusMessage ??
                (audio.isResolvingLink
                    ? 'Matching full audio...'
                    : 'Buffering...'))
            : (useInline
                ? (audio.statusMessage ??
                    (hasMatchedYoutube
                        ? '$displayArtist · Full Track In-App'
                        : '$displayArtist · Playing in Dotaro'))
                : (audio.usedPrivateServer
                    ? '$displayArtist · Lock Screen · Server'
                    : '$displayArtist · Lock Screen ready'));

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
              // Album Artwork + Track Title + Status Badge + Controls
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
                          statusLine,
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
                  if (!kIsWeb && useInline && hasMatchedYoutube)
                    IconButton(
                      tooltip: _forceMobileWebMode
                          ? 'Switch to Clean Player'
                          : 'Switch to Full Web Player',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        SoundHaptics.tap();
                        setState(
                          () => _forceMobileWebMode = !_forceMobileWebMode,
                        );
                      },
                      icon: Icon(
                        _forceMobileWebMode
                            ? LucideIcons.tv
                            : LucideIcons.globe,
                        size: 16,
                        color: p.textSecondary,
                      ),
                    ),
                  if (!kIsWeb &&
                      audio.serverConfig.isConfigured &&
                      !parsed.isDirectAudio)
                    IconButton(
                      tooltip: useInline
                          ? 'Switch to Lock Screen Audio (Server)'
                          : 'Switch to In-App Player',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        SoundHaptics.tap();
                        setState(() => _forceInlineView = !_forceInlineView);
                        if (!_forceInlineView) {
                          audio.playSavedLink(link);
                        } else {
                          audio.switchActiveTrackToInline();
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
                if (queue.length > 1) ...[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ClayButton(
                        label: 'Prev',
                        icon: LucideIcons.skipBack,
                        color: p.claySurface,
                        textColor: p.textPrimary,
                        compact: true,
                        onPressed: () {
                          SoundHaptics.tap();
                          setState(() => _forceMobileWebMode = false);
                          audio.skipPrevious();
                        },
                      ),
                      const SizedBox(width: 10),
                      ClayButton(
                        label: 'Next Track',
                        icon: LucideIcons.skipForward,
                        color: accent,
                        compact: true,
                        onPressed: () {
                          SoundHaptics.tap();
                          setState(() => _forceMobileWebMode = false);
                          audio.skipNext();
                        },
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  hasMatchedYoutube
                      ? (link.platform == FocusMediaPlatform.spotify
                          ? 'Full-length matched track inside Dotaro · Ambient mixes softly underneath.'
                          : 'Playing full track inside Dotaro · Tap globe icon if a label restricts embeds.')
                      : 'Playing directly inside Dotaro · Ambient mixes softly underneath.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ] else if (useInline && !isBuffering && effectiveEmbedUrl.isEmpty) ...[
                Text(
                  'Could not resolve this short link — paste the full YouTube or Spotify URL to play in-app.',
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
                    setState(() {
                      _forceInlineView = false;
                      _forceMobileWebMode = false;
                    });
                    audio.playSavedLink(link);
                  },
                ),
              ] else ...[
                // Live Scrubber Bar (scoped to positionNotifier -> 0 full-tree rebuilds!)
                if (dur > 1.0 && !useInline) ...[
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

                // Spotify-Style Transport Row (Prev · Play/Pause · Next)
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
              ],

              // Full Up Next Playlist Queue (shown in BOTH Tier 1 & Tier 3!)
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
                          setState(() => _forceMobileWebMode = false);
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
          ),
        );
      },
    );
  }
}
