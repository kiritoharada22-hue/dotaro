import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../domain/models.dart';
import '../domain/streak_engine.dart';
import '../services/sound_haptics.dart';
import '../services/widget_sync_service.dart';
import '../theme/tempo_theme.dart';
import 'clay_glass.dart';

/// Editorial Satin-Porcelain Item Row:
/// - Designed to sit seamlessly inside `PorcelainGroupedList` (`grouped: true`)
///   killing the "12 separate cards" AI-template soup!
/// - Crisp full-width title, tabular time/countdown, subtle 3D ceramic bead dot,
///   lightweight inline `#Tag` tint (never squeezing the title!), and tactile
///   3D bead stepper for Quantity Routines.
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
    this.routineProgress = 0,
    this.onStepProgress,
    this.showTypeInSubtitle = true,
    this.grouped = false,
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
  final int routineProgress;
  final ValueChanged<int>? onStepProgress;
  final bool showTypeInSubtitle;
  final bool grouped;

  Color _tagColor(TempoPalette p, String tagKey) {
    switch (tagKey) {
      case 'work':
        return p.schedule;
      case 'study':
        return p.accent;
      case 'health':
        return p.routine;
      case 'personal':
        return p.sunshine;
      default:
        return p.textMuted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final clock = now ?? DateTime.now();
    final accent = p.colorForType(item.type.key);
    final settled = isDone || isSkipped;
    final textTheme = Theme.of(context).textTheme;
    final isQuantity = item.isQuantityRoutine && onStepProgress != null;
    final tagObj = ItemTag.fromKey(item.tag);

    final subtitle = _buildCalmSubtitle(clock);

    final rowBody = AnimatedOpacity(
      duration: const Duration(milliseconds: 240),
      opacity: settled ? 0.50 : 1.0,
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
          const SizedBox(width: 6),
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
                    decoration: isDone ? TextDecoration.lineThrough : null,
                    decorationThickness: 1.6,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    DotaroBead(
                      color: hasClash ? p.danger : accent,
                      size: 7.5,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: hasClash ? p.danger : p.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    if (tagObj != null ||
                        (item.tag != null && item.tag!.trim().isNotEmpty)) ...[
                      const SizedBox(width: 6),
                      Text(
                        '#${tagObj != null ? tagObj.label : item.tag!.trim()}',
                        style: textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          color: tagObj != null
                              ? _tagColor(p, tagObj.key)
                              : p.accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    if (item.isMuted)
                      Padding(
                        padding: const EdgeInsets.only(left: 5),
                        child: Icon(
                          LucideIcons.bellOff,
                          size: 12,
                          color: p.textMuted,
                        ),
                      ),
                  ],
                ),
                // Sculpted 3D ceramic bead strip for Quantity Routines
                if (isQuantity && !isSkipped) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Flexible(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: List.generate(
                            item.targetCount.clamp(2, 12),
                            (i) {
                              final filled = i < routineProgress || isDone;
                              return filled
                                  ? DotaroBead(color: accent, size: 11)
                                  : Container(
                                      width: 11,
                                      height: 11,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: p.clayWell,
                                      ),
                                    );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${isDone ? item.targetCount : routineProgress}/${item.targetCount}',
                        style: textTheme.labelSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
                // Quiet inline subtask progress bar
                AnimatedSize(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeInOutCubicEmphasized,
                  child: (!settled &&
                          item.type == ItemType.deadline &&
                          item.subtasks.isNotEmpty)
                      ? Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: ClayProgressBar(
                                  value: item.subtaskProgress,
                                  color: accent,
                                  height: 4.5,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${item.subtasks.where((s) => s.done).length}/${item.subtasks.length}',
                                style: textTheme.labelSmall?.copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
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
          if (isQuantity && !isSkipped)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                SoundHaptics.tap();
                onStepProgress!(1);
              },
              child: Container(
                constraints:
                    const BoxConstraints(minWidth: 42, minHeight: 34),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: p.isDark ? 0.24 : 0.13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Text(
                    '+1',
                    style: textTheme.labelLarge?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            )
          else if (!settled &&
              item.type == ItemType.routine &&
              onStartStepTimer != null &&
              item.routineSteps.isNotEmpty)
            IconButton(
              tooltip: 'Run step timer',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                SoundHaptics.tap();
                onStartStepTimer!();
              },
              icon: Icon(LucideIcons.play, size: 16, color: accent),
            ),
        ],
      ),
    );

    final interactiveRow = Builder(
      builder: (cardCtx) {
        if (grouped) {
          return Material(
            color: Colors.transparent,
            child: InkWell(
              splashColor: accent.withValues(alpha: 0.07),
              highlightColor: accent.withValues(alpha: 0.04),
              onTap: () {
                SoundHaptics.squish();
                if (onTapWithContext != null) {
                  onTapWithContext!(cardCtx);
                } else {
                  onTap?.call();
                }
              },
              onLongPress: onLongPress,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  8,
                  settled ? 10 : 13,
                  14,
                  settled ? 10 : 13,
                ),
                child: rowBody,
              ),
            ),
          );
        }

        final cardFill = settled ? p.clayWell : p.claySurface;
        return ClayCard(
          surfaceColor: cardFill,
          accentColor: settled ? null : accent,
          borderRadius: settled ? 20 : 24,
          elevation: settled ? 0.3 : 0.85,
          onTap: () {
            if (onTapWithContext != null) {
              onTapWithContext!(cardCtx);
            } else {
              onTap?.call();
            }
          },
          onLongPress: onLongPress,
          padding: EdgeInsets.symmetric(
            horizontal: 10,
            vertical: settled ? 10 : 13,
          ),
          semanticLabel: '${item.type.label}: ${item.title}',
          child: rowBody,
        );
      },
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
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(grouped ? 0 : 24),
          color: p.routine,
        ),
        alignment: Alignment.centerLeft,
        child: const Row(
          children: [
            Icon(LucideIcons.check, color: Colors.white, size: 19),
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
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(grouped ? 0 : 24),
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
            Icon(LucideIcons.alarmClock, color: Colors.white, size: 19),
          ],
        ),
      ),
      child: interactiveRow,
    );
  }

  String _buildCalmSubtitle(DateTime clock) {
    final tf = DateFormat('HH:mm');
    final parts = <String>[
      if (showTypeInSubtitle) item.type.label,
    ];

    if (item.isInbox) {
      parts.add('Inbox');
      if (item.priority.value >= ItemPriority.high.value) {
        parts.add(item.priority.label);
      }
    } else if (item.type == ItemType.schedule) {
      if (item.isAllDay) {
        parts.add('All day');
      } else if (item.startAt != null) {
        final range = item.endAt != null
            ? '${tf.format(item.startAt!)}–${tf.format(item.endAt!)}'
            : tf.format(item.startAt!);
        parts.add(range);
      }
      if (item.bufferMinutes > 0) parts.add('+${item.bufferMinutes}m prep');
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
      if (item.repeatRule.isRepeating) {
        parts.add(item.repeatRule.summary);
      }
      if (item.priority.value >= ItemPriority.high.value) {
        parts.add(item.priority.label);
      }
    } else if (item.type == ItemType.routine) {
      final st = streak?.currentStreak ?? 0;
      if (item.repeatRule.frequency == RepeatFrequency.timesPerWeek) {
        final quota = item.repeatRule.timesPerWeek ?? 3;
        final wkDone = streak?.weeklyDoneCount ?? 0;
        parts.add('$wkDone/$quota wk');
      } else {
        parts.add(isSkipped ? 'Skipped' : '${st}d streak');
      }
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
