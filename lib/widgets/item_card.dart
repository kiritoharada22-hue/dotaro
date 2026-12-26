import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../domain/models.dart';
import '../domain/streak_engine.dart';
import '../services/sound_haptics.dart';
import '../services/widget_sync_service.dart';
import '../theme/tempo_theme.dart';
import 'clay_glass.dart';

/// Calm editorial clay item row:
/// - Maximum 2 clean lines (Title + single quiet middot metadata summary)
/// - Square-to-circle morphing checkbox
/// - Smooth fold/compression into a recessed warm clay tile when completed
/// - Supports seamless ClayMorphRoute expansion via [onTapWithContext]
class TempoItemCard extends StatelessWidget {
  const TempoItemCard({
    super.key,
    required this.item,
    required this.isDone,
    required this.onToggleDone,
    required this.onSnooze,
    this.onTap,
    this.onTapWithContext,
    this.onLongPress,
    this.isSkipped = false,
    this.hasClash = false,
    this.streak,
    this.now,
    this.onSkipRoutine,
    this.onStartStepTimer,
    this.showTypeInSubtitle = true,
  });

  final TempoItemModel item;
  final bool isDone;
  final bool isSkipped;
  final bool hasClash;
  final StreakStats? streak;
  final DateTime? now;
  final VoidCallback onToggleDone;
  final VoidCallback onSnooze;
  final VoidCallback? onTap;
  final void Function(BuildContext cardContext)? onTapWithContext;
  final VoidCallback? onLongPress;
  final VoidCallback? onSkipRoutine;
  final VoidCallback? onStartStepTimer;
  final bool showTypeInSubtitle;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final clock = now ?? DateTime.now();
    final accent = p.colorForType(item.type.key);
    final settled = isDone || isSkipped;
    final cardFill = settled ? p.clayWell : p.claySurface;
    final textTheme = Theme.of(context).textTheme;

    final subtitle = _buildCalmSubtitle(clock);

    final card = Builder(
      builder: (cardCtx) => AnimatedContainer(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOutCubicEmphasized,
        child: ClayCard(
          surfaceColor: cardFill,
          accentColor: settled ? null : accent,
          borderRadius: settled ? 20 : 24,
          elevation: settled ? 0.35 : 0.9,
          onTap: () {
            if (onTapWithContext != null) {
              onTapWithContext!(cardCtx);
            } else {
              onTap?.call();
            }
          },
          onLongPress: onLongPress,
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: settled ? 10 : 14,
          ),
          semanticLabel: '${item.type.label}: ${item.title}',
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 260),
            opacity: settled ? 0.62 : 1.0,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ClayCheckbox(
                  checked: isDone,
                  skipped: isSkipped,
                  color: accent,
                  onTap: () {
                    if (!isDone) {
                      SoundHaptics.checkDone();
                    } else {
                      SoundHaptics.tap();
                    }
                    onToggleDone();
                  },
                  semanticLabel: isDone
                      ? 'Mark ${item.title} active'
                      : 'Mark ${item.title} done',
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium?.copyWith(
                          decoration:
                              isDone ? TextDecoration.lineThrough : null,
                          decorationThickness: 1.8,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: hasClash ? p.danger : accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: hasClash ? p.danger : p.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      // Smooth fold-away subtask progress bar for active deadlines
                      AnimatedSize(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeInOutCubicEmphasized,
                        child: (!settled &&
                                item.type == ItemType.deadline &&
                                item.subtasks.isNotEmpty)
                            ? Padding(
                                padding: const EdgeInsets.only(top: 9),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: ClayProgressBar(
                                        value: item.subtaskProgress,
                                        color: accent,
                                        height: 6,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${item.subtasks.where((s) => s.done).length}/${item.subtasks.length}',
                                      style: textTheme.labelSmall,
                                    ),
                                  ],
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                if (!settled &&
                    item.type == ItemType.routine &&
                    onStartStepTimer != null &&
                    item.routineSteps.isNotEmpty)
                  IconButton(
                    tooltip: 'Run step timer',
                    onPressed: () {
                      SoundHaptics.tap();
                      onStartStepTimer!();
                    },
                    icon: Icon(LucideIcons.play, size: 17, color: accent),
                  )
                else
                  Icon(
                    LucideIcons.chevronRight,
                    size: 16,
                    color: p.textMuted.withValues(alpha: 0.55),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    return Dismissible(
      key: ValueKey('swipe_${item.id}'),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          SoundHaptics.checkDone();
          onToggleDone();
        } else {
          SoundHaptics.snooze();
          onSnooze();
        }
        return false;
      },
      background: Container(
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: p.routine,
        ),
        alignment: Alignment.centerLeft,
        child: const Row(
          children: [
            Icon(LucideIcons.check, color: Colors.white, size: 20),
            SizedBox(width: 8),
            Text(
              'Done',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: p.sunshine,
        ),
        alignment: Alignment.centerRight,
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Snooze 30m',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(width: 8),
            Icon(LucideIcons.alarmClock, color: Colors.white, size: 20),
          ],
        ),
      ),
      child: card,
    );
  }

  String _buildCalmSubtitle(DateTime clock) {
    final tf = DateFormat('HH:mm');
    final parts = <String>[
      if (showTypeInSubtitle) item.type.label,
    ];

    if (item.isInbox) {
      parts.add('Inbox · Unscheduled');
      if (item.priority.value >= ItemPriority.high.value) {
        parts.add(item.priority.label);
      }
    } else if (item.type == ItemType.schedule) {
      if (item.startAt != null) {
        final range = item.endAt != null
            ? '${tf.format(item.startAt!)}–${tf.format(item.endAt!)}'
            : tf.format(item.startAt!);
        parts.add(range);
      }
      if (hasClash) parts.add('Overlap');
      if (item.repeatRule.isRepeating) {
        parts.add(
          item.repeatRule.frequency == RepeatFrequency.biweekly
              ? 'Biweekly'
              : item.repeatRule.summary,
        );
      }
    } else if (item.type == ItemType.deadline) {
      if (item.dueAt != null) {
        parts.add(WidgetSyncService.formatCountdown(item.dueAt!, clock));
      }
      if (item.priority.value >= ItemPriority.high.value) {
        parts.add(item.priority.label);
      }
    } else if (item.type == ItemType.routine) {
      final st = streak?.currentStreak ?? 0;
      parts.add(isSkipped ? 'Skipped today' : '$st-day streak');
      if (item.startAt != null) {
        parts.add(tf.format(item.startAt!));
      }
    }

    if (item.isSnoozedAt(clock)) {
      parts.add('Snoozed ${tf.format(item.snoozedUntil!)}');
    }

    return parts.join(' · ');
  }
}
