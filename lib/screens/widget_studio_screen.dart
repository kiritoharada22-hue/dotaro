import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';

/// Live in-app Widget Studio previewing the 3 Android Home-Screen Widgets
/// (Today Overview, Countdown, Checklist) kept in sync via home_widget.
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
                  const SizedBox(height: 8),
                  Text(
                    'Live preview of your Home Screen & iOS Lock Screen widgets. Long-press your Home or Lock Screen → tap + → search Dotaro.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 18),

                  // iOS Lock Screen Widgets Preview (Inline + Circular Ring + Rectangular)
                  Text(
                    'Lock Screen Widgets (iOS 16+)',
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
                        // Inline top-of-clock widget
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
                        Row(
                          children: [
                            // Circular Daily Ring widget
                            Container(
                              width: 58,
                              height: 58,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.08),
                                border: Border.all(
                                  color: p.routine.withValues(alpha: 0.85),
                                  width: 3.5,
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '${snap.doneCount}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      height: 1.0,
                                    ),
                                  ),
                                  Text(
                                    '/${snap.totalCount}',
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.65),
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            // Rectangular Next Up widget
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'DOTARO · ${snap.doneCount}/${snap.totalCount}',
                                      style: TextStyle(
                                        color: p.deadline,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      snap.nextUpTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      snap.nextUpSubtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white
                                            .withValues(alpha: 0.68),
                                        fontSize: 11,
                                      ),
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
                  const SizedBox(height: 22),

                  // 1. Today Overview Widget (4x2)
                  Text(
                    '1. Today Overview (4×2)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ClayCard(
                    borderRadius: 28,
                    surfaceColor: p.claySurface,
                    accentColor: p.schedule,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'DOTARO · ${snap.dateLabel}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: p.schedule),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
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
                        const SizedBox(height: 12),
                        if (snap.todayRows.isEmpty)
                          const Text('Nothing today. Tap to add.')
                        else
                          ...snap.todayRows.take(4).map(
                                (row) => Padding(
                                  padding: const EdgeInsets.only(bottom: 7),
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
                                            decoration: row.done
                                                ? TextDecoration.lineThrough
                                                : null,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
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
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 2. Countdown Widget (2x2)
                  Text(
                    '2. Deadline Countdown (2×2)',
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
                    '3. Routine Checklist (4×2)',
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

                  // 4. Fuel Carafe & Caffeine Widget (Interactive iOS 17+)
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
                    '5. Fitness & Run Pulse',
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
                    '7. Vault D-Day & Daily Budget',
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
                    'Dynamic Island (All Notifications + 7 Live Modes)',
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
                          'Focus · Chained Rituals · Gym Rest · GPS Run · Auto-Sleep Check-In ("I\'m Awake / Yes") · Bill & Birthday Alerts ("Got It") · Pinned Schedules',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  ClayButton(
                    label: 'Sync All 8 Widgets Now',
                    icon: LucideIcons.refreshCw,
                    color: p.schedule,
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
                          const SnackBar(
                            content:
                                Text('Pushed latest v3.0 snapshot to all home widgets.'),
                          ),
                        );
                      }
                    },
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
