import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../domain/models.dart';
import '../services/ambient_sound_service.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';

/// Calming Organic-Clay Focus Room backed by TempoController's persistent
/// wall-clock Pomodoro engine (never drifts when backgrounded or locked, and
/// continues cleanly as a floating mini-pill when browsing other tabs).
class FocusScreen extends StatefulWidget {
  const FocusScreen({
    super.key,
    required this.controller,
    this.linkedItem,
  });

  final TempoController controller;
  final TempoItemModel? linkedItem;

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.linkedItem != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.controller.startFocusFor(widget.linkedItem);
      });
    }
  }

  String _formatClock(int secs) {
    final m = (secs ~/ 60).toString().padLeft(2, '0');
    final s = (secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final isBreak = ctrl.focusIsBreak;
        final running = ctrl.focusRunning;
        final totalSecs = ctrl.focusTotalSeconds;
        final remainingSecs = ctrl.focusRemainingSeconds;
        final accent = isBreak ? p.routine : p.deadline;
        final remainingRatio = totalSecs == 0 ? 0.0 : (remainingSecs / totalSecs);
        final selectedItem = ctrl.focusLinkedItem;

        final sessions = ctrl.focusSessions;
        final totalMinutes =
            sessions.fold<int>(0, (sum, s) => sum + s.durationMinutes);
        final activeItems = ctrl.items
            .where((i) => !i.isDeleted && i.status == ItemStatus.active)
            .toList();

        return Scaffold(
          body: AmbientMeshBackground(
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                children: [
                  Row(
                    children: [
                      ClayIconButton(
                        icon: LucideIcons.arrowLeft,
                        tooltip: 'Back',
                        onPressed: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Focus Room',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                      ClayCard(
                        borderRadius: 16,
                        elevation: 0.6,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: Text(
                          '$totalMinutes min',
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(color: accent),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Gliding preset morph bar
                  ClayMorphSegmentBar(
                    labels: TempoController.focusPresets
                        .map((e) => e.label)
                        .toList(),
                    selectedIndex: ctrl.focusPresetIndex,
                    activeColor: accent,
                    onSelected: ctrl.selectFocusPreset,
                  ),
                  const SizedBox(height: 16),

                  // Sculpted Ceramic Stage with Breathing OrganicClayContour
                  GlassSurface(
                    strong: true,
                    tint: isBreak ? p.routineCard : p.deadlineCard,
                    borderRadius: 34,
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isBreak ? 'RECHARGE' : 'DEEP FOCUS',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: accent,
                                          letterSpacing: 1.2,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    running
                                        ? 'Stays active even if you switch tabs'
                                        : 'Press start whenever you’re ready',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            const ClaySculpture(
                              assetName: 'clay_pomodoro.png',
                              fallbackIcon: LucideIcons.timer,
                              fallbackColor: Color(0xFFD96452),
                              size: 46,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Center(
                          child: OrganicClayContour(
                            color: accent,
                            size: 204,
                            progress: remainingRatio,
                            active: running,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _formatClock(remainingSecs),
                                  style: Theme.of(context)
                                      .textTheme
                                      .displayLarge
                                      ?.copyWith(
                                        fontSize: 44,
                                        color: Colors.white,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                                if (selectedItem != null) ...[
                                  const SizedBox(height: 6),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                    ),
                                    child: Text(
                                      selectedItem.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: Colors.white.withValues(
                                              alpha: 0.90,
                                            ),
                                          ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            ClayIconButton(
                              icon: LucideIcons.rotateCcw,
                              tooltip: 'Reset timer',
                              onPressed: () =>
                                  ctrl.selectFocusPreset(ctrl.focusPresetIndex),
                            ),
                            const SizedBox(width: 14),
                            ClayButton(
                              label: running ? 'Pause' : 'Start Focus',
                              icon: running
                                  ? LucideIcons.pause
                                  : LucideIcons.play,
                              color: accent,
                              onPressed: ctrl.toggleFocusStartPause,
                            ),
                            const SizedBox(width: 14),
                            ClayIconButton(
                              icon: LucideIcons.checkCheck,
                              tooltip: 'Complete & log now',
                              iconColor: p.success,
                              onPressed: () async {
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
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Generative Ambient Focus Soundscapes
                  ClayCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              ctrl.focusSoundscape == FocusSoundscape.off
                                  ? LucideIcons.volumeX
                                  : LucideIcons.volume2,
                              size: 18,
                              color: accent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Ambient Soundscape',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            Text(
                              ctrl.focusSoundscape.label,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: accent),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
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
                              onTap: () => ctrl.setFocusSoundscape(mode),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          AmbientSoundService.isSupported
                              ? (running &&
                                      ctrl.focusSoundscape !=
                                          FocusSoundscape.off
                                  ? 'Playing ${ctrl.focusSoundscape.label.toLowerCase()} softly while your timer runs.'
                                  : 'Plays automatically while your Focus timer is running.')
                              : 'Preference saved · live generative Web audio plays in browser preview.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Link to a task
                  ClayCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Linked Task',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String?>(
                          initialValue: activeItems
                                  .any((i) => i.id == selectedItem?.id)
                              ? selectedItem?.id
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            hintText: 'Choose an item to focus on',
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
                          onChanged: (id) => ctrl.setFocusLinkedItem(id),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Recent Sessions
                  ClayCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Recent Sessions (${sessions.length})',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        if (sessions.isEmpty)
                          Text(
                            'Complete a sprint to see your calm focus log here.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          )
                        else
                          ...sessions.take(6).map((s) {
                            final item = ctrl.items
                                .where((i) => i.id == s.itemId)
                                .firstOrNull;
                            return ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading:
                                  Icon(LucideIcons.flame, color: p.deadline),
                              title: Text(item?.title ?? 'Deep Focus Sprint'),
                              subtitle: Text(
                                DateFormat('EEE d MMM, HH:mm')
                                    .format(s.startedAt),
                              ),
                              trailing: Text(
                                '${s.durationMinutes}m',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(color: p.deadline),
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
