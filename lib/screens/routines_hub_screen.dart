import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../domain/models.dart';
import '../services/live_activity_service.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import 'add_edit_sheet.dart';
import 'item_detail_screen.dart';
import 'weekly_rhythm_screen.dart';

/// Routines Consistency Heatmap, Streaks & Step Timers.
class RoutinesHubScreen extends StatelessWidget {
  const RoutinesHubScreen({
    super.key,
    required this.controller,
    this.embeddedInShell = false,
  });

  final TempoController controller;
  final bool embeddedInShell;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final now = DateTime.now();
        final routines = controller.items
            .where((i) => !i.isDeleted && i.type == ItemType.routine)
            .toList();
        final heatmap = controller.routineHeatmap(today: now);

        final listBody = ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            embeddedInShell ? 6 : 12,
            20,
            embeddedInShell ? 136 : 32,
          ),
          children: [
            if (!embeddedInShell) ...[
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
                      'Routines & Heatmap',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  const ClaySculpture(
                    assetName: 'clay_routine.png',
                    fallbackIcon: LucideIcons.flame,
                    fallbackColor: Color(0xFF47A67D),
                    size: 44,
                  ),
                ],
              ),
              const SizedBox(height: 18),
            ],

                  // 12-week Warm Ceramic Consistency Heatmap
                  GlassSurface(
                    strong: true,
                    tint: p.routineCard,
                    borderRadius: 28,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(LucideIcons.flame, color: p.routine, size: 19),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '12-Week Consistency',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: heatmap.length,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 12,
                            mainAxisSpacing: 5,
                            crossAxisSpacing: 5,
                          ),
                          itemBuilder: (context, idx) {
                            final cell = heatmap[idx];
                            final cellColor = _heatColor(p, cell.level);
                            return Tooltip(
                              message:
                                  '${DateFormat('d MMM').format(cell.date)}: ${cell.doneCount}/${cell.totalCount} done',
                              child: Container(
                                decoration: BoxDecoration(
                                  color: cellColor,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Text('Less',
                                style: Theme.of(context).textTheme.labelSmall),
                            const SizedBox(width: 6),
                            for (var lvl = 0; lvl <= 4; lvl++)
                              Container(
                                width: 13,
                                height: 13,
                                margin: const EdgeInsets.only(right: 4),
                                decoration: BoxDecoration(
                                  color: _heatColor(p, lvl),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            const SizedBox(width: 4),
                            Text('Full day',
                                style: Theme.of(context).textTheme.labelSmall),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Weekly Ceramic Rhythm Constellation ("Dotaro Wrapped") Card
                  Builder(
                    builder: (wrapCtx) => ClayCard(
                      borderRadius: 24,
                      elevation: 0.8,
                      surfaceColor: p.scheduleCard,
                      accentColor: p.schedule,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      onTap: () => WeeklyRhythmScreen.open(
                        wrapCtx,
                        controller: controller,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: p.schedule.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              LucideIcons.sparkles,
                              size: 20,
                              color: p.schedule,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Weekly Ceramic Rhythm Card',
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'View & share your 7-day dot constellation trail',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            LucideIcons.chevronRight,
                            size: 18,
                            color: p.schedule,
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Peak Rhythm Insight Card (data-driven from real completion times)
                  if (controller.peakRhythm != null) ...[
                    const SizedBox(height: 12),
                    ClayCard(
                      borderRadius: 24,
                      elevation: 0.65,
                      surfaceColor: p.sunshineCard,
                      accentColor: p.sunshine,
                      padding: const EdgeInsets.all(15),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: p.sunshine.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              LucideIcons.compass,
                              size: 18,
                              color: p.warning,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'PEAK RHYTHM INSIGHT',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(
                                        color: p.warning,
                                        letterSpacing: 0.9,
                                      ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  controller.peakRhythm!.summary,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(color: p.textPrimary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 16),

                  // Ceramic Studio Shelf — Zero-Guilt Cumulative Keepsakes
                  _CeramicStudioShelf(
                    routineCompletions: controller.lifetimeRoutineCompletions,
                    focusMinutes: controller.lifetimeFocusMinutes,
                    firedVessels: controller.firedVesselsCount,
                  ),
                  const SizedBox(height: 22),

                  Text(
                    'Active Routines (${routines.length})',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),

                  if (routines.isEmpty)
                    ClayCard(
                      padding: const EdgeInsets.all(24),
                      child: const Center(
                        child: Text('Add a routine to start building streaks.'),
                      ),
                    )
                  else
                    ...routines.map((r) {
                      final stats = controller.streakFor(r, today: now);
                      final todayState = controller.completionStateFor(r.id, now);
                      final qtyProgress = controller.routineProgressFor(r.id, now);
                      final masteryStage = stats.mastery60Reps >= 60
                          ? 'Automatic'
                          : (stats.mastery60Reps >= 35
                              ? 'Rooted'
                              : (stats.mastery60Reps >= 14
                                  ? 'Sprouting'
                                  : 'Seeding'));

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Builder(
                          builder: (cardCtx) => ClayCard(
                            accentColor: p.routine,
                            onTap: () => ClayMorphRoute.pushFromContext<void>(
                              originContext: cardCtx,
                              sourceColor: p.routineCard,
                              sourceRadius: 24,
                              builder: (_) => ItemDetailScreen(
                                controller: controller,
                                itemId: r.id,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        r.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: p.routineSoft,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(LucideIcons.flame,
                                              size: 14, color: p.routine),
                                          const SizedBox(width: 4),
                                          Text(
                                            r.repeatRule.frequency ==
                                                    RepeatFrequency.timesPerWeek
                                                ? '${stats.weeklyDoneCount}/${r.repeatRule.timesPerWeek ?? 3} wk'
                                                : '${stats.currentStreak}d',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              color: p.routine,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      tooltip: 'Edit routine',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => AddEditItemSheet.show(
                                        cardCtx,
                                        controller: controller,
                                        existing: r,
                                        sourceColor: p.routine,
                                      ),
                                      icon: Icon(
                                        LucideIcons.pencil,
                                        size: 15,
                                        color: p.textSecondary,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Delete routine',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () async {
                                        final messenger =
                                            ScaffoldMessenger.of(context);
                                        await controller.deleteItem(r.id);
                                        messenger.clearSnackBars();
                                        messenger.showSnackBar(
                                          SnackBar(
                                            content:
                                                Text('Deleted "${r.title}"'),
                                            action: SnackBarAction(
                                              label: 'Undo',
                                              onPressed: () => controller
                                                  .restoreSoftDeleted(r),
                                            ),
                                          ),
                                        );
                                      },
                                      icon: Icon(
                                        LucideIcons.trash2,
                                        size: 15,
                                        color: p.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  _StatBadge(
                                    label: 'Best',
                                    value: '${stats.longestStreak}d',
                                  ),
                                  _StatBadge(
                                    label: '30d rate',
                                    value:
                                        '${(stats.completionRate30d * 100).round()}%',
                                  ),
                                  _StatBadge(
                                    label: 'Mastery',
                                    value: '${stats.mastery60Reps}/60',
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              // 60-Repetition Habit Mastery Bar
                              Row(
                                children: [
                                  Expanded(
                                    child: ClayProgressBar(
                                      value: stats.mastery60Progress,
                                      color: p.routine,
                                      height: 6,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    masteryStage,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: p.routine,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                ],
                              ),
                              // Quantity Routine Ceramic Bead Stepper
                              if (r.isQuantityRoutine) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.clayWell,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Wrap(
                                          spacing: 5,
                                          runSpacing: 5,
                                          children: List.generate(
                                            r.targetCount.clamp(2, 12),
                                            (i) {
                                              final filled = i < qtyProgress ||
                                                  todayState ==
                                                      CompletionState.done;
                                              return Container(
                                                width: 11,
                                                height: 11,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: filled
                                                      ? p.routine
                                                      : p.claySurface,
                                                  border: Border.all(
                                                    color: filled
                                                        ? p.routine
                                                        : p.clayBorder,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ),
                                      ClayIconButton(
                                        icon: LucideIcons.minus,
                                        tooltip: 'Decrease count',
                                        size: 34,
                                        onPressed: qtyProgress > 0
                                            ? () => controller
                                                .stepRoutineProgress(r, -1,
                                                    day: now)
                                            : null,
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        child: Text(
                                          '$qtyProgress/${r.targetCount}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall,
                                        ),
                                      ),
                                      ClayIconButton(
                                        icon: LucideIcons.plus,
                                        tooltip: 'Add one',
                                        size: 34,
                                        filled: true,
                                        color: p.routine,
                                        onPressed: () => controller
                                            .stepRoutineProgress(r, 1,
                                                day: now),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  ClayButton(
                                    label: todayState == CompletionState.done
                                        ? 'Done Today'
                                        : 'Check Off',
                                    icon: LucideIcons.check,
                                    color: p.routine,
                                    compact: true,
                                    onPressed: () async {
                                      SoundHaptics.checkDone();
                                      final wasDone =
                                          todayState == CompletionState.done;
                                      final undo = await controller
                                          .toggleItemDoneWithUndo(r, day: now);
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .clearSnackBars();
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              wasDone
                                                  ? 'Unchecked "${r.title}"'
                                                  : 'Completed "${r.title}"',
                                            ),
                                            action: SnackBarAction(
                                              label: 'Undo',
                                              onPressed: undo,
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                  ClayChip(
                                    label: todayState == CompletionState.skipped
                                        ? 'Skipped'
                                        : 'Skip Day',
                                    icon: LucideIcons.fastForward,
                                    selected:
                                        todayState == CompletionState.skipped,
                                    color: p.warning,
                                    onTap: () => controller
                                        .markRoutineSkipped(r, day: now),
                                  ),
                                  if (r.routineSteps.isNotEmpty)
                                    Builder(
                                      builder: (btnCtx) => ClayChip(
                                        label:
                                            'Step Timer (${r.routineSteps.length})',
                                        icon: LucideIcons.timer,
                                        selected: false,
                                        color: p.accent,
                                        onTap: () {
                                          ClayMorphRoute.pushFromContext<void>(
                                            originContext: btnCtx,
                                            sourceColor: p.routineCard,
                                            sourceRadius: 18,
                                            builder: (_) =>
                                                RoutineStepTimerScreen(
                                              controller: controller,
                                              routine: r,
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        ),
                      );
                    }),
                ],
              );

        if (embeddedInShell) return listBody;
        return Scaffold(
          body: AmbientMeshBackground(
            child: SafeArea(child: listBody),
          ),
        );
      },
    );
  }

  Color _heatColor(TempoPalette p, int level) {
    switch (level) {
      case 1:
        return p.warning.withValues(alpha: 0.48);
      case 2:
        return p.routine.withValues(alpha: 0.34);
      case 3:
        return p.routine.withValues(alpha: 0.68);
      case 4:
        return p.routine;
      default:
        return p.clayWell;
    }
  }
}

class _CeramicStudioShelf extends StatelessWidget {
  const _CeramicStudioShelf({
    required this.routineCompletions,
    required this.focusMinutes,
    this.firedVessels = 0,
  });

  final int routineCompletions;
  final int focusMinutes;
  final int firedVessels;

  static String _formatProgress(int current, int target, String unit) {
    if (unit == 'm' && target >= 60) {
      final targetHours = target ~/ 60;
      final currentLabel = current >= 60
          ? '${(current / 60).toStringAsFixed(current % 60 == 0 ? 0 : 1)}h'
          : '${current}m';
      return '$currentLabel/${targetHours}h';
    }
    return '$current$unit/$target$unit';
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final keepsakes = [
      (
        title: 'First Kiln',
        detail: '5 routines',
        current: routineCompletions,
        target: 5,
        unit: '',
        icon: LucideIcons.flame,
        color: p.routine,
      ),
      (
        title: 'Steady Hands',
        detail: '25 routines',
        current: routineCompletions,
        target: 25,
        unit: '',
        icon: LucideIcons.award,
        color: p.schedule,
      ),
      (
        title: 'Master Potter',
        detail: '100 routines',
        current: routineCompletions,
        target: 100,
        unit: '',
        icon: LucideIcons.crown,
        color: p.warning,
      ),
      (
        title: 'Deep Spark',
        detail: '30m focus',
        current: focusMinutes,
        target: 30,
        unit: 'm',
        icon: LucideIcons.sparkles,
        color: p.deadline,
      ),
      (
        title: 'Flow State',
        detail: '5h focus',
        current: focusMinutes,
        target: 300,
        unit: 'm',
        icon: LucideIcons.compass,
        color: p.accent,
      ),
      (
        title: 'Studio Sage',
        detail: '25h focus',
        current: focusMinutes,
        target: 1500,
        unit: 'm',
        icon: LucideIcons.sun,
        color: p.sunshine,
      ),
    ];

    final unlockedCount =
        keepsakes.where((k) => k.current >= k.target).length;

    return ClayCard(
      borderRadius: 28,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const ClaySculpture(
                assetName: 'keepsake_vessel.png',
                fallbackIcon: LucideIcons.award,
                fallbackColor: Color(0xFFEC6454),
                size: 46,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ceramic Studio Shelf',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$routineCompletions routines · ${focusMinutes}m focus · $firedVessels ${firedVessels == 1 ? 'vessel' : 'vessels'} fired',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: p.sunshineCard,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$unlockedCount/${keepsakes.length}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: p.warning,
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: keepsakes.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.60,
            ),
            itemBuilder: (context, idx) {
              final k = keepsakes[idx];
              final unlocked = k.current >= k.target;
              final progress = (k.current / k.target).clamp(0.0, 1.0);
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                decoration: BoxDecoration(
                  color: unlocked
                      ? k.color.withValues(alpha: p.isDark ? 0.24 : 0.14)
                      : p.clayWell,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(
                    color: unlocked
                        ? k.color.withValues(alpha: 0.45)
                        : p.clayBorder,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: unlocked
                            ? k.color
                            : p.claySurface.withValues(alpha: 0.85),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        k.icon,
                        size: 14,
                        color: unlocked ? Colors.white : p.textMuted,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            k.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                  fontSize: 11.5,
                                  height: 1.15,
                                  color: unlocked ? p.textPrimary : p.textMuted,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            unlocked
                                ? k.detail
                                : _formatProgress(k.current, k.target, k.unit),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  fontSize: 10.0,
                                  color: unlocked ? k.color : p.textMuted,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          if (!unlocked) ...[
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 3,
                                backgroundColor: p.claySurface,
                                valueColor: AlwaysStoppedAnimation(
                                  k.color.withValues(alpha: 0.7),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  const _StatBadge({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: p.clayWell,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(value, style: Theme.of(context).textTheme.titleSmall),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

/// Calm guided step-by-step countdown player for Routines.
class RoutineStepTimerScreen extends StatefulWidget {
  const RoutineStepTimerScreen({
    super.key,
    required this.controller,
    required this.routine,
  });

  final TempoController controller;
  final TempoItemModel routine;

  @override
  State<RoutineStepTimerScreen> createState() => _RoutineStepTimerScreenState();
}

class _RoutineStepTimerScreenState extends State<RoutineStepTimerScreen>
    with WidgetsBindingObserver {
  Timer? _timer;
  int _stepIndex = 0;
  late int _pausedRemaining;
  DateTime? _stepEndsAt;
  bool _islandStarted = false;

  bool get _running => _stepEndsAt != null;

  int get _remaining {
    if (_stepEndsAt == null) return _pausedRemaining;
    return _stepEndsAt!
        .difference(DateTime.now())
        .inSeconds
        .clamp(0, _steps[_stepIndex].durationSeconds);
  }

  List<RoutineStep> get _steps => widget.routine.routineSteps.isNotEmpty
      ? widget.routine.routineSteps
      : [
          RoutineStep(
            id: 'default',
            title: widget.routine.title,
            durationSeconds: 300,
          ),
        ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pausedRemaining = _steps.first.durationSeconds;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    if (_islandStarted) {
      LiveActivityService.endKinds(const ['routine']);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _stepEndsAt != null) {
      if (!DateTime.now().isBefore(_stepEndsAt!)) {
        _nextStep();
      } else if (mounted) {
        setState(() {});
      }
    }
  }

  void _syncStepIsland() {
    _islandStarted = true;
    final step = _steps[_stepIndex];
    final now = DateTime.now();
    final rem = _remaining;
    LiveActivityService.startOrUpdateRoutineStep(
      routineTitle: widget.routine.title,
      stepTitle: step.title,
      stepIndex: _stepIndex,
      totalSteps: _steps.length,
      startedAt: now.subtract(
        Duration(seconds: (step.durationSeconds - rem).clamp(0, 86400)),
      ),
      endsAt: _stepEndsAt ?? now.add(Duration(seconds: rem)),
      isPaused: !_running,
      pausedRemainingSeconds: rem,
    );
  }

  void _toggle() {
    if (_running) {
      _pausedRemaining = _remaining;
      _stepEndsAt = null;
      _timer?.cancel();
      _syncStepIsland();
      setState(() {});
      return;
    }
    if (_pausedRemaining <= 0) {
      _pausedRemaining = _steps[_stepIndex].durationSeconds;
    }
    _stepEndsAt = DateTime.now().add(Duration(seconds: _pausedRemaining));
    _syncStepIsland();
    setState(() {});
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_stepEndsAt == null) return;
      if (!DateTime.now().isBefore(_stepEndsAt!)) {
        _nextStep();
      } else if (mounted) {
        setState(() {});
      }
    });
  }

  Future<void> _nextStep() async {
    final wasRunning = _running;
    if (_stepIndex < _steps.length - 1) {
      SoundHaptics.tap();
      setState(() {
        _stepIndex++;
        _pausedRemaining = _steps[_stepIndex].durationSeconds;
        _stepEndsAt = wasRunning
            ? DateTime.now().add(Duration(seconds: _pausedRemaining))
            : null;
      });
      _syncStepIsland();
    } else {
      _timer?.cancel();
      setState(() {
        _stepEndsAt = null;
        _pausedRemaining = 0;
      });
      await LiveActivityService.endKinds(const ['routine']);
      _islandStarted = false;
      await widget.controller.setItemDoneExplicit(widget.routine, done: true);
      if (mounted) {
        SoundHaptics.celebrate();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Routine "${widget.routine.title}" completed — streak updated.',
            ),
          ),
        );
        Navigator.pop(context);
      }
    }
  }

  String _fmt(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final r = (s % 60).toString().padLeft(2, '0');
    return '$m:$r';
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final step = _steps[_stepIndex];
    final remainingRatio = step.durationSeconds == 0
        ? 0.0
        : (_remaining / step.durationSeconds);

    return Scaffold(
      body: AmbientMeshBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                        widget.routine.title,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                GlassSurface(
                  strong: true,
                  tint: p.routineCard,
                  borderRadius: 32,
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
                  child: Column(
                    children: [
                      Text(
                        'STEP ${_stepIndex + 1} OF ${_steps.length}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: p.routine,
                              letterSpacing: 1.2,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        step.title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 12),
                      OrganicClayContour(
                        color: p.routine,
                        size: 204,
                        progress: remainingRatio,
                        active: _running,
                        child: Text(
                          _fmt(_remaining),
                          style: Theme.of(context)
                              .textTheme
                              .displayLarge
                              ?.copyWith(
                            fontSize: 44,
                            color: Colors.white,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ClayButton(
                            label: _running ? 'Pause' : 'Start Step',
                            icon: _running
                                ? LucideIcons.pause
                                : LucideIcons.play,
                            color: p.routine,
                            onPressed: _toggle,
                          ),
                          const SizedBox(width: 10),
                          ClayButton(
                            label: _stepIndex == _steps.length - 1
                                ? 'Finish'
                                : 'Next',
                            icon: LucideIcons.skipForward,
                            color: p.claySurfaceElevated,
                            textColor: p.textPrimary,
                            onPressed: _nextStep,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text('Up Next', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.separated(
                    itemCount: _steps.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final st = _steps[idx];
                      final active = idx == _stepIndex;
                      final done = idx < _stepIndex;
                      return ClayCard(
                        surfaceColor: active ? p.routineCard : p.claySurface,
                        accentColor: active ? p.routine : null,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              done
                                  ? LucideIcons.checkCircle2
                                  : active
                                      ? LucideIcons.playCircle
                                      : LucideIcons.circle,
                              color: done || active ? p.routine : p.textMuted,
                              size: 19,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                st.title,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            Text(
                              st.formattedDuration,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
