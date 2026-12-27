import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/life_os_models.dart';
import '../services/run_route_service.dart';
import '../services/sound_haptics.dart';
import '../state/life_os_controller.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import '../widgets/life_os_shared.dart';
import 'routines_hub_screen.dart';

/// World 4 — LIFE (`Fitness` · `Fuel` · `Rhythm` · `Rest`)
/// Houses the Boutique Gym Studio, Strava-style GPS Morning Run Map + Smart
/// Route Recommendations, HIIT Timer, Hydration Carafe + Caffeine Half-Life +
/// Protein Ring, Routines + Clean Streak Breaker, and Sleep + AM/PM Care Tray.
class LifeWorldScreen extends StatelessWidget {
  const LifeWorldScreen({super.key, required this.controller});

  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final los = controller.lifeOs;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, los]),
      builder: (context, _) {
        const tabs = ['Fitness', 'Fuel', 'Rhythm', 'Rest'];
        final rawSub = los.activeSubtabFor(DotaroWorld.life);
        final active = tabs.contains(rawSub) ? rawSub : 'Fitness';

        return Column(
          children: [
            WorldStudioHeader(
              controller: controller,
              world: DotaroWorld.life,
              headline: 'Life & Fitness',
              subtabs: tabs,
              activeSubtab: active,
              onSelectSubtab: (s) => los.setSubtab(DotaroWorld.life, s),
            ),
            Expanded(
              child: switch (active) {
                'Fuel' => _FuelTab(controller: controller),
                'Rhythm' => _RhythmAndCleanStreaksTab(controller: controller),
                'Rest' => _SleepAndCareTab(controller: controller),
                _ => _FitnessStudioTab(controller: controller),
              },
            ),
          ],
        );
      },
    );
  }
}

// =============================================================================
// 1. FITNESS STUDIO (`Gym` · `Run GPS` · `HIIT`)
// =============================================================================
class _FitnessStudioTab extends StatefulWidget {
  const _FitnessStudioTab({required this.controller});
  final TempoController controller;

  @override
  State<_FitnessStudioTab> createState() => _FitnessStudioTabState();
}

class _FitnessStudioTabState extends State<_FitnessStudioTab> {
  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = widget.controller.lifeOs;
    final mode = los.fitnessSegment;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: p.clayWell,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.clayBorder),
            ),
            child: Row(
              children: [
                for (final item in [
                  (0, 'Gym', LucideIcons.dumbbell),
                  (1, 'Run GPS', LucideIcons.mapPin),
                  (2, 'HIIT', LucideIcons.timer),
                ])
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        SoundHaptics.tap();
                        los.setFitnessSegment(item.$1);
                        if (item.$1 == 1 && los.recommendedRoutes.isEmpty) {
                          los.locateAndRecommendRoutes();
                        }
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 4,
                        ),
                        decoration: BoxDecoration(
                          color: mode == item.$1
                              ? p.claySurface
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                item.$3,
                                size: 13,
                                color: mode == item.$1
                                    ? p.deadline
                                    : p.textMuted,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                item.$2,
                                maxLines: 1,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium
                                    ?.copyWith(
                                      color: mode == item.$1
                                          ? p.textPrimary
                                          : p.textMuted,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: switch (mode) {
            1 => _StravaGpsRunView(controller: widget.controller),
            2 => _HiitTimerView(controller: widget.controller),
            _ => _GymStudioView(controller: widget.controller),
          },
        ),
      ],
    );
  }
}

class _GymStudioView extends StatelessWidget {
  const _GymStudioView({required this.controller});
  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = controller.lifeOs;
    final useLbs = los.prefs.useLbs;
    final unit = useLbs ? 'lb' : 'kg';

    double displayW(double kg) =>
        useLbs ? double.parse((kg * 2.20462).toStringAsFixed(1)) : kg;

    if (los.hasActiveGymWorkout) {
      return ValueListenableBuilder<int>(
        valueListenable: los.liveTickNotifier,
        builder: (context, _, _) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 128),
        children: [
          ClayCard(
            borderRadius: 26,
            surfaceColor: p.deadlineCard,
            accentColor: p.deadline,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ACTIVE SESSION',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: p.deadline,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          Text(
                            los.activeGymSplitName!,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      RunRouteService.formatDuration(los.gymElapsedSec),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: p.deadline,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                ),
                if (los.hasActiveGymRest) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: p.routine.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(LucideIcons.timer, size: 15, color: p.routine),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Rest · ${los.gymRestExerciseName ?? ''} · ${RunRouteService.formatDuration(los.gymRestRemainingSec)}',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                  color: p.routine,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                        GestureDetector(
                          onTap: los.stopGymRestTimer,
                          child: Text(
                            'Skip',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(color: p.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: los.cancelGymWorkout,
                        child: const Text('Discard'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          final session = await los.finishGymWorkout();
                          if (session != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Saved ${session.splitName}! ${session.completedSets} sets · ${session.prCount} PR(s) · +${25 + session.prCount * 10} Clay',
                                ),
                              ),
                            );
                          }
                        },
                        child: const Text('Finish Workout'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          for (var exIdx = 0; exIdx < los.activeGymExercises.length; exIdx++)
            _ActiveGymExerciseCard(
              exIdx: exIdx,
              exercise: los.activeGymExercises[exIdx],
              previousBest: los.previousBestSetFor(
                los.activeGymExercises[exIdx].name,
              ),
              unit: unit,
              displayW: displayW,
              useLbs: useLbs,
              onUpdateSet: (setIdx, {double? wKg, int? reps, bool? done}) =>
                  los.updateActiveGymSet(
                exIdx,
                setIdx,
                weightKg: wKg,
                reps: reps,
                done: done,
              ),
              onAddSet: () => los.addSetToActiveExercise(exIdx),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _showAddExerciseDialog(context),
            icon: const Icon(LucideIcons.plus, size: 15),
            label: const Text('Add Exercise'),
          ),
        ],
      ),
      );
    }

    final recovery = los.muscleRecoveryStatus;
    final latestBw = los.bodyWeights.isNotEmpty ? los.bodyWeights.last : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 128),
      children: [
        // Hero Ceramic Kettlebell Card
        ClayCard(
          borderRadius: 28,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const ClaySculpture(
                assetName: 'life_gym.png',
                fallbackIcon: LucideIcons.dumbbell,
                fallbackColor: Color(0xFF2DA87F),
                size: 56,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Strength & Progressive Overload',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${los.gymHistory.length} sessions logged · auto rest timer & PR tracker',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => los.updatePrefs(
                  los.prefs.copyWith(useLbs: !useLbs),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: p.clayWell,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    unit.toUpperCase(),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Splits
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Workout Splits',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            TextButton.icon(
              onPressed: () => _showCreateSplitDialog(context),
              icon: const Icon(LucideIcons.plus, size: 15),
              label: const Text('New Split'),
            ),
          ],
        ),
        for (final split in los.gymSplits)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ClayCard(
              borderRadius: 22,
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          split.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          '${split.focusArea} · ${split.exercises.length} exercises',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () {
                      SoundHaptics.tap();
                      los.startGymWorkout(split);
                    },
                    icon: const Icon(LucideIcons.play, size: 14),
                    label: const Text('Start'),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),

        // Muscle Recovery Pulse
        ClayCard(
          borderRadius: 24,
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Muscle Recovery Pulse',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: recovery.entries.map((e) {
                  final fresh = e.value.fresh;
                  final col = fresh ? p.routine : p.warning;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: col.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '${e.key} · ${fresh ? 'Fresh' : '${e.value.hoursAgo}h ago'}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: col,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Body Weight mini tracker
        ClayCard(
          borderRadius: 22,
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(LucideIcons.scale, size: 18, color: p.schedule),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Body Weight',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      latestBw == null
                          ? 'No check-in logged yet'
                          : 'Latest: ${displayW(latestBw.weightKg)} $unit (${latestBw.dateKey})',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: () => _showWeightDialog(context, useLbs),
                child: const Text('Log'),
              ),
            ],
          ),
        ),

        if (los.gymHistory.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'Recent Sessions',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final h in los.gymHistory.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ClayCard(
                borderRadius: 20,
                padding: const EdgeInsets.all(13),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            h.splitName,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            '${DateFormat('d MMM').format(h.startedAt)} · ${h.completedSets} sets · ${h.totalVolume.round()} $unit vol',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (h.prCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: p.warning.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${h.prCount} PR',
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: p.warning,
                                    fontWeight: FontWeight.w800,
                                  ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  void _showAddExerciseDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    var muscle = 'Chest';
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Exercise'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(hintText: 'Exercise name'),
              ),
              const SizedBox(height: 10),
              DropdownButton<String>(
                value: muscle,
                isExpanded: true,
                items: const ['Chest', 'Back', 'Shoulders', 'Legs', 'Arms', 'Core']
                    .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setS(() => muscle = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                controller.lifeOs
                    .addExerciseToActiveWorkout(nameCtrl.text, muscle);
                Navigator.of(ctx).pop();
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateSplitDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final focusCtrl = TextEditingController(text: 'Full Body');
    final exCtrl = TextEditingController(text: 'Bench Press, Rows, Squats');
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('New Workout Split'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(hintText: 'Split name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: focusCtrl,
              decoration: const InputDecoration(hintText: 'Target area'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: exCtrl,
              decoration: const InputDecoration(
                hintText: 'Exercises (comma-separated)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final names = exCtrl.text
                  .split(',')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .toList();
              if (nameCtrl.text.trim().isNotEmpty && names.isNotEmpty) {
                controller.lifeOs.addCustomGymSplit(
                  GymSplitTemplate(
                    id: 'sp_${DateTime.now().millisecondsSinceEpoch}',
                    name: nameCtrl.text.trim(),
                    focusArea: focusCtrl.text.trim(),
                    exercises: names
                        .map(
                          (n) => GymExerciseLog(
                            name: n,
                            muscleGroup: focusCtrl.text.trim(),
                            sets: const [
                              GymSetLog(weightKg: 20, reps: 10),
                              GymSetLog(weightKg: 20, reps: 10),
                              GymSetLog(weightKg: 20, reps: 10),
                            ],
                          ),
                        )
                        .toList(),
                  ),
                );
              }
              Navigator.of(ctx).pop();
            },
            child: const Text('Save Split'),
          ),
        ],
      ),
    );
  }

  void _showWeightDialog(BuildContext context, bool useLbs) {
    final ctrl = TextEditingController();
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: Text('Log Weight (${useLbs ? 'lb' : 'kg'})'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            hintText: useLbs ? 'e.g. 150.5' : 'e.g. 68.2',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final v = double.tryParse(ctrl.text.trim());
              if (v != null && v > 20) {
                final kg = useLbs ? v / 2.20462 : v;
                controller.lifeOs.logBodyWeight(
                  double.parse(kg.toStringAsFixed(1)),
                );
              }
              Navigator.of(ctx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _ActiveGymExerciseCard extends StatelessWidget {
  const _ActiveGymExerciseCard({
    required this.exIdx,
    required this.exercise,
    required this.previousBest,
    required this.unit,
    required this.displayW,
    required this.useLbs,
    required this.onUpdateSet,
    required this.onAddSet,
  });

  final int exIdx;
  final GymExerciseLog exercise;
  final GymSetLog? previousBest;
  final String unit;
  final double Function(double kg) displayW;
  final bool useLbs;
  final void Function(int setIdx, {double? wKg, int? reps, bool? done})
      onUpdateSet;
  final VoidCallback onAddSet;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ClayCard(
        borderRadius: 24,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        exercise.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        previousBest != null
                            ? '${exercise.muscleGroup} · Last best: ${displayW(previousBest!.weightKg)}$unit × ${previousBest!.reps}'
                            : '${exercise.muscleGroup} · Rest ${exercise.restSeconds}s',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: onAddSet,
                  child: const Text('+ Set'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < exercise.sets.length; i++) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text(
                        '${i + 1}',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                    Expanded(
                      child: Row(
                        children: [
                          _StepPill(
                            label:
                                '${displayW(exercise.sets[i].weightKg)} $unit',
                            onMinus: () => onUpdateSet(
                              i,
                              wKg: math.max(0, exercise.sets[i].weightKg - 2.5),
                            ),
                            onPlus: () => onUpdateSet(
                              i,
                              wKg: exercise.sets[i].weightKg + 2.5,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _StepPill(
                            label: '${exercise.sets[i].reps} reps',
                            onMinus: () => onUpdateSet(
                              i,
                              reps: math.max(1, exercise.sets[i].reps - 1),
                            ),
                            onPlus: () => onUpdateSet(
                              i,
                              reps: exercise.sets[i].reps + 1,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () =>
                          onUpdateSet(i, done: !exercise.sets[i].done),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: exercise.sets[i].done
                              ? p.routine
                              : p.clayWell,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          LucideIcons.check,
                          size: 16,
                          color: exercise.sets[i].done
                              ? Colors.white
                              : p.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StepPill extends StatelessWidget {
  const _StepPill({
    required this.label,
    required this.onMinus,
    required this.onPlus,
  });

  final String label;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: p.clayWell,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: onMinus,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(LucideIcons.minus, size: 12, color: p.textSecondary),
            ),
          ),
          Text(
            label,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          GestureDetector(
            onTap: onPlus,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(LucideIcons.plus, size: 12, color: p.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// STRAVA-STYLE GPS MORNING RUN + SMART ROUTE RECOMMENDER (LIVE MAP + CAMERA!)
// =============================================================================
class _StravaGpsRunView extends StatefulWidget {
  const _StravaGpsRunView({required this.controller});
  final TempoController controller;

  @override
  State<_StravaGpsRunView> createState() => _StravaGpsRunViewState();
}

class _StravaGpsRunViewState extends State<_StravaGpsRunView> {
  final MapController _mapController = MapController();
  double? _lastLat;
  double? _lastLng;
  String? _lastRouteId;

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _syncMapCamera(LifeOsController los) {
    final route = los.selectedGuideRoute;
    final routeChanged = route?.id != _lastRouteId && route != null && route.points.length >= 2;
    final posChanged = _lastLat != los.mapLat || _lastLng != los.mapLng;

    if (routeChanged) {
      _lastRouteId = route.id;
      _lastLat = los.mapLat;
      _lastLng = los.mapLng;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          final pts = route.points.map((pt) => LatLng(pt.lat, pt.lng)).toList();
          _mapController.fitCamera(
            CameraFit.bounds(
              bounds: LatLngBounds.fromPoints(pts),
              padding: const EdgeInsets.all(28),
            ),
          );
        } catch (_) {}
      });
    } else if (posChanged) {
      _lastLat = los.mapLat;
      _lastLng = los.mapLng;
      final keepUserZoom = los.runActive;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          final targetZoom = keepUserZoom ? _mapController.camera.zoom : 14.3;
          _mapController.move(LatLng(los.mapLat, los.mapLng), targetZoom);
        } catch (_) {}
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = widget.controller.lifeOs;
    const tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

    return ValueListenableBuilder<int>(
      valueListenable: los.liveTickNotifier,
      builder: (context, _, _) {
        _syncMapCamera(los);
        final guidePoints = (los.selectedGuideRoute?.points ?? const [])
            .map((pt) => LatLng(pt.lat, pt.lng))
            .toList();
        final livePoints =
            los.runPoints.map((pt) => LatLng(pt.lat, pt.lng)).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 128),
          children: [
            // Live Interactive Porcelain/Obsidian GPS Map
            ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Container(
                height: 248,
                decoration: BoxDecoration(
                  border: Border.all(color: p.clayBorder),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Stack(
                  children: [
                    FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: LatLng(los.mapLat, los.mapLng),
                        initialZoom: 13.8,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.pinchZoom |
                              InteractiveFlag.doubleTapZoom,
                        ),
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: tileUrl,
                          userAgentPackageName: 'app.dotaro.dotaro',
                          tileBuilder: (context, tileWidget, tile) {
                            if (!p.isDark) return tileWidget;
                            return ColorFiltered(
                              colorFilter: const ColorFilter.matrix([
                                -0.82, 0, 0, 0, 232,
                                0, -0.82, 0, 0, 230,
                                0, 0, -0.76, 0, 240,
                                0, 0, 0, 1, 0,
                              ]),
                              child: tileWidget,
                            );
                          },
                        ),
                        if (guidePoints.length >= 2)
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: guidePoints,
                                strokeWidth: 4.5,
                                color: p.schedule.withValues(alpha: 0.55),
                              ),
                            ],
                          ),
                        if (livePoints.length >= 2)
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: livePoints,
                                strokeWidth: 5.5,
                                color: p.deadline,
                              ),
                            ],
                          ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: LatLng(los.mapLat, los.mapLng),
                              width: 22,
                              height: 22,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: p.deadline,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 3,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: p.deadline.withValues(alpha: 0.45),
                                      blurRadius: 10,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Positioned(
                      top: 12,
                      right: 12,
                      child: ClayIconButton(
                        icon: LucideIcons.locateFixed,
                        tooltip: 'Re-center GPS',
                        size: 36,
                        onPressed: () {
                          SoundHaptics.tap();
                          los.locateAndRecommendRoutes();
                          try {
                            _mapController.move(
                              LatLng(los.mapLat, los.mapLng),
                              14.4,
                            );
                          } catch (_) {}
                        },
                      ),
                    ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.claySurface.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.clayBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: los.runActive
                                ? p.deadline
                                : (los.hasRealGpsFix ? p.routine : p.warning),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          los.runActive
                              ? (los.runIsDemo
                                  ? 'Simulated Run Active'
                                  : 'Live GPS Tracking')
                              : (los.hasRealGpsFix
                                  ? 'GPS Ready'
                                  : 'Tap Locate for Real GPS'),
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Live Telemetry & Controls
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _RunMetric(
                    label: 'DISTANCE',
                    value: '${los.runDistanceKm.toStringAsFixed(2)} km',
                    color: p.deadline,
                  ),
                  _RunMetric(
                    label: 'PACE',
                    value:
                        '${RunRouteService.formatPace(los.runCurrentPaceMinPerKm)} /km',
                    color: p.schedule,
                  ),
                  _RunMetric(
                    label: 'TIME',
                    value: RunRouteService.formatDuration(los.runElapsedSec),
                    color: p.routine,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (!los.runActive)
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                        ),
                        onPressed: () {
                          SoundHaptics.tap();
                          los.startMorningRun(demoMode: false);
                        },
                        icon: const Icon(LucideIcons.play, size: 15),
                        label: const Text(
                          'Start Run',
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                      ),
                      onPressed: () {
                        SoundHaptics.tap();
                        los.startMorningRun(demoMode: true);
                      },
                      child: const Text(
                        'Demo Loop',
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                        ),
                        onPressed: los.toggleRunPause,
                        icon: Icon(
                          los.runPaused ? LucideIcons.play : LucideIcons.pause,
                          size: 15,
                        ),
                        label: Text(
                          los.runPaused ? 'Resume' : 'Pause',
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                        ),
                        onPressed: () async {
                          final saved = await los.finishMorningRun();
                          if (saved != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  saved.distanceMeters >= 50
                                      ? 'Run saved! ${saved.distanceKm.toStringAsFixed(2)} km · ${RunRouteService.formatPace(saved.paceMinPerKm)}/km'
                                      : 'Run ended (under 50m not saved).',
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(LucideIcons.flag, size: 15),
                        label: const Text(
                          'Finish Run',
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // SMART ROUTE RECOMMENDER (2km · 3km · 5km · 8km · 10km!)
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const ClaySculpture(
                    assetName: 'life_run.png',
                    fallbackIcon: LucideIcons.navigation,
                    fallbackColor: Color(0xFFEC6454),
                    size: 46,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Smart Route Planner',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          'Pick your target distance for 3 recommended loops near you',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final km in [2.0, 3.0, 5.0, 8.0, 10.0])
                    ChoiceChip(
                      label: Text('${km.toInt()} km'),
                      selected: (los.selectedTargetKm - km).abs() < 0.1,
                      onSelected: (_) {
                        SoundHaptics.tap();
                        los.locateAndRecommendRoutes(targetKm: km);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (los.loadingRoutes)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else if (los.recommendedRoutes.isEmpty)
                OutlinedButton.icon(
                  onPressed: () => los.locateAndRecommendRoutes(),
                  icon: const Icon(LucideIcons.compass, size: 15),
                  label: Text(
                    'Find Best ${los.selectedTargetKm.toInt()} km Routes Near Me',
                  ),
                )
              else
                Column(
                  children: [
                    for (final route in los.recommendedRoutes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GestureDetector(
                          onTap: () {
                            SoundHaptics.tap();
                            los.selectGuideRoute(route);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: los.selectedGuideRoute?.id == route.id
                                  ? p.schedule.withValues(alpha: 0.14)
                                  : p.clayWell,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: los.selectedGuideRoute?.id == route.id
                                    ? p.schedule
                                    : p.clayBorder,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${route.title} · ${route.distanceKm.toStringAsFixed(2)} km',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall,
                                      ),
                                      Text(
                                        '${route.vibe} · ~${route.estimatedMinutes} min',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  los.selectedGuideRoute?.id == route.id
                                      ? LucideIcons.circleCheck
                                      : LucideIcons.compass,
                                  size: 18,
                                  color: los.selectedGuideRoute?.id == route.id
                                      ? p.schedule
                                      : p.textMuted,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),

        if (los.runHistory.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Past Runs', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final r in los.runHistory.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ClayCard(
                borderRadius: 20,
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: CustomPaint(
                        painter: _MiniRoutePainter(
                          points: r.points,
                          color: p.deadline,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.title,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            '${DateFormat('d MMM').format(r.startedAt)} · ${r.distanceKm.toStringAsFixed(2)} km · ${RunRouteService.formatPace(r.paceMinPerKm)}/km · ${r.calories} kcal',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
      },
    );
  }
}

class _RunMetric extends StatelessWidget {
  const _RunMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontSize: 9.5,
                color: color,
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
        ),
      ],
    );
  }
}

class _MiniRoutePainter extends CustomPainter {
  const _MiniRoutePainter({required this.points, required this.color});
  final List<GpsTrackPoint> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    var minLat = points.first.lat;
    var maxLat = points.first.lat;
    var minLng = points.first.lng;
    var maxLng = points.first.lng;
    for (final p in points) {
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lng < minLng) minLng = p.lng;
      if (p.lng > maxLng) maxLng = p.lng;
    }
    final dLat = math.max(0.0001, maxLat - minLat);
    final dLng = math.max(0.0001, maxLng - minLng);
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = 4 + ((points[i].lng - minLng) / dLng) * (size.width - 8);
      final y =
          size.height - 4 - ((points[i].lat - minLat) / dLat) * (size.height - 8);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniRoutePainter old) => false;
}

class _HiitTimerView extends StatefulWidget {
  const _HiitTimerView({required this.controller});
  final TempoController controller;

  @override
  State<_HiitTimerView> createState() => _HiitTimerViewState();
}

class _HiitTimerViewState extends State<_HiitTimerView> {
  int _workSec = 30;
  int _restSec = 15;
  int _rounds = 8;
  int _curRound = 1;
  bool _inWork = true;
  int _rem = 30;
  bool _running = false;
  Timer? _timer;

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_rem > 1) {
        setState(() => _rem--);
      } else if (_inWork) {
        SoundHaptics.tap();
        setState(() {
          _inWork = false;
          _rem = _restSec;
        });
      } else if (_curRound < _rounds) {
        SoundHaptics.checkDone();
        setState(() {
          _curRound++;
          _inWork = true;
          _rem = _workSec;
        });
      } else {
        _timer?.cancel();
        SoundHaptics.celebrate();
        widget.controller.lifeOs.awardClayAndPersist(15);
        setState(() {
          _running = false;
          _curRound = 1;
          _inWork = true;
          _rem = _workSec;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('HIIT complete! +15 Clay Drops')),
        );
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final accent = _inWork ? p.deadline : p.routine;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 128),
      children: [
        ClayCard(
          borderRadius: 28,
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Text(
                '${_inWork ? 'WORK' : 'REST'} · ROUND $_curRound / $_rounds',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
              ),
              const SizedBox(height: 10),
              Text(
                RunRouteService.formatDuration(_rem),
                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                      color: accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Tabata 20/10'),
                    selected: _workSec == 20 && _restSec == 10,
                    onSelected: _running
                        ? null
                        : (_) => setState(() {
                              _workSec = 20;
                              _restSec = 10;
                              _rounds = 8;
                              _rem = 20;
                            }),
                  ),
                  ChoiceChip(
                    label: const Text('30/15'),
                    selected: _workSec == 30 && _restSec == 15,
                    onSelected: _running
                        ? null
                        : (_) => setState(() {
                              _workSec = 30;
                              _restSec = 15;
                              _rounds = 8;
                              _rem = 30;
                            }),
                  ),
                  ChoiceChip(
                    label: const Text('45/15'),
                    selected: _workSec == 45 && _restSec == 15,
                    onSelected: _running
                        ? null
                        : (_) => setState(() {
                              _workSec = 45;
                              _restSec = 15;
                              _rounds = 10;
                              _rem = 45;
                            }),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _toggle,
                    icon: Icon(
                      _running ? LucideIcons.pause : LucideIcons.play,
                      size: 15,
                    ),
                    label: Text(_running ? 'Pause' : 'Start HIIT'),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: () {
                      _timer?.cancel();
                      setState(() {
                        _running = false;
                        _curRound = 1;
                        _inWork = true;
                        _rem = _workSec;
                      });
                    },
                    child: const Text('Reset'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// 2. FUEL — HYDRATION CARAFE, CAFFEINE HALF-LIFE & 1-TAP PROTEIN RING
// =============================================================================
class _FuelTab extends StatelessWidget {
  const _FuelTab({required this.controller});
  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = controller.lifeOs;
    final pct = los.todayHydrationProgress;
    final caff = los.activeCaffeineMg();
    final clearAt = los.caffeineClearTime();
    final protRatio = (los.todayProteinGrams /
            math.max(1, los.prefs.dailyProteinGoalG))
        .clamp(0.0, 1.0);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 128),
      children: [
        // Hydration Carafe Card
        ClayCard(
          borderRadius: 28,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const ClaySculpture(
                    assetName: 'life_fuel.png',
                    fallbackIcon: LucideIcons.droplets,
                    fallbackColor: Color(0xFF249BB3),
                    size: 56,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hydration Carafe',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          '${los.todayHydrationMl} / ${los.prefs.dailyWaterGoalMl} ml (${(pct * 100).round()}%)',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: LinearProgressIndicator(
                  minHeight: 12,
                  value: pct,
                  backgroundColor: p.clayWell,
                  color: const Color(0xFF249BB3),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    label: const Text('+250ml Water'),
                    onPressed: () => los.logDrink(name: 'Water', ml: 250),
                  ),
                  ActionChip(
                    label: const Text('+500ml Bottle'),
                    onPressed: () => los.logDrink(name: 'Bottle', ml: 500),
                  ),
                  ActionChip(
                    label: const Text('+250ml Matcha (68mg)'),
                    onPressed: () => los.logDrink(
                      name: 'Matcha',
                      ml: 250,
                      hydrationFactor: 0.9,
                      caffeineMg: 68,
                    ),
                  ),
                  ActionChip(
                    label: const Text('+180ml Coffee (95mg)'),
                    onPressed: () => los.logDrink(
                      name: 'Coffee',
                      ml: 180,
                      hydrationFactor: 0.8,
                      caffeineMg: 95,
                    ),
                  ),
                  ActionChip(
                    label: const Text('+300ml Electrolytes'),
                    onPressed: () => los.logDrink(
                      name: 'Electrolytes',
                      ml: 300,
                      hydrationFactor: 1.15,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Caffeine Half-Life Clock
        ClayCard(
          borderRadius: 24,
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Caffeine Half-Life Clock',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    clearAt == null
                        ? 'Sleep-safe now'
                        : 'Clear by ${DateFormat('HH:mm').format(clearAt)}',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: clearAt == null ? p.routine : p.warning,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${caff.round()} mg currently active (5-hour half-life curve)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  minHeight: 8,
                  value: (caff / 300.0).clamp(0.0, 1.0),
                  backgroundColor: p.clayWell,
                  color: caff > 150 ? p.deadline : p.warning,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 1-Tap Protein & Quick Fuel Ring
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Daily Protein & Fuel',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    '${los.todayProteinGrams}g / ${los.prefs.dailyProteinGoalG}g · ${los.todayCalories} kcal',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: p.routine,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  minHeight: 10,
                  value: protRatio,
                  backgroundColor: p.clayWell,
                  color: p.routine,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    label: const Text('+25g Whey Shake'),
                    onPressed: () => los.logProtein(
                      label: 'Whey Shake',
                      grams: 25,
                      calories: 130,
                    ),
                  ),
                  ActionChip(
                    label: const Text('+18g Eggs'),
                    onPressed: () =>
                        los.logProtein(label: 'Eggs', grams: 18, calories: 220),
                  ),
                  ActionChip(
                    label: const Text('+40g Chicken Bowl'),
                    onPressed: () => los.logProtein(
                      label: 'Chicken Bowl',
                      grams: 40,
                      calories: 520,
                    ),
                  ),
                  ActionChip(
                    label: const Text('+15g Greek Yogurt'),
                    onPressed: () => los.logProtein(
                      label: 'Greek Yogurt',
                      grams: 15,
                      calories: 140,
                    ),
                  ),
                  ActionChip(
                    avatar: const Icon(LucideIcons.plus, size: 13),
                    label: const Text('Custom'),
                    onPressed: () => _showCustomProteinDialog(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showCustomProteinDialog(BuildContext context) {
    final lbl = TextEditingController();
    final g = TextEditingController();
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Protein'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: lbl,
              decoration: const InputDecoration(hintText: 'Meal name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: g,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: 'Grams (e.g. 30)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final grams = int.tryParse(g.text.trim()) ?? 0;
              if (grams > 0) {
                controller.lifeOs.logProtein(
                  label: lbl.text.trim().isEmpty ? 'Meal' : lbl.text.trim(),
                  grams: grams,
                );
              }
              Navigator.of(ctx).pop();
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 3. RHYTHM — ROUTINES HUB + CLEAN STREAK BAD-HABIT BREAKER
// =============================================================================
class _RhythmAndCleanStreaksTab extends StatelessWidget {
  const _RhythmAndCleanStreaksTab({required this.controller});
  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = controller.lifeOs;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: ClayCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Clean Streaks (Quit Bad Habits)',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    TextButton(
                      onPressed: () => _showAddCleanStreak(context),
                      child: const Text('+ Add'),
                    ),
                  ],
                ),
                if (los.cleanStreaks.isEmpty)
                  Text(
                    'Track days clean from late doomscrolling, added sugar, or smoking.',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  for (final cs in los.cleanStreaks)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        children: [
                          Icon(LucideIcons.shieldCheck,
                              size: 16, color: p.routine),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              cs.title,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                          Text(
                            '${cs.cleanDuration().inDays}d ${cs.cleanDuration().inHours % 24}h',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                  color: p.routine,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Reset streak',
                            onPressed: () => los.resetCleanStreak(cs.id),
                            icon: Icon(LucideIcons.rotateCcw,
                                size: 14, color: p.textMuted),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
        Expanded(
          child: RoutinesHubScreen(
            controller: controller,
            embeddedInShell: true,
          ),
        ),
      ],
    );
  }

  void _showAddCleanStreak(BuildContext context) {
    final ctrl = TextEditingController();
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('New Clean Streak'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            hintText: 'e.g. No Doomscrolling after 11 PM',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              controller.lifeOs.addCleanStreak(ctrl.text);
              Navigator.of(ctx).pop();
            },
            child: const Text('Start'),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 4. REST — AUTO-SLEEP DYNAMIC ISLAND CHECK-IN, CUSTOM IDLE TRACKERS & CARE TRAY
// =============================================================================
class _SleepAndCareTab extends StatefulWidget {
  const _SleepAndCareTab({required this.controller});
  final TempoController controller;

  @override
  State<_SleepAndCareTab> createState() => _SleepAndCareTabState();
}

class _SleepAndCareTabState extends State<_SleepAndCareTab> {
  double _hours = 7.5;
  int _quality = 4;
  bool _showManualLog = false;

  String _fmtHour(int h) => '${h.toString().padLeft(2, '0')}:00';

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = widget.controller.lifeOs;
    final tk = los.todayKey;
    final cfg = los.autoSleepConfig;
    final active = los.activeIdleSession;
    final wakeBanner = los.recentAutoWakeEntry;

    final avgSleep = los.sleepLogs.isEmpty
        ? null
        : los.sleepLogs.fold<double>(0, (s, e) => s + e.hours) /
            los.sleepLogs.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 136),
      children: [
        // 0. Auto-Detected Morning Wake Banner (when silence confirmed overnight sleep!)
        if (wakeBanner != null) ...[
          ClayCard(
            borderRadius: 26,
            surfaceColor: p.routineCard,
            accentColor: p.routine,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.sunrise, size: 18, color: p.routine),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Good Morning · Auto-logged ${wakeBanner.hours.toStringAsFixed(1)}h',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Dismiss',
                      onPressed: los.dismissAutoWakeBanner,
                      icon: Icon(LucideIcons.x, size: 15, color: p.textMuted),
                    ),
                  ],
                ),
                Text(
                  'Bedtime ${wakeBanner.bedtimeLabel} → Wake ${wakeBanner.wokeUpAt != null ? DateFormat('HH:mm').format(wakeBanner.wokeUpAt!) : 'now'} · How rested do you feel?',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: [
                    for (var q = 1; q <= 5; q++)
                      ClayChip(
                        label: '$q★',
                        selected: wakeBanner.quality == q,
                        color: p.routine,
                        onTap: () => los.rateRecentAutoWake(q),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 1. LIVE DYNAMIC ISLAND SLEEP CHECK-IN / ACTIVE SESSION CARD
        if (active != null) ...[
          ValueListenableBuilder<int>(
            valueListenable: los.liveTickNotifier,
            builder: (context, _, _) => _ActiveIdleSessionCard(
              session: active,
              onConfirm: los.confirmActiveIdleSession,
              onCancel: los.cancelActiveIdleSession,
              onFinish: () => los.finishActiveIdleSession(),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // 2. AUTO-SLEEP WATCH HERO CARD
        ClayCard(
          borderRadius: 28,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const ClaySculpture(
                    assetName: 'life_sleep.png',
                    fallbackIcon: LucideIcons.moon,
                    fallbackColor: Color(0xFF6661E8),
                    size: 56,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Auto-Sleep & Rest',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          avgSleep == null
                              ? 'Goal ${cfg.targetSleepHours.toStringAsFixed(1)}h · Dynamic Island auto-confirm'
                              : 'Avg ${avgSleep.toStringAsFixed(1)}h / ${cfg.targetSleepHours.toStringAsFixed(1)}h goal (${los.sleepLogs.length} nights)',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  ClayIconButton(
                    icon: LucideIcons.slidersHorizontal,
                    tooltip: 'Customize Auto-Sleep Rules',
                    size: 36,
                    onPressed: () => _showAutoSleepRulesDialog(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Live Auto-Sleep Rule Summary Pill
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: p.clayWell,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: p.clayBorder),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: cfg.enabled ? p.routine : p.textMuted,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cfg.enabled
                                ? 'Auto-Sleep Watch Armed (${_fmtHour(cfg.windowStartHour)}–${_fmtHour(cfg.windowEndHour)})'
                                : 'Auto-Sleep Watch Paused',
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          Text(
                            'When phone locks in window, Dynamic Island asks "Are you sleeping?" · no reply for ${cfg.confirmGraceMinutes}m = auto-counts sleep!',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              if (active == null)
                Row(
                  children: [
                    Expanded(
                      child: ClayButton(
                        label: 'Sleep Now',
                        icon: LucideIcons.moon,
                        color: p.schedule,
                        compact: true,
                        expanded: true,
                        onPressed: () => los.startSleepCheckIn(
                          startImmediatelyConfirmed: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClayButton(
                        label: 'Test Check-In',
                        icon: LucideIcons.sparkles,
                        color: p.accent,
                        compact: true,
                        expanded: true,
                        onPressed: () => los.startSleepCheckIn(
                          graceSeconds: cfg.confirmGraceMinutes * 60,
                        ),
                      ),
                    ),
                  ],
                ),

              // Expandable Manual Quick Sleep Log
              const SizedBox(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _showManualLog = !_showManualLog),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                  child: Row(
                    children: [
                      Text(
                        'Log sleep manually',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: p.textSecondary,
                            ),
                      ),
                      const Spacer(),
                      Icon(
                        _showManualLog
                            ? LucideIcons.chevronUp
                            : LucideIcons.chevronDown,
                        size: 16,
                        color: p.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
              if (_showManualLog) ...[
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Duration: ${_hours.toStringAsFixed(1)} hrs',
                        style: Theme.of(context).textTheme.titleSmall),
                    Text('Quality: $_quality / 5',
                        style: Theme.of(context).textTheme.labelMedium),
                  ],
                ),
                Slider(
                  min: 3.0,
                  max: 12.0,
                  divisions: 18,
                  value: _hours,
                  onChanged: (v) => setState(() => _hours = v),
                ),
                Row(
                  children: [
                    for (var q = 1; q <= 5; q++)
                      Padding(
                        padding: const EdgeInsets.only(right: 5),
                        child: ChoiceChip(
                          label: Text('$q★'),
                          selected: _quality == q,
                          onSelected: (_) => setState(() => _quality = q),
                        ),
                      ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () {
                        los.logSleep(hours: _hours, quality: _quality);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Sleep logged! +8 Clay Drops'),
                          ),
                        );
                      },
                      child: const Text('Log'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. CUSTOM AUTO-CONFIRM TRACKERS (Nap / Screen-Free Reading / Study / Any Habit!)
        Row(
          children: [
            Expanded(
              child: Text(
                'Custom Auto-Trackers',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ClayChip(
              label: 'New Tracker',
              icon: LucideIcons.plus,
              selected: false,
              color: p.accent,
              onTap: () => _showAddCustomTrackerDialog(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (los.customTrackers.isEmpty)
          ClayCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(16),
            child: Text(
              'Create custom Dynamic Island check-in trackers (Power Nap, Screen-Free Reading, Deep Study, Unplugged Rest) — if you don\'t cancel, silence auto-counts your session!',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          ...los.customTrackers.map((t) {
            final col = Color(t.accentHex);
            final hrs = (t.totalMinutesLogged / 60.0);
            final statText = t.totalMinutesLogged >= 60
                ? '${hrs.toStringAsFixed(1)}h total · ${t.sessions.length} sessions'
                : '${t.totalMinutesLogged}m total · ${t.sessions.length} sessions';
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ClayCard(
                borderRadius: 22,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: col,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            t.name,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        Text(
                          '${t.confirmGraceMinutes}m confirm',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Delete tracker',
                          onPressed: () => los.deleteCustomIdleTracker(t.id),
                          icon: Icon(
                            LucideIcons.trash2,
                            size: 14,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '"${t.promptQuestion}" · $statText',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        ClayButton(
                          label: 'Start Check-In',
                          icon: LucideIcons.play,
                          color: col,
                          compact: true,
                          onPressed: () => los.startCustomTrackerCheckIn(t),
                        ),
                        const SizedBox(width: 8),
                        ClayChip(
                          label: 'Track Now',
                          selected: false,
                          color: col,
                          onTap: () => los.startCustomTrackerCheckIn(
                            t,
                            startImmediatelyConfirmed: true,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),

        // 4. Recent Sleep Log History
        if (los.sleepLogs.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'Recent Sleep Log',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          ...los.sleepLogs.reversed.take(7).map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ClayCard(
                    borderRadius: 20,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        Icon(LucideIcons.moon, size: 15, color: p.schedule),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${entry.hours.toStringAsFixed(1)} hrs · ${entry.quality}★',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                '${entry.dateKey} · bed ${entry.bedtimeLabel}${entry.wokeUpAt != null ? ' → wake ${DateFormat('HH:mm').format(entry.wokeUpAt!)}' : ''}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (entry.autoDetected)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: p.schedule.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Auto',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: p.schedule,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
        ],

        const SizedBox(height: 14),
        // 5. AM / PM Supplements & Care Tray
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'AM / PM Supplements & Care',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  TextButton(
                    onPressed: () => _showAddCareDialog(context),
                    child: const Text('+ Add'),
                  ),
                ],
              ),
              if (los.careItems.isEmpty)
                Text(
                  'Add your daily creatine, vitamins, skincare, or meds tray.',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                for (final item in los.careItems)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    onTap: () => los.toggleCareItem(item.id),
                    leading: Icon(
                      item.isDoneOn(tk)
                          ? LucideIcons.circleCheck
                          : LucideIcons.circle,
                      color: item.isDoneOn(tk) ? p.routine : p.textMuted,
                    ),
                    title: Text(item.title),
                    trailing: Text(
                      item.isMorning ? 'AM' : 'PM',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  void _showAutoSleepRulesDialog(BuildContext context) {
    final los = widget.controller.lifeOs;
    var cfg = los.autoSleepConfig;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Auto-Sleep Rules'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-Sleep Dynamic Island Watch'),
                  subtitle: const Text(
                    'Asks when phone locks during bedtime window (quick unlocks auto-cancel)',
                  ),
                  value: cfg.enabled,
                  onChanged: (v) => setS(() => cfg = cfg.copyWith(enabled: v)),
                ),
                const SizedBox(height: 10),
                Text(
                  'Bedtime window: ${_fmtHour(cfg.windowStartHour)} → ${_fmtHour(cfg.windowEndHour)}',
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: const [20, 21, 22, 23, 0, 1]
                                .contains(cfg.windowStartHour)
                            ? cfg.windowStartHour
                            : 22,
                        decoration: const InputDecoration(labelText: 'Start'),
                        items: const [20, 21, 22, 23, 0, 1]
                            .map((h) => DropdownMenuItem(
                                value: h, child: Text(_fmtHour(h))))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setS(() => cfg = cfg.copyWith(windowStartHour: v));
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: const [5, 6, 7, 8, 9, 10, 11]
                                .contains(cfg.windowEndHour)
                            ? cfg.windowEndHour
                            : 8,
                        decoration: const InputDecoration(labelText: 'End'),
                        items: const [5, 6, 7, 8, 9, 10, 11]
                            .map((h) => DropdownMenuItem(
                                value: h, child: Text(_fmtHour(h))))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setS(() => cfg = cfg.copyWith(windowEndHour: v));
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Minimum unattended gap to auto-log (${cfg.minAutoLogMinutes} min)',
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [45, 60, 90, 120]
                      .map(
                        (m) => ChoiceChip(
                          label: Text('${m}m'),
                          selected: cfg.minAutoLogMinutes == m,
                          onSelected: (_) => setS(
                            () => cfg = cfg.copyWith(minAutoLogMinutes: m),
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                Text(
                  'Auto-confirm silence after (${cfg.confirmGraceMinutes} min)',
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [5, 10, 15, 30]
                      .map(
                        (m) => ChoiceChip(
                          label: Text('${m}m'),
                          selected: cfg.confirmGraceMinutes == m,
                          onSelected: (_) => setS(
                            () => cfg = cfg.copyWith(confirmGraceMinutes: m),
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                Text(
                  'Target sleep goal (${cfg.targetSleepHours.toStringAsFixed(1)}h)',
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                Slider(
                  min: 5.5,
                  max: 10.0,
                  divisions: 9,
                  value: cfg.targetSleepHours.clamp(5.5, 10.0),
                  onChanged: (v) =>
                      setS(() => cfg = cfg.copyWith(targetSleepHours: v)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                los.updateAutoSleepConfig(cfg);
                Navigator.of(ctx).pop();
              },
              child: const Text('Save Rules'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddCustomTrackerDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final promptCtrl = TextEditingController();
    var graceMins = 5;
    const ideas = [
      ('Power Nap', 'Are you taking a power nap?', 5),
      ('Screen-Free Read', 'Still reading off-screen?', 5),
      ('Deep Study', 'Still in offline study?', 10),
      ('Meditation', 'Still meditating peacefully?', 5),
    ];

    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New Custom Auto-Tracker'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Quick presets (optional):',
                  style: Theme.of(ctx).textTheme.labelSmall,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ideas
                      .map(
                        (idea) => ActionChip(
                          label: Text(idea.$1),
                          onPressed: () => setS(() {
                            nameCtrl.text = idea.$1;
                            promptCtrl.text = idea.$2;
                            graceMins = idea.$3;
                          }),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Tracker name',
                    hintText: 'Power Nap / Unplugged Reading',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: promptCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Dynamic Island check-in question',
                    hintText: 'Are you still napping?',
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Auto-confirm if no cancel after: ${graceMins}m',
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [2, 5, 10, 15]
                      .map(
                        (m) => ChoiceChip(
                          label: Text('${m}m'),
                          selected: graceMins == m,
                          onSelected: (_) => setS(() => graceMins = m),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                widget.controller.lifeOs.addCustomIdleTracker(
                  name: nameCtrl.text,
                  promptQuestion: promptCtrl.text,
                  confirmGraceMinutes: graceMins,
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddCareDialog(BuildContext context) {
    final ctrl = TextEditingController();
    var isMorning = true;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Care / Supplement'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                decoration: const InputDecoration(
                  hintText: 'e.g. Creatine 5g, Vitamin D3, SPF',
                ),
              ),
              const SizedBox(height: 10),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Morning (AM)')),
                  ButtonSegment(value: false, label: Text('Evening (PM)')),
                ],
                selected: {isMorning},
                onSelectionChanged: (s) => setS(() => isMorning = s.first),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                widget.controller.lifeOs
                    .addCareItem(ctrl.text, isMorning: isMorning);
                Navigator.of(ctx).pop();
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Live Dynamic Island Check-In & Active Sleep / Custom Tracker Card:
/// - While waiting for confirmation: shows countdown ("No reply = auto-counts!")
///   plus crisp "I'm Awake (Cancel)" & "Yes, Sleeping" buttons.
/// - Once confirmed (manually or by silence): counts UP live until Wake / Finish!
class _ActiveIdleSessionCard extends StatelessWidget {
  const _ActiveIdleSessionCard({
    required this.session,
    required this.onConfirm,
    required this.onCancel,
    required this.onFinish,
  });

  final ActiveIdleSession session;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final col = Color(session.accentHex);
    final now = DateTime.now();

    if (!session.confirmed) {
      final remSec = session.checkExpiresAt == null
          ? 0
          : session.checkExpiresAt!.difference(now).inSeconds.clamp(0, 3600);
      return ClayCard(
        borderRadius: 28,
        surfaceColor: p.scheduleCard,
        accentColor: col,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.moon, size: 18, color: col),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'DYNAMIC ISLAND CHECK-IN',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: col,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                        ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  RunRouteService.formatDuration(remSec),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: col,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              session.promptQuestion,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Tap "${session.isSleep ? 'I\'m Awake' : 'Cancel'}" to stop — or ignore & silence automatically counts ${session.trackerName} from ${DateFormat('HH:mm').format(session.startedAt)}.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onCancel,
                    icon: const Icon(LucideIcons.x, size: 15),
                    label: Text(
                      session.isSleep ? 'I\'m Awake' : 'Cancel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onConfirm,
                    icon: const Icon(LucideIcons.check, size: 15),
                    label: Text(
                      session.isSleep ? 'Yes, Sleeping' : 'Yes, Track',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final elapsedSec = math.max(0, now.difference(session.startedAt).inSeconds);
    return ClayCard(
      borderRadius: 28,
      surfaceColor: p.scheduleCard,
      accentColor: col,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.moon, size: 18, color: col),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  session.isSleep
                      ? 'SLEEPING · DYNAMIC ISLAND ACTIVE'
                      : 'TRACKING ${session.trackerName.toUpperCase()}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: col,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                ),
              ),
              Text(
                'Since ${DateFormat('HH:mm').format(session.startedAt)}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            RunRouteService.formatDuration(elapsedSec),
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  color: col,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onFinish,
                  icon: const Icon(LucideIcons.sunrise, size: 15),
                  label: Text(
                    session.isSleep ? 'I\'m Awake · Log Sleep' : 'Finish & Log',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onCancel,
                child: const Text('Discard'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
