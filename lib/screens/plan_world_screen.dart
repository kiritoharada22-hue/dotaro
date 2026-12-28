import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/life_os_models.dart';
import '../domain/models.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import '../widgets/life_os_shared.dart';
import 'all_items_screen.dart';
import 'calendar_screen.dart';

/// World 2 — PLAN (`Calendar` · `Matrix` · `Goals` · `Library`)
class PlanWorldScreen extends StatelessWidget {
  const PlanWorldScreen({super.key, required this.controller});

  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final los = controller.lifeOs;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, los]),
      builder: (context, _) {
        const tabs = ['Calendar', 'Matrix', 'Goals', 'Library'];
        final rawSub = los.activeSubtabFor(DotaroWorld.plan);
        final active = tabs.contains(rawSub) ? rawSub : 'Calendar';

        return Column(
          children: [
            WorldStudioHeader(
              controller: controller,
              world: DotaroWorld.plan,
              headline: 'Plan & Ambitions',
              subtabs: tabs,
              activeSubtab: active,
              onSelectSubtab: (s) => los.setSubtab(DotaroWorld.plan, s),
            ),
            Expanded(
              child: switch (active) {
                'Matrix' => _EisenhowerMatrixTab(controller: controller),
                'Goals' => _GoalsAndWheelTab(controller: controller),
                'Library' => _LibraryWithCustomTagsTab(controller: controller),
                _ => _CalendarWithBlueprintsTab(controller: controller),
              },
            ),
          ],
        );
      },
    );
  }
}

class _CalendarWithBlueprintsTab extends StatelessWidget {
  const _CalendarWithBlueprintsTab({required this.controller});
  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final los = controller.lifeOs;
    return Column(
      children: [
        SizedBox(
          height: 54,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
            scrollDirection: Axis.horizontal,
            itemCount: los.blueprints.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, idx) {
              final bp = los.blueprints[idx];
              final col = Color(bp.accentHex);
              return ClayCard(
                borderRadius: 18,
                elevation: 0.45,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    useRootNavigator: false,
                    builder: (ctx) => AlertDialog(
                      title: Text('Load "${bp.name}" blueprint?'),
                      content: Text(
                        'Adds ${bp.blocks.length} schedule blocks onto Today.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          child: const Text('Load'),
                        ),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  SoundHaptics.tap();
                  final ids = await controller.applyDayBlueprintWithIds(bp);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).clearSnackBars();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Loaded "${bp.name}" (${ids.length} blocks added to Today)',
                        ),
                        action: ids.isEmpty
                            ? null
                            : SnackBarAction(
                                label: 'Undo',
                                onPressed: () async {
                                  for (final id in ids) {
                                    await controller.deleteItem(id);
                                  }
                                },
                              ),
                      ),
                    );
                  }
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: col,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      bp.name,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(width: 5),
                    Icon(LucideIcons.plus, size: 12, color: col),
                  ],
                ),
              );
            },
          ),
        ),
        Expanded(
          child: CalendarScreen(
            controller: controller,
            embeddedInShell: true,
          ),
        ),
      ],
    );
  }
}

class _EisenhowerMatrixTab extends StatelessWidget {
  const _EisenhowerMatrixTab({required this.controller});
  final TempoController controller;

  String _quadrantFor(TempoItemModel item) {
    final override = controller.lifeOs.matrixQuadrants[item.id];
    if (override != null) return override;
    if (item.priority == ItemPriority.urgent ||
        item.priority == ItemPriority.high) {
      return item.type == ItemType.deadline ? 'do' : 'schedule';
    }
    if (item.type == ItemType.routine) return 'batch';
    return 'later';
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final activeItems = controller.items
        .where((i) => !i.isDeleted && i.status == ItemStatus.active)
        .toList();

    final quads = [
      (key: 'do', title: 'Do Now', sub: 'Urgent & Important', color: p.deadline),
      (key: 'schedule', title: 'Schedule', sub: 'Important · Planned', color: p.schedule),
      (key: 'batch', title: 'Batch', sub: 'Quick & Routine', color: p.warning),
      (key: 'later', title: 'Later', sub: 'Low Pressure', color: p.routine),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 128),
      children: [
        Text(
          'Tap any item to move it across quadrants or complete it.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: quads.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 0.84,
          ),
          itemBuilder: (context, idx) {
            final q = quads[idx];
            final list = activeItems
                .where((i) => _quadrantFor(i) == q.key)
                .toList();
            return ClayCard(
              borderRadius: 24,
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: q.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          q.title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      Text(
                        '${list.length}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: q.color,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ],
                  ),
                  Text(
                    q.sub,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(fontSize: 10),
                  ),
                  const SizedBox(height: 10),
                  if (list.isEmpty)
                    Expanded(
                      child: Center(
                        child: Text(
                          'Clear',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: ListView.separated(
                        padding: EdgeInsets.zero,
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (context, i) {
                          final item = list[i];
                          return GestureDetector(
                            onTap: () => _showMoveSheet(context, item, quads),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: p.clayWell,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: p.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  void _showMoveSheet(
    BuildContext context,
    TempoItemModel item,
    List<({String key, String title, String sub, Color color})> quads,
  ) {
    final p = TempoPalette.of(context);
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: false,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: p.canvasBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(item.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final q in quads)
                  ActionChip(
                    avatar: Icon(LucideIcons.circleDot, size: 14, color: q.color),
                    label: Text('Move to ${q.title}'),
                    onPressed: () {
                      controller.lifeOs.setMatrixQuadrant(item.id, q.key);
                      Navigator.of(context).pop();
                    },
                  ),
                ActionChip(
                  avatar: Icon(LucideIcons.check, size: 14, color: p.routine),
                  label: const Text('Mark Done'),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    Navigator.of(context).pop();
                    final undo = await controller.toggleItemDoneWithUndo(item);
                    messenger.clearSnackBars();
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text('Updated "${item.title}"'),
                        action: SnackBarAction(
                          label: 'Undo',
                          onPressed: () {
                            undo();
                          },
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _GoalsAndWheelTab extends StatelessWidget {
  const _GoalsAndWheelTab({required this.controller});
  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = controller.lifeOs;
    final scores = los.computeLifeBalanceScores(
      focusMinutesLast7d: controller.focusMinutesLast7Days,
      routineRate: controller.routineCompletionRateLast7Days,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 128),
      children: [
        // 6-Pillar Life Balance Radar Card with custom plan_goals.png sculpture!
        ClayCard(
          borderRadius: 28,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const ClaySculpture(
                    assetName: 'plan_goals.png',
                    fallbackIcon: LucideIcons.compass,
                    fallbackColor: Color(0xFF6661E8),
                    size: 52,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '6-Pillar Life Balance',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          'Live pulse across work, fitness, mind, creativity & finance',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  SizedBox(
                    width: 126,
                    height: 126,
                    child: CustomPaint(
                      painter: _LifeWheelPainter(
                        scores: scores,
                        gridColor: p.clayBorder,
                        accent: p.schedule,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      children: [
                        for (final pillar in LifePillar.values)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Row(
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: Color(pillar.accentHex),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    pillar.label,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(fontSize: 11),
                                  ),
                                ),
                                Text(
                                  '${((scores[pillar] ?? 0.5) * 100).round()}%',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // D-Day Countdowns
        Row(
          children: [
            Expanded(
              child: Text(
                'D-Day Countdowns',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              onPressed: () => _showAddCountdownDialog(context),
              icon: const Icon(LucideIcons.plus, size: 15),
              label: const Text('Add D-Day'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (los.countdowns.isEmpty)
          ClayCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            onTap: () => _showAddCountdownDialog(context),
            child: Row(
              children: [
                Icon(LucideIcons.calendarHeart, size: 18, color: p.schedule),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No D-Days pinned yet — tap + Add D-Day for trips, exams, or race day.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          )
        else
          SizedBox(
            height: 108,
            child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: los.countdowns.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, idx) {
              final cd = los.countdowns[idx];
              final col = Color(cd.accentHex);
              final days = cd.daysRemaining();
              return SizedBox(
                width: 168,
                child: ClayCard(
                  borderRadius: 22,
                  padding: const EdgeInsets.all(13),
                  onTap: () {
                    los.pinCountdown(cd.id);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Pinned "${cd.title}" to Today & Widgets'),
                      ),
                    );
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              days >= 0 ? '$days days' : '${days.abs()}d ago',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(color: col),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                cd.pinned
                                    ? LucideIcons.pin
                                    : LucideIcons.calendar,
                                size: 14,
                                color: cd.pinned ? col : p.textMuted,
                              ),
                              const SizedBox(width: 6),
                              GestureDetector(
                                onTap: () async {
                                  if (await confirmDotaroDelete(
                                    context,
                                    title: 'Delete "${cd.title}"?',
                                    message: 'Remove this D-Day countdown?',
                                  )) {
                                    await los.deleteCountdown(cd.id);
                                  }
                                },
                                child: Icon(
                                  LucideIcons.x,
                                  size: 14,
                                  color: p.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cd.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            DateFormat('d MMM yyyy').format(cd.targetDate),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 16),

        // Goals & Milestones
        Row(
          children: [
            Expanded(
              child: Text(
                'Goals & Milestones',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              onPressed: () => _showAddGoalDialog(context),
              icon: const Icon(LucideIcons.plus, size: 15),
              label: const Text('New Goal'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (los.goals.isEmpty)
          ClayCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            onTap: () => _showAddGoalDialog(context),
            child: Row(
              children: [
                Icon(LucideIcons.target, size: 18, color: p.deadline),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No goals yet — tap + New Goal to map your milestones across the 6 life pillars.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          )
        else
          for (final g in los.goals)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ClayCard(
              borderRadius: 24,
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Color(g.pillar.accentHex)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            g.pillar.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: Color(g.pillar.accentHex),
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${(g.progress * 100).round()}%',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: Color(g.pillar.accentHex),
                            ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Delete goal',
                        onPressed: () async {
                          if (await confirmDotaroDelete(
                            context,
                            title: 'Delete "${g.title}"?',
                            message:
                                'Remove this goal and all of its milestones?',
                          )) {
                            await los.deleteGoal(g.id);
                          }
                        },
                        icon: Icon(
                          LucideIcons.trash2,
                          size: 14,
                          color: p.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(g.title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      minHeight: 7,
                      value: g.progress,
                      backgroundColor: p.clayWell,
                      color: Color(g.pillar.accentHex),
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final m in g.milestones)
                    GestureDetector(
                      onTap: () {
                        SoundHaptics.tap();
                        los.toggleGoalMilestone(g.id, m.id);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Icon(
                              m.done
                                  ? LucideIcons.circleCheck
                                  : LucideIcons.circle,
                              size: 16,
                              color: m.done
                                  ? Color(g.pillar.accentHex)
                                  : p.textMuted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                m.title,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: m.done
                                          ? p.textMuted
                                          : p.textPrimary,
                                      decoration: m.done
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  void _showAddCountdownDialog(BuildContext context) {
    final titleCtrl = TextEditingController();
    var daysOut = 30;
    String? errorMsg;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New D-Day Countdown'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'e.g. Tokyo Trip, Finals, Marathon',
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
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('In $daysOut days'),
                  Expanded(
                    child: Slider(
                      min: 1,
                      max: 365,
                      value: daysOut.clamp(1, 365).toDouble(),
                      onChanged: (v) => setS(() => daysOut = v.round()),
                    ),
                  ),
                ],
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
                if (titleCtrl.text.trim().isEmpty) {
                  setS(() => errorMsg = 'Enter a countdown title.');
                  return;
                }
                controller.lifeOs.addCountdown(
                  title: titleCtrl.text.trim(),
                  targetDate: DateTime.now().add(Duration(days: daysOut)),
                  pinned: true,
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), titleCtrl.dispose);
    });
  }

  void _showAddGoalDialog(BuildContext context) {
    final titleCtrl = TextEditingController();
    final msCtrl = TextEditingController();
    var pillar = LifePillar.work;
    String? errorMsg;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New Life Goal'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Goal title'),
              ),
              const SizedBox(height: 10),
              DropdownButton<LifePillar>(
                value: pillar,
                isExpanded: true,
                items: LifePillar.values
                    .map(
                      (p) => DropdownMenuItem(value: p, child: Text(p.label)),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setS(() => pillar = v);
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: msCtrl,
                decoration: const InputDecoration(
                  hintText: 'Milestones (comma-separated)',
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
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) {
                  setS(() => errorMsg = 'Enter a goal title.');
                  return;
                }
                controller.lifeOs.addGoal(
                  title: titleCtrl.text.trim(),
                  pillar: pillar,
                  milestoneTitles: msCtrl.text
                      .split(',')
                      .map((e) => e.trim())
                      .where((e) => e.isNotEmpty)
                      .toList(),
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Create Goal'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        titleCtrl.dispose();
        msCtrl.dispose();
      });
    });
  }
}

class _LifeWheelPainter extends CustomPainter {
  const _LifeWheelPainter({
    required this.scores,
    required this.gridColor,
    required this.accent,
  });

  final Map<LifePillar, double> scores;
  final Color gridColor;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = math.min(size.width, size.height) * 0.44;
    final pillars = LifePillar.values;
    final n = pillars.length;

    final gridPaint = Paint()
      ..color = gridColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (final ring in [0.33, 0.66, 1.0]) {
      final path = Path();
      for (var i = 0; i < n; i++) {
        final ang = -math.pi / 2 + (2 * math.pi * i / n);
        final pt = Offset(
          center.dx + math.cos(ang) * maxR * ring,
          center.dy + math.sin(ang) * maxR * ring,
        );
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, gridPaint);
    }

    final dataPath = Path();
    for (var i = 0; i < n; i++) {
      final v = (scores[pillars[i]] ?? 0.4).clamp(0.15, 1.0);
      final ang = -math.pi / 2 + (2 * math.pi * i / n);
      final pt = Offset(
        center.dx + math.cos(ang) * maxR * v,
        center.dy + math.sin(ang) * maxR * v,
      );
      if (i == 0) {
        dataPath.moveTo(pt.dx, pt.dy);
      } else {
        dataPath.lineTo(pt.dx, pt.dy);
      }
      canvas.drawCircle(
        pt,
        3.5,
        Paint()..color = Color(pillars[i].accentHex),
      );
    }
    dataPath.close();
    canvas.drawPath(
      dataPath,
      Paint()
        ..color = accent.withValues(alpha: 0.22)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      dataPath,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _LifeWheelPainter old) {
    if (old.gridColor != gridColor || old.accent != accent) return true;
    if (old.scores.length != scores.length) return true;
    for (final entry in scores.entries) {
      if (old.scores[entry.key] != entry.value) return true;
    }
    return false;
  }
}

class _LibraryWithCustomTagsTab extends StatefulWidget {
  const _LibraryWithCustomTagsTab({required this.controller});
  final TempoController controller;

  @override
  State<_LibraryWithCustomTagsTab> createState() =>
      _LibraryWithCustomTagsTabState();
}

class _LibraryWithCustomTagsTabState extends State<_LibraryWithCustomTagsTab> {
  String? _selectedCustomTag;

  @override
  Widget build(BuildContext context) {
    final los = widget.controller.lifeOs;
    final activeFilter = _selectedCustomTag != null &&
            los.customTags.any((t) => t.name == _selectedCustomTag)
        ? _selectedCustomTag
        : null;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 34,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: los.customTags.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (context, idx) {
                      if (idx == los.customTags.length) {
                        return ActionChip(
                          avatar: const Icon(LucideIcons.plus, size: 13),
                          label: const Text('Custom Tag'),
                          onPressed: () => _addTagDialog(context),
                        );
                      }
                      final t = los.customTags[idx];
                      final col = Color(t.colorHex);
                      final isSelected = activeFilter == t.name;
                      return InputChip(
                        avatar: CircleAvatar(backgroundColor: col, radius: 5),
                        label: Text(t.name),
                        selected: isSelected,
                        selectedColor: col.withValues(alpha: 0.22),
                        onSelected: (_) {
                          SoundHaptics.tap();
                          setState(() {
                            _selectedCustomTag = isSelected ? null : t.name;
                          });
                        },
                        onDeleted: () async {
                          if (!await confirmDotaroDelete(
                            context,
                            title: 'Delete "#${t.name}" tag?',
                            message: 'Remove this custom tag from your Library?',
                          )) {
                            return;
                          }
                          if (mounted && _selectedCustomTag == t.name) {
                            setState(() => _selectedCustomTag = null);
                          }
                          await los.deleteCustomTag(t.id);
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: AllItemsScreen(
            controller: widget.controller,
            embeddedInShell: true,
            externalTagFilter: activeFilter,
          ),
        ),
      ],
    );
  }

  void _addTagDialog(BuildContext context) {
    final ctrl = TextEditingController();
    const swatches = [0xFF6661E8, 0xFFEC6454, 0xFF2DA87F, 0xFFD99B2E, 0xFF9B63E8, 0xFF249BB3];
    var picked = swatches.first;
    String? errorMsg;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New Custom Tag'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'e.g. Side Project'),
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
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                children: swatches
                    .map(
                      (hex) => GestureDetector(
                        onTap: () => setS(() => picked = hex),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: Color(hex),
                            shape: BoxShape.circle,
                            border: picked == hex
                                ? Border.all(color: Colors.white, width: 3)
                                : null,
                          ),
                        ),
                      ),
                    )
                    .toList(),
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
                if (ctrl.text.trim().isEmpty) {
                  setS(() => errorMsg = 'Enter a tag name.');
                  return;
                }
                widget.controller.lifeOs.addCustomTag(ctrl.text, picked);
                Navigator.of(ctx).pop();
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), ctrl.dispose);
    });
  }
}
