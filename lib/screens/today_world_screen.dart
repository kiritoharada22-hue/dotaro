import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/life_os_models.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/life_os_shared.dart';
import 'inbox_triage_screen.dart';
import 'today_screen.dart';

/// World 1 — TODAY (`Flow` · `Inbox`)
/// Layers Dotaro v3.0's toggleable Live Glance Strip (1-tap deep links into
/// Fuel, Goals, Kiln, Money), Smart Auto-Fit Replanner (+ Undo), and Guided
/// Sunday Weekly Review seamlessly over Today's Flow & Brain Dump Inbox.
class TodayWorldScreen extends StatelessWidget {
  const TodayWorldScreen({super.key, required this.controller});

  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final los = controller.lifeOs;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, los]),
      builder: (context, _) {
        final sub = los.activeSubtabFor(DotaroWorld.today);
        final active = sub == 'Inbox' ? 'Inbox' : 'Flow';
        final dateHeading = DateFormat('EEEE, d MMM').format(DateTime.now());

        return Column(
          children: [
            WorldStudioHeader(
              controller: controller,
              world: DotaroWorld.today,
              headline: dateHeading,
              subtabs: const ['Flow', 'Inbox'],
              activeSubtab: active,
              onSelectSubtab: (s) => los.setSubtab(DotaroWorld.today, s),
            ),
            if (active == 'Flow') ...[
              if (los.prefs.showGlanceStrip) _TodayGlanceStrip(controller: controller),
              _TodayQuickRitualBar(controller: controller),
              Expanded(
                child: TodayScreen(
                  controller: controller,
                  embeddedInShell: true,
                ),
              ),
            ] else
              Expanded(
                child: InboxTriageScreen(
                  controller: controller,
                  embeddedInShell: true,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _TodayGlanceStrip extends StatelessWidget {
  const _TodayGlanceStrip({required this.controller});
  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = controller.lifeOs;
    final waterPct = (los.todayHydrationProgress * 100).round();
    final cd = los.pinnedCountdown;
    final cur = los.prefs.currencySymbol;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Row(
        children: [
          Expanded(
            child: _GlanceMiniTile(
              eyebrow: 'WATER',
              value: '$waterPct%',
              sub: '${los.todayHydrationMl}ml',
              color: const Color(0xFF249BB3),
              onTap: () => los.navigateTo(DotaroWorld.life, subtab: 'Fuel'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _GlanceMiniTile(
              eyebrow: cd != null
                  ? cd.title.split(' ').first.toUpperCase()
                  : 'D-DAY',
              value: cd != null ? '${cd.daysRemaining()}d' : 'Add',
              sub: cd != null ? 'Countdown' : 'Goal',
              color: p.deadline,
              onTap: () => los.navigateTo(DotaroWorld.plan, subtab: 'Goals'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _GlanceMiniTile(
              eyebrow: 'CLAY',
              value: '${los.clayDrops}',
              sub: los.todayJournal?.mood.label ?? 'Mood',
              color: const Color(0xFF9B63E8),
              onTap: () => los.navigateTo(DotaroWorld.mind, subtab: 'Kiln'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _GlanceMiniTile(
              eyebrow: los.dueSoonBillsCount > 0 ? 'BILLS' : 'SPEND',
              value: '$cur${los.todaySpend.toStringAsFixed(0)}',
              sub: los.dueSoonBillsCount > 0
                  ? '${los.dueSoonBillsCount} due soon'
                  : '/ $cur${los.prefs.dailyBudget.toStringAsFixed(0)}',
              color: los.dueSoonBillsCount > 0 ? p.deadline : p.routine,
              onTap: () => los.navigateTo(DotaroWorld.vault, subtab: 'Money'),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlanceMiniTile extends StatelessWidget {
  const _GlanceMiniTile({
    required this.eyebrow,
    required this.value,
    required this.sub,
    required this.color,
    required this.onTap,
  });

  final String eyebrow;
  final String value;
  final String sub;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ClayCard(
      borderRadius: 18,
      elevation: 0.55,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      onTap: () {
        SoundHaptics.tap();
        onTap();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            eyebrow,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 9.5,
                ),
          ),
        ],
      ),
    );
  }
}

class _TodayQuickRitualBar extends StatelessWidget {
  const _TodayQuickRitualBar({required this.controller});
  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
      child: Row(
        children: [
          Expanded(
            child: ClayCard(
              borderRadius: 16,
              elevation: 0.4,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              onTap: () async {
                SoundHaptics.tap();
                final originals = await controller.autoFitTodaySchedules();
                if (!context.mounted) return;
                if (originals.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Your timeline is already clean — no late one-off blocks to reflow!',
                      ),
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Auto-Fit cleanly placed ${originals.length} late block(s) into free gaps',
                      ),
                      action: SnackBarAction(
                        label: 'Undo',
                        onPressed: () => controller.restoreItemsBatch(originals),
                      ),
                    ),
                  );
                }
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(LucideIcons.sparkles, size: 13, color: p.schedule),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Auto-Fit Day',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: p.schedule,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ClayCard(
              borderRadius: 16,
              elevation: 0.4,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              onTap: () => SundayWeeklyReviewSheet.show(
                context,
                controller: controller,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(LucideIcons.trophy, size: 13, color: p.deadline),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Weekly Review',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: p.deadline,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
