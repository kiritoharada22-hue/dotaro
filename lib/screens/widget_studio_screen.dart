import 'package:flutter/foundation.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';

/// Live in-app Widget Studio previewing ALL 8 Home Screen Widgets (Small,
/// Medium & new Large 4×4 Life OS Command Center) + 6 iOS Lock Screen Widgets
/// (Circular Rings, Inline Glance & Progress-Bar Rectangular Strips), plus a
/// crystal-clear 2-step iOS Widget Gallery discovery guide.
class WidgetStudioScreen extends StatelessWidget {
  const WidgetStudioScreen({super.key, required this.controller});

  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.lifeOs]),
      builder: (context, _) {
        final snap = controller.widgetSnapshot;
        final los = controller.lifeOs;
        final cur = los.prefs.currencySymbol;
        final pinned = los.pinnedCountdown;
        final waterRatio = los.todayHydrationProgress;
        final budgetRatio = los.prefs.dailyBudget <= 0
            ? 0.0
            : (los.todaySpend / los.prefs.dailyBudget).clamp(0.0, 1.0);

        return Scaffold(
          body: AmbientMeshBackground(
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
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
                          'Widget Studio',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                      const ClaySculpture(
                        assetName: 'clay_widgets.png',
                        fallbackIcon: LucideIcons.layoutGrid,
                        fallbackColor: Color(0xFF8B6A9E),
                        size: 46,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // 2-Step iOS Widget Gallery Discovery Guide
                  ClayCard(
                    borderRadius: 24,
                    surfaceColor: p.scheduleCard,
                    accentColor: p.schedule,
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(LucideIcons.sparkles,
                                size: 15, color: p.schedule),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                defaultTargetPlatform == TargetPlatform.android
                                    ? 'HOW TO ADD ALL 3 ANDROID HOME WIDGETS'
                                    : 'HOW TO ADD ALL 8 HOME & 6 LOCK WIDGETS',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      color: p.schedule,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.6,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (defaultTargetPlatform == TargetPlatform.android) ...[
                          Text(
                            '1. Home Screen (Today · Countdown · Checklist): Long-press any empty space on your Home Screen → tap Widgets → find "Dotaro" → drag Today, Deadline Countdown, or Interactive Daily Routines onto your screen.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '2. Interactive Taps: Check off daily routines straight from the Checklist widget without opening the app.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ] else ...[
                          Text(
                            '1. Home Screen (Small · Medium · Large 4×4): Long-press any empty space → tap + → search "Dotaro" → swipe sideways across all 8 widget cards.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '2. Lock Screen (6 Info-Dense Widgets): Long-press Lock Screen → Customize → Lock Screen → tap below the clock → search "Dotaro" → swipe sideways for Rings, Command Strip, Live Deadline, Fuel, Fitness & Vault.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                        const SizedBox(height: 10),
                        ClayButton(
                          label: 'Sync All Widgets Now',
                          icon: LucideIcons.refreshCw,
                          color: p.schedule,
                          compact: true,
                          expanded: true,
                          onPressed: () async {
                            await controller.widgetSync.syncToHomeWidgets(
                              items: controller.items,
                              completions: controller.completions,
                              settings: controller.settings,
                              lifeOsExtras: controller.lifeOs.buildWidgetExtras(),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    defaultTargetPlatform ==
                                            TargetPlatform.android
                                        ? 'Synced Dotaro v3.1 snapshot to your 3 Android Home Screen widgets.'
                                        : 'Synced Dotaro v3.1 snapshot to all 8 Home & 6 Lock Screen widgets.',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // iOS Lock Screen Widgets Preview (All 6 Rich Widgets!)
                  Text(
                    defaultTargetPlatform == TargetPlatform.android
                        ? 'iOS Lock Screen Preview (6 Animated Widgets on iOS 16+)'
                        : '6 Lock Screen Widgets (iOS 16+ · Animated Counters)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF28201D), Color(0xFF1A1412)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: p.clayShadow.withValues(alpha: 0.25),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                          spreadRadius: -4,
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        // 1. Inline top-of-clock live countdown
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              LucideIcons.hourglass,
                              size: 12,
                              color: Colors.white.withValues(alpha: 0.78),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                '${snap.topDeadlineTitle} · ${snap.topDeadlineCountdown}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withValues(alpha: 0.82),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '09:41',
                          style: Theme.of(context)
                              .textTheme
                              .displayLarge
                              ?.copyWith(
                                fontSize: 40,
                                height: 1.05,
                                color: Colors.white.withValues(alpha: 0.92),
                                letterSpacing: -1.0,
                              ),
                        ),
                        const SizedBox(height: 12),

                        // Row A: 3 Circular Rings (Daily Ring · Fuel Drop · Weekly Run km)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _LockRingPreview(
                              color: p.routine,
                              topValue: '${snap.doneCount}',
                              bottomLabel: '/${snap.totalCount}',
                            ),
                            _LockRingPreview(
                              color: const Color(0xFF249BB3),
                              topValue: '${(waterRatio * 100).round()}%',
                              bottomLabel: 'Fuel',
                            ),
                            _LockRingPreview(
                              color: p.deadline,
                              topValue: los.weeklyRunKm.toStringAsFixed(1),
                              bottomLabel: 'km',
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Row B: Info-dense Rectangular Command Strip + Vault Budget/Bills Strip
                        Row(
                          children: [
                            Expanded(
                              child: _LockRectPreview(
                                accent: p.deadline,
                                kicker:
                                    'DOTARO · ${snap.doneCount}/${snap.totalCount} · ${(waterRatio * 100).round()}%',
                                title: snap.nextUpTitle,
                                progress: snap.totalCount == 0
                                    ? 1.0
                                    : (snap.doneCount / snap.totalCount)
                                        .clamp(0.0, 1.0),
                                footer: los.unpaidBillsSorted.isNotEmpty
                                    ? '${los.unpaidBillsSorted.first.title} ($cur${los.unpaidBillsSorted.first.amount.toStringAsFixed(0)})'
                                    : snap.nextUpSubtitle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _LockRectPreview(
                                accent: p.schedule,
                                kicker:
                                    'VAULT · $cur${los.todaySpend.toStringAsFixed(0)}/$cur${los.prefs.dailyBudget.toStringAsFixed(0)}',
                                title: pinned != null
                                    ? '${pinned.daysRemaining()}d · ${pinned.title}'
                                    : 'Budget & Bills',
                                progress: budgetRatio,
                                footer: los.sleepLogs.isNotEmpty
                                    ? '${los.sleepLogs.last.hours.toStringAsFixed(1)}h sleep'
                                    : 'Auto-Sleep armed',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // NEW Large 4x4 Life OS Command Center Widget
                  if (defaultTargetPlatform == TargetPlatform.android) ...[
                    Text(
                      'Android includes 3 native Home widgets (Today, Countdown & Interactive Checklist) plus previews of all 8 Dotaro Life OS layouts below:',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                  ],
                  Text(
                    '1. Large 4×4 Life OS Command Center (NEW)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ClayCard(
                    borderRadius: 28,
                    surfaceColor: p.claySurface,
                    accentColor: p.schedule,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            DotaroBead(color: p.deadline, size: 8),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                'DOTARO · ${snap.dateLabel.toUpperCase()}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: p.scheduleSoft,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                snap.summaryLine,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(color: p.schedule),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (snap.todayRows.isEmpty)
                          Text(
                            '${snap.nextUpTitle} · ${snap.nextUpSubtitle}',
                            style: Theme.of(context).textTheme.bodySmall,
                          )
                        else
                          ...snap.todayRows.take(3).map(
                                (row) => Padding(
                                  padding: const EdgeInsets.only(bottom: 5),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          color: p.colorForType(row.type),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          row.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12.5,
                                            decoration: row.done
                                                ? TextDecoration.lineThrough
                                                : null,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        row.subtitle,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: p.clayWell,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'FUEL · +250ml',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: const Color(0xFF249BB3),
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${los.todayHydrationMl}/${los.prefs.dailyWaterGoalMl}ml',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    const SizedBox(height: 4),
                                    ClayProgressBar(
                                      value: waterRatio,
                                      color: const Color(0xFF249BB3),
                                      height: 5,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: p.clayWell,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'FITNESS & REST',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: p.routine,
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${los.weeklyRunKm.toStringAsFixed(1)}km · ${los.weeklyWorkoutCount} sess',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      los.sleepLogs.isNotEmpty
                                          ? '${los.sleepLogs.last.hours.toStringAsFixed(1)}h sleep'
                                          : 'Auto-Sleep armed',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 2. Countdown Widget (2x2)
                  Text(
                    '2. Deadline Countdown (2×2 + Lock Strip)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 224,
                      child: ClayCard(
                        borderRadius: 28,
                        surfaceColor: p.deadlineCard,
                        accentColor: p.deadline,
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(LucideIcons.hourglass,
                                    size: 15, color: p.deadline),
                                const SizedBox(width: 6),
                                Text(
                                  snap.topDeadlinePriority.toUpperCase(),
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(color: p.deadline),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              snap.topDeadlineCountdown,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineMedium
                                  ?.copyWith(color: p.deadline),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              snap.topDeadlineTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 12),
                            ClayProgressBar(
                              value: snap.topDeadlineProgress / 100.0,
                              color: p.deadline,
                              height: 7,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 3. Routine Checklist Widget (4x2)
                  Text(
                    '3. Routine Checklist (4×2 Interactive)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ClayCard(
                    borderRadius: 28,
                    surfaceColor: p.routineCard,
                    accentColor: p.routine,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(LucideIcons.repeat,
                                size: 15, color: p.routine),
                            const SizedBox(width: 6),
                            Text(
                              'DAILY ROUTINES',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: p.routine),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (snap.checklistRows.isEmpty)
                          const Text('No routines scheduled today.')
                        else
                          ...snap.checklistRows.map(
                            (r) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  Icon(
                                    r.done
                                        ? LucideIcons.checkSquare
                                        : LucideIcons.square,
                                    size: 17,
                                    color: p.routine,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      r.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        decoration: r.done
                                            ? TextDecoration.lineThrough
                                            : null,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    r.subtitle,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(color: p.routine),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 4. Fuel Carafe & Caffeine Widget
                  Text(
                    '4. Fuel Carafe & Protein (Interactive +250ml)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ClayCard(
                    borderRadius: 28,
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const ClaySculpture(
                          assetName: 'life_fuel.png',
                          fallbackIcon: LucideIcons.droplets,
                          fallbackColor: Color(0xFF249BB3),
                          size: 46,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${los.todayHydrationMl} / ${los.prefs.dailyWaterGoalMl} ml',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                'Protein ${los.todayProteinGrams}/${los.prefs.dailyProteinGoalG}g · Caffeine ${los.activeCaffeineMg().round()}mg',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        ClayChip(
                          label: '+250ml',
                          selected: true,
                          color: const Color(0xFF249BB3),
                          onTap: () => los.logDrink(name: 'Water', ml: 250),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 5. Fitness & Morning Run Pulse Widget
                  Text(
                    '5. Fitness & Run Pulse (Home + Lock Ring)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ClayCard(
                    borderRadius: 28,
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const ClaySculpture(
                          assetName: 'life_run.png',
                          fallbackIcon: LucideIcons.footprints,
                          fallbackColor: Color(0xFF2DA87F),
                          size: 46,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${los.weeklyRunKm.toStringAsFixed(1)} km this week · ${los.weeklyWorkoutCount} sessions',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                'Next split: ${los.gymSplits.isNotEmpty ? los.gymSplits.first.name : 'Push Day'} · ${los.sleepLogs.isNotEmpty ? '${los.sleepLogs.last.hours.toStringAsFixed(1)}h sleep' : 'Auto-Sleep armed'}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 6. Mind Beads & Kiln Widget
                  Text(
                    '6. Mind Beads & Kiln Shelf (1-Tap Mood)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ClayCard(
                    borderRadius: 28,
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const ClaySculpture(
                          assetName: 'mind_journal.png',
                          fallbackIcon: LucideIcons.sparkles,
                          fallbackColor: Color(0xFF9B63E8),
                          size: 46,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Mood: ${los.todayJournal?.mood.label ?? 'Tap a bead to log'}',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                '${los.clayDrops} Clay Drops · ${los.unlockedKilnIds.length}/6 Kiln vessels',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 7. Vault D-Day & Budget Pulse Widget
                  Text(
                    '7. Vault D-Day, Bills & Daily Budget',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ClayCard(
                    borderRadius: 28,
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const ClaySculpture(
                          assetName: 'vault_jar.png',
                          fallbackIcon: LucideIcons.wallet,
                          fallbackColor: Color(0xFF249BB3),
                          size: 46,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                pinned != null
                                    ? '${pinned.title} · in ${pinned.daysRemaining()}d'
                                    : 'No D-Day countdown pinned',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                los.unpaidBillsSorted.isNotEmpty
                                    ? 'Bill due: ${los.unpaidBillsSorted.first.title} ($cur${los.unpaidBillsSorted.first.amount.toStringAsFixed(0)}) · Spent $cur${los.todaySpend.toStringAsFixed(0)}/$cur${los.prefs.dailyBudget.toStringAsFixed(0)}'
                                    : 'All bills clear · Spent $cur${los.todaySpend.toStringAsFixed(0)}/$cur${los.prefs.dailyBudget.toStringAsFixed(0)} today',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 8. 7-Mode Dynamic Island Live Hub Preview
                  Text(
                    'Dynamic Island (All Notifications + Lock Screen Music)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141218),
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(LucideIcons.bellRing,
                                size: 14, color: p.deadline),
                            const SizedBox(width: 6),
                            Text(
                              'ALL ALERTS ROUTED TO DYNAMIC ISLAND',
                              style: TextStyle(
                                color: p.deadline,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.7,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Focus · Chained Rituals · Gym Rest · Outdoor GPS Run · Auto-Sleep ("I\'m Still Awake" / "Good Morning · Wake Up") · Spotify-Style Lock Screen Music · Bill, Birthday & SideStore Alerts',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                            height: 1.35,
                          ),
                        ),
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

class _LockRingPreview extends StatelessWidget {
  const _LockRingPreview({
    required this.color,
    required this.topValue,
    required this.bottomLabel,
  });

  final Color color;
  final String topValue;
  final String bottomLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: 0.08),
        border: Border.all(
          color: color.withValues(alpha: 0.85),
          width: 3.5,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            topValue,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              height: 1.0,
            ),
          ),
          Text(
            bottomLabel,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _LockRectPreview extends StatelessWidget {
  const _LockRectPreview({
    required this.accent,
    required this.kicker,
    required this.title,
    required this.progress,
    required this.footer,
  });

  final Color accent;
  final String kicker;
  final String title;
  final double progress;
  final String footer;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            kicker,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: accent,
              fontSize: 8.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 3.5,
              backgroundColor: Colors.white.withValues(alpha: 0.16),
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            footer,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.68),
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}
