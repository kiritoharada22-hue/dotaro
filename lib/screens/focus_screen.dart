import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../domain/models.dart';
import '../services/ambient_sound_service.dart';
import '../services/focus_audio_service.dart';
import '../services/media_link_parser.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/ceramic_focus_widgets.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import '../widgets/media_embed_player.dart';

/// Dotaro Focus Room — Full-Canvas Tactile Ceramic Instrument (Dieter Rams ×
/// Not Boring Timer aesthetic):
/// - ZERO heavy card box trapping the timer! The sculpted draggable ceramic
///   dial floats directly on the luminous pearl/obsidian studio canvas.
/// - Crisp Obsidian hardware transport controls + 15s Ceramic Breath Warm-Up
/// - Miniature Tactile Ceramic Hi-Fi Soundtrack Console (`Ambient` · `24/7 Radio` · `My Links`)
/// - Clean inline subtasks & expandable Linked Dot / Sprints footer
class FocusScreen extends StatefulWidget {
  const FocusScreen({
    super.key,
    required this.controller,
    this.linkedItem,
    this.embeddedInShell = false,
    this.audioOnly = false,
    this.audioHeader,
  });

  final TempoController controller;
  final TempoItemModel? linkedItem;
  final bool embeddedInShell;
  final bool audioOnly;
  final Widget? audioHeader;

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  final FocusAudioService _audio = FocusAudioService.instance;

  int _soundTabIndex = 0; // 0 = Ambient, 1 = 24/7 Radio, 2 = My Links
  String? _activeLinkId;
  bool _showDetails = false;

  Timer? _breathTimer;
  int _breathElapsed = 0;
  bool get _inBreathWarmup => _breathTimer != null;

  @override
  void initState() {
    super.initState();
    // Restore active Soundtrack Deck tab & link when returning from mini-pill or another World!
    if (_audio.activeSourceLinkId != null) {
      _soundTabIndex = 2;
      _activeLinkId = _audio.activeSourceLinkId;
    } else if (_audio.activeStation != null) {
      _soundTabIndex = 1;
    }
    if (widget.linkedItem != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.controller.startFocusFor(widget.linkedItem);
      });
    }
  }

  @override
  void dispose() {
    _breathTimer?.cancel();
    super.dispose();
  }

  void _startBreathWarmup() {
    if (_inBreathWarmup) {
      _cancelBreathWarmup(autoStart: false);
      return;
    }
    SoundHaptics.tap();
    setState(() => _breathElapsed = 0);
    _breathTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_breathElapsed >= 14) {
        _cancelBreathWarmup(autoStart: true);
      } else {
        setState(() => _breathElapsed++);
      }
    });
  }

  void _cancelBreathWarmup({required bool autoStart}) {
    _breathTimer?.cancel();
    _breathTimer = null;
    if (mounted) setState(() => _breathElapsed = 0);
    if (autoStart && !widget.controller.focusRunning) {
      SoundHaptics.checkDone();
      widget.controller.toggleFocusStartPause();
    }
  }

  String get _breathPrompt {
    if (_breathElapsed < 4) return 'Inhale...';
    if (_breathElapsed < 6) return 'Hold...';
    if (_breathElapsed < 12) return 'Exhale...';
    return 'Begin';
  }

  double get _breathScale {
    if (!_inBreathWarmup) return 1.0;
    if (_breathElapsed < 4) return 1.07;
    if (_breathElapsed < 6) return 1.07;
    if (_breathElapsed < 12) return 0.94;
    return 1.0;
  }

  String _formatClock(int secs) {
    final m = (secs ~/ 60).toString().padLeft(2, '0');
    final s = (secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _showAddMediaLinkDialog() async {
    final urlCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    String? errorMsg;

    final created = await showDialog<FocusMediaLink>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) {
        final p = TempoPalette.of(ctx);
        return StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: const Text('Add Focus Audio'),
            content: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Paste a YouTube, Spotify, SoundCloud, or direct .mp3/.m3u8 link.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: urlCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Link URL',
                      hintText: 'https://open.spotify.com/...',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Label (optional)',
                      hintText: 'Late Night Vinyl',
                    ),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: TextStyle(
                        color: Theme.of(ctx).colorScheme.error,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                    ),
                    onPressed: () async {
                      try {
                        final f = await FilePicker.pickFile(
                          type: FileType.custom,
                          allowedExtensions: const [
                            'mp3',
                            'm4a',
                            'wav',
                            'aac',
                            'ogg',
                          ],
                        );
                        if (f != null && ctx.mounted) {
                          final link = MediaLinkParser.buildModel(
                            f.path ?? f.name,
                            customTitle: titleCtrl.text.trim().isNotEmpty
                                ? titleCtrl.text.trim()
                                : f.name,
                          );
                          Navigator.pop(ctx, link);
                        }
                      } catch (_) {}
                    },
                    icon: Icon(LucideIcons.fileAudio, size: 16, color: p.accent),
                    label: const Text('Local Audio (.mp3 / .m4a)'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final raw = urlCtrl.text.trim();
                  if (raw.isEmpty) {
                    setDlg(
                      () => errorMsg = 'Paste a link URL or pick a local audio file.',
                    );
                    return;
                  }
                  Navigator.pop(
                    ctx,
                    MediaLinkParser.buildModel(raw, customTitle: titleCtrl.text),
                  );
                },
                child: const Text('Add'),
              ),
            ],
          ),
        );
      },
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        urlCtrl.dispose();
        titleCtrl.dispose();
      });
    });

    if (created != null) {
      SoundHaptics.checkDone();
      await widget.controller.addFocusMediaLink(created);
      if (mounted) {
        setState(() {
          _soundTabIndex = 2;
          _activeLinkId = created.id;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.controller,
        widget.controller.focusTickNotifier,
        _audio,
      ]),
      builder: (context, _) {
        final ctrl = widget.controller;
        final isBreak = ctrl.focusIsBreak;
        final isFlow = ctrl.focusIsFlowtime;
        final running = ctrl.focusRunning;
        final totalSecs = ctrl.focusTotalSeconds;
        final remainingSecs = ctrl.focusRemainingSeconds;
        final elapsedSecs = ctrl.focusElapsedSeconds;
        final accent = isBreak
            ? p.routine
            : (isFlow ? p.schedule : p.deadline);

        // Dedicated top-level Focus -> Audio tab: full Song Player immediately above the fold!
        if (widget.audioOnly) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 148),
            children: [
              if (widget.audioHeader != null) ...[
                widget.audioHeader!,
                const SizedBox(height: 12),
              ],
              _buildSoundtrackConsole(context, p, ctrl, accent),
            ],
          );
        }

        final dialMinutes = (totalSecs / 60).round().clamp(5, 90);
        final progressRatio = isFlow
            ? ((elapsedSecs % 1500) / 1500.0).clamp(0.05, 1.0)
            : (totalSecs == 0 ? 0.0 : (remainingSecs / totalSecs));
        final glazeProgress = isFlow
            ? (elapsedSecs / 1500.0).clamp(0.0, 1.0)
            : (1.0 - progressRatio).clamp(0.0, 1.0);
        final dialEnabled = !running && !isFlow && !isBreak && !_inBreathWarmup;

        final selectedItem = ctrl.focusLinkedItem;
        final sessions = ctrl.focusSessions;
        final totalMinutes =
            sessions.fold<int>(0, (sum, s) => sum + s.durationMinutes);
        final activeItems = ctrl.items
            .where((i) => !i.isDeleted && i.status == ItemStatus.active)
            .toList();

        final listBody = ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            widget.embeddedInShell ? 6 : 10,
            20,
            widget.embeddedInShell ? 136 : 36,
          ),
          children: [
            if (!widget.embeddedInShell) ...[
              // 1. Minimal Instrument Top Bar
              Row(
                children: [
                  ClayIconButton(
                    icon: LucideIcons.arrowLeft,
                    tooltip: 'Back',
                    size: 40,
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Focus',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        Text(
                          '$totalMinutes min · ${ctrl.firedVesselsCount} ${ctrl.firedVesselsCount == 1 ? 'vessel' : 'vessels'}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Tooltip(
                    message:
                        'Kiln glaze ${(glazeProgress * 100).round()}% fired',
                    child: CeramicKilnVessel(
                      progress: glazeProgress,
                      glazeColor: accent,
                      size: 38,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$totalMinutes min focused · ${ctrl.firedVesselsCount} ${ctrl.firedVesselsCount == 1 ? 'vessel' : 'vessels'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message:
                        'Kiln glaze ${(glazeProgress * 100).round()}% fired',
                    child: CeramicKilnVessel(
                      progress: glazeProgress,
                      glazeColor: accent,
                      size: 34,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],

                  // 2. Clean Hardware Mode Selector (`25m · 50m · Flow · Break`)
                  ClayMorphSegmentBar(
                    labels: TempoController.focusPresets
                        .map((e) => e.label)
                        .toList(),
                    selectedIndex: ctrl.focusPresetIndex,
                    height: 38,
                    activeColor: p.isDark ? accent : p.textPrimary,
                    onSelected: (idx) {
                      if (_inBreathWarmup) _cancelBreathWarmup(autoStart: false);
                      ctrl.selectFocusPreset(idx);
                    },
                  ),
                  const SizedBox(height: 24),

                  // 3. FULL-CANVAS FLOATING SCULPTED CERAMIC DIAL (Zero Card Box!)
                  Center(
                    child: DraggableClayDial(
                      accent: accent,
                      progress: progressRatio,
                      active: running || _inBreathWarmup,
                      dialEnabled: dialEnabled,
                      minutes: dialMinutes,
                      breathScale: _breathScale,
                      size: 256,
                      onMinutesChanged: ctrl.setCustomFocusMinutes,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _inBreathWarmup
                                ? '${(15 - _breathElapsed).clamp(1, 15)}s'
                                : _formatClock(
                                    isFlow ? elapsedSecs : remainingSecs,
                                  ),
                            style: Theme.of(context)
                                .textTheme
                                .displayLarge
                                ?.copyWith(
                                  fontSize: 46,
                                  color: Colors.white,
                                  letterSpacing: -1.2,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _inBreathWarmup
                                ? _breathPrompt
                                : (isFlow
                                    ? '+${ctrl.flowEarnedBreakMinutes}m break earned'
                                    : (isBreak
                                        ? 'Recharge'
                                        : (dialEnabled
                                            ? 'Drag ring · ${dialMinutes}m'
                                            : 'Deep focus'))),
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.88),
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Subtle Linked Dot label right under the dial
                  if (selectedItem != null)
                    Center(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () =>
                            setState(() => _showDetails = !_showDetails),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              DotaroBead(color: accent, size: 8),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  selectedItem.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(color: p.textSecondary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  const SizedBox(height: 14),

                  // Quiet Micro-Adjustments (-5m / +5m / Breath 15s / Flow Break)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      if (dialEnabled) ...[
                        _HardwareMicroPill(
                          label: '−5m',
                          onTap: () =>
                              ctrl.setCustomFocusMinutes(dialMinutes - 5),
                        ),
                        _HardwareMicroPill(
                          label: '+5m',
                          onTap: () =>
                              ctrl.setCustomFocusMinutes(dialMinutes + 5),
                        ),
                      ],
                      if (!running && !isBreak)
                        _HardwareMicroPill(
                          label: _inBreathWarmup ? 'Skip breath' : 'Breath 15s',
                          icon: LucideIcons.wind,
                          active: _inBreathWarmup,
                          accent: p.routine,
                          onTap: _inBreathWarmup
                              ? () => _cancelBreathWarmup(autoStart: true)
                              : _startBreathWarmup,
                        ),
                      if (isFlow && elapsedSecs >= 60)
                        _HardwareMicroPill(
                          label: 'Take +${ctrl.flowEarnedBreakMinutes}m break',
                          icon: LucideIcons.coffee,
                          active: true,
                          accent: p.routine,
                          onTap: () async {
                            await ctrl.startEarnedFlowBreak();
                            if (context.mounted) {
                              final msg = ctrl.consumeFocusNotice();
                              if (msg != null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(msg)),
                                );
                              }
                            }
                          },
                        ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Sculpted Obsidian & Porcelain Hardware Transport Puck
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ClayIconButton(
                        icon: LucideIcons.rotateCcw,
                        tooltip: 'Reset timer',
                        size: 46,
                        onPressed: () {
                          if (_inBreathWarmup) {
                            _cancelBreathWarmup(autoStart: false);
                          }
                          ctrl.selectFocusPreset(ctrl.focusPresetIndex);
                        },
                      ),
                      const SizedBox(width: 14),
                      ClayButton(
                        label: running
                            ? 'Pause'
                            : (isFlow ? 'Start Flow' : 'Start'),
                        icon: running ? LucideIcons.pause : LucideIcons.play,
                        color: p.isDark ? accent : p.textPrimary,
                        textColor: Colors.white,
                        onPressed: () {
                          if (_inBreathWarmup) {
                            _cancelBreathWarmup(autoStart: true);
                          } else {
                            ctrl.toggleFocusStartPause();
                          }
                        },
                      ),
                      const SizedBox(width: 14),
                      ClayIconButton(
                        icon: LucideIcons.check,
                        tooltip: 'Complete & fire vessel',
                        size: 46,
                        iconColor: p.routine,
                        onPressed: () async {
                          if (_inBreathWarmup) {
                            _cancelBreathWarmup(autoStart: false);
                          }
                          await ctrl.completeFocusNow();
                          if (context.mounted) {
                            final msg = ctrl.consumeFocusNotice();
                            if (msg != null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(msg)),
                              );
                            }
                          }
                        },
                      ),
                    ],
                  ),

                  // 4. Inline Subtasks (surfaces quietly when linked task has subtasks)
                  if (selectedItem != null &&
                      selectedItem.subtasks.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: Row(
                        children: [
                          Text(
                            'Milestones',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const Spacer(),
                          Text(
                            '${selectedItem.subtasks.where((s) => s.done).length}/${selectedItem.subtasks.length}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    PorcelainGroupedList(
                      children: selectedItem.subtasks
                          .map(
                            (st) => InkWell(
                              onTap: () {
                                SoundHaptics.checkDone();
                                ctrl.toggleSubtask(selectedItem, st.id);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    ClayCheckbox(
                                      checked: st.done,
                                      color: accent,
                                      onTap: () {
                                        SoundHaptics.checkDone();
                                        ctrl.toggleSubtask(selectedItem, st.id);
                                      },
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        st.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              decoration: st.done
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                              color: st.done
                                                  ? p.textMuted
                                                  : p.textPrimary,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],

                  const SizedBox(height: 26),

                  // 5. CERAMIC HI-FI AUDIO CONSOLE (`Ambient` · `24/7 Radio` · `My Links`)
                  _buildSoundtrackConsole(context, p, ctrl, accent),

                  const SizedBox(height: 18),

                  // 6. Quiet Expandable Task Linker & Sprint Log (zero screen clutter!)
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => setState(() => _showDetails = !_showDetails),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.link2,
                            size: 15,
                            color: p.textMuted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Link a dot & sprint log (${sessions.length})',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: p.textSecondary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                          Icon(
                            _showDetails
                                ? LucideIcons.chevronUp
                                : LucideIcons.chevronDown,
                            size: 16,
                            color: p.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),

                  AnimatedSize(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeInOutCubicEmphasized,
                    child: _showDetails
                        ? GlassSurface(
                            borderRadius: 24,
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                DropdownButtonFormField<String?>(
                                  initialValue: activeItems
                                          .any((i) => i.id == selectedItem?.id)
                                      ? selectedItem?.id
                                      : null,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Linked dot',
                                  ),
                                  items: [
                                    const DropdownMenuItem<String?>(
                                      value: null,
                                      child: Text('General Deep Focus'),
                                    ),
                                    ...activeItems.map(
                                      (item) => DropdownMenuItem<String?>(
                                        value: item.id,
                                        child: Text(
                                          '${item.type.label}: ${item.title}',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  ],
                                  onChanged: (id) =>
                                      ctrl.setFocusLinkedItem(id),
                                ),
                                if (sessions.isNotEmpty) ...[
                                  const SizedBox(height: 14),
                                  ...sessions.take(5).map((s) {
                                    final item = ctrl.items
                                        .where((i) => i.id == s.itemId)
                                        .firstOrNull;
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 5,
                                      ),
                                      child: Row(
                                        children: [
                                          DotaroBead(
                                            color: p.deadline,
                                            size: 8,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              item?.title ?? 'Deep Focus',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium,
                                            ),
                                          ),
                                          Text(
                                            '${s.durationMinutes}m · ${DateFormat('d MMM').format(s.startedAt)}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                        ],
                                      ),
                                    );
                                  }),
                                ],
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              );

        if (widget.embeddedInShell) return listBody;
        return Scaffold(
          body: AmbientMeshBackground(
            child: SafeArea(child: listBody),
          ),
        );
      },
    );
  }

  Widget _buildSoundtrackConsole(
    BuildContext context,
    TempoPalette p,
    TempoController ctrl,
    Color accent,
  ) {
    final activeAmbient = ctrl.focusSoundscape != FocusSoundscape.off;
    final activeAudio = _audio.hasActiveSession;
    final activeAudioName = _audio.activeStation?.name ?? _audio.activeTitle;
    final links = ctrl.settings.savedFocusLinks;
    final activeLink = (_soundTabIndex == 2 && _activeLinkId != null)
        ? links.where((l) => l.id == _activeLinkId).firstOrNull
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassSurface(
          strong: true,
          borderRadius: 28,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  DotaroBead(
                    color:
                        activeAudio || activeAmbient ? p.routine : p.textMuted,
                    size: 9,
                    glow: activeAudio || activeAmbient,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Soundtrack Deck',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          activeAudio && activeAmbient
                              ? '$activeAudioName + ${ctrl.focusSoundscape.label}'
                              : activeAudio
                                  ? 'Now Playing · $activeAudioName'
                                  : activeAmbient
                                      ? 'Offline · ${ctrl.focusSoundscape.label}'
                                      : 'Offline ambient, 24/7 radio & links',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (activeAudio)
                    ClayIconButton(
                      icon: LucideIcons.square,
                      tooltip: 'Stop audio',
                      size: 34,
                      color: p.deadlineSoft,
                      iconColor: p.deadline,
                      onPressed: () => _audio.stop(),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              ClayMorphSegmentBar(
                labels: const ['Ambient', '24/7 Radio', 'My Links'],
                selectedIndex: _soundTabIndex,
                height: 38,
                activeColor: p.isDark ? accent : p.textPrimary,
                onSelected: (idx) => setState(() => _soundTabIndex = idx),
              ),
              const SizedBox(height: 14),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                child: _soundTabIndex == 0
                    ? _buildAmbientTab(context, p, ctrl, accent)
                    : _soundTabIndex == 1
                        ? _buildRadioTab(context, p, ctrl)
                        : _buildLinksTab(context, p, ctrl, accent),
              ),
            ],
          ),
        ),
        // Render inline YouTube/Spotify player OUTSIDE BackdropFilter/AnimatedSwitcher
        // so HtmlElementView / WKWebView aligns pixel-perfect at every scroll offset!
        if (activeLink != null) ...[
          const SizedBox(height: 12),
          ActiveMediaLinkPlayer(
            link: activeLink,
            audioService: _audio,
            onClose: () => setState(() => _activeLinkId = null),
          ),
        ],
      ],
    );
  }

  Widget _buildAmbientTab(
    BuildContext context,
    TempoPalette p,
    TempoController ctrl,
    Color accent,
  ) {
    final volPct = (ctrl.settings.ambientVolume * 100).round();
    return Column(
      key: const ValueKey('tab-ambient'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: FocusSoundscape.values.map((mode) {
            final icon = switch (mode) {
              FocusSoundscape.off => LucideIcons.volumeX,
              FocusSoundscape.rain => LucideIcons.cloudRain,
              FocusSoundscape.brown => LucideIcons.wind,
              FocusSoundscape.drone => LucideIcons.sparkles,
            };
            return ClayChip(
              label: mode.label,
              icon: icon,
              selected: ctrl.focusSoundscape == mode,
              color: accent,
              onTap: () => ctrl.setFocusSoundscape(mode, previewNow: true),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: p.clayWell,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.volume1, size: 15, color: p.textMuted),
              Expanded(
                child: Slider(
                  value: ctrl.settings.ambientVolume.clamp(0.0, 1.0),
                  min: 0.0,
                  max: 1.0,
                  activeColor: p.isDark ? accent : p.textPrimary,
                  inactiveColor: p.clayBorder,
                  onChanged: (v) => ctrl.setAmbientVolume(v),
                ),
              ),
              SizedBox(
                width: 36,
                child: Text(
                  '$volPct%',
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '100% offline & screen-off ready — mixes softly underneath Radio or your own apps.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildRadioTab(
    BuildContext context,
    TempoPalette p,
    TempoController ctrl,
  ) {
    final activeStation = _audio.activeStation ??
        FocusAudioService.builtInStations
            .where((s) => s.id == ctrl.settings.selectedRadioStationId)
            .firstOrNull ??
        FocusAudioService.builtInStations.first;
    final stationAccent = Color(activeStation.accentHex);

    return Column(
      key: const ValueKey('tab-radio'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.clayWell,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              CeramicVinylDisc(
                playing: _audio.isPlaying && _audio.activeStation != null,
                labelColor: stationAccent,
                size: 48,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _audio.isBuffering
                          ? 'Tuning in...'
                          : (_audio.isPlaying
                              ? 'On air · Ad-free'
                              : '24/7 Ad-free'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: stationAccent,
                          ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      activeStation.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      activeStation.tagline,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ClayIconButton(
                icon: _audio.isPlaying && _audio.activeId == activeStation.id
                    ? LucideIcons.pause
                    : LucideIcons.play,
                tooltip: _audio.isPlaying ? 'Pause radio' : 'Play radio',
                size: 42,
                filled: true,
                color: p.isDark ? stationAccent : p.textPrimary,
                onPressed: () {
                  SoundHaptics.tap();
                  ctrl.selectRadioStation(activeStation.id);
                  _audio.toggleStation(activeStation);
                },
              ),
            ],
          ),
        ),
        if (_audio.errorMessage != null) ...[
          const SizedBox(height: 8),
          Text(
            _audio.errorMessage!,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: p.danger),
          ),
        ],
        const SizedBox(height: 10),
        // Clean hairline-separated station list (zero stacked boxed rows!)
        Column(
          children: [
            for (var i = 0;
                i < FocusAudioService.builtInStations.length;
                i++) ...[
              _buildStationRow(
                context,
                p,
                ctrl,
                FocusAudioService.builtInStations[i],
                activeStation.id == FocusAudioService.builtInStations[i].id,
              ),
              if (i < FocusAudioService.builtInStations.length - 1)
                Divider(
                  height: 1,
                  thickness: 0.6,
                  color: p.clayBorder.withValues(alpha: 0.6),
                ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        _buildStreamVolumeSlider(context, p, stationAccent, 'Radio Volume'),
      ],
    );
  }

  Widget _buildStreamVolumeSlider(
    BuildContext context,
    TempoPalette p,
    Color accent,
    String label,
  ) {
    final volPct = (_audio.volume * 100).round();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: p.clayWell,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.volume2, size: 15, color: p.textMuted),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall,
          ),
          Expanded(
            child: Slider(
              value: _audio.volume.clamp(0.0, 1.0),
              min: 0.0,
              max: 1.0,
              activeColor: p.isDark ? accent : p.textPrimary,
              inactiveColor: p.clayBorder,
              onChanged: (v) => _audio.setVolume(v),
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(
              '$volPct%',
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStationRow(
    BuildContext context,
    TempoPalette p,
    TempoController ctrl,
    FocusRadioStation st,
    bool isSelected,
  ) {
    final isCurrent = _audio.activeId == st.id && _audio.isPlaying;
    final stColor = Color(st.accentHex);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        SoundHaptics.tap();
        ctrl.selectRadioStation(st.id);
        _audio.toggleStation(st);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Row(
          children: [
            DotaroBead(color: stColor, size: 10, glow: isCurrent),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    st.name,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: isSelected ? stColor : p.textPrimary,
                        ),
                  ),
                  Text(
                    st.tagline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Icon(
              isCurrent ? LucideIcons.volume2 : LucideIcons.play,
              size: 15,
              color: isCurrent ? stColor : p.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLinksTab(
    BuildContext context,
    TempoPalette p,
    TempoController ctrl,
    Color accent,
  ) {
    final links = ctrl.settings.savedFocusLinks;

    return Column(
      key: const ValueKey('tab-links'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Vinyl Shelf (${links.length})',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            ClayChip(
              label: 'Add Link / File',
              icon: LucideIcons.plus,
              selected: true,
              color: p.isDark ? accent : p.textPrimary,
              onTap: _showAddMediaLinkDialog,
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (links.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: p.clayWell,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Icon(LucideIcons.disc3, size: 26, color: p.textMuted),
                const SizedBox(height: 6),
                Text(
                  'Paste YouTube, Spotify, SoundCloud or local audio',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          )
        else
          Column(
            children: [
              for (var i = 0; i < links.length; i++) ...[
                _buildSavedLinkRow(context, p, ctrl, links[i]),
                if (i < links.length - 1)
                  Divider(
                    height: 1,
                    thickness: 0.6,
                    color: p.clayBorder.withValues(alpha: 0.6),
                  ),
              ],
            ],
          ),
        const SizedBox(height: 10),
        _buildStreamVolumeSlider(context, p, accent, 'Music Volume'),
      ],
    );
  }

  Widget _buildSavedLinkRow(
    BuildContext context,
    TempoPalette p,
    TempoController ctrl,
    FocusMediaLink link,
  ) {
    final selected = _activeLinkId == link.id;
    final platColor = switch (link.platform) {
      FocusMediaPlatform.spotify => p.routine,
      FocusMediaPlatform.youtube => p.deadline,
      FocusMediaPlatform.soundcloud => p.warning,
      FocusMediaPlatform.local => p.accent,
      FocusMediaPlatform.stream => p.schedule,
    };
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        SoundHaptics.tap();
        setState(() => _activeLinkId = selected ? null : link.id);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
        child: Row(
          children: [
            DotaroBead(color: platColor, size: 11, glow: selected),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    link.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: selected ? platColor : p.textPrimary,
                        ),
                  ),
                  Text(
                    link.subtitle.isNotEmpty
                        ? link.subtitle
                        : link.platform.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Remove from shelf',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                if (_audio.activeSourceLinkId == link.id ||
                    _audio.activeId == link.id) {
                  _audio.stop();
                }
                if (_activeLinkId == link.id) {
                  setState(() => _activeLinkId = null);
                }
                ctrl.removeFocusMediaLink(link.id);
              },
              icon: Icon(LucideIcons.trash2, size: 15, color: p.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _HardwareMicroPill extends StatelessWidget {
  const _HardwareMicroPill({
    required this.label,
    required this.onTap,
    this.icon,
    this.active = false,
    this.accent,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool active;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final c = accent ?? p.textPrimary;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        SoundHaptics.tap();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: active ? c.withValues(alpha: 0.16) : p.clayWell,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13.5, color: active ? c : p.textSecondary),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: active ? c : p.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
