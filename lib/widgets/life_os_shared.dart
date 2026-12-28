import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/life_os_models.dart';
import '../screens/add_edit_sheet.dart';
import '../screens/item_detail_screen.dart';
import '../screens/settings_screen.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import 'clay_glass.dart';
import 'clay_motion.dart';
import 'liquid_bend_navbar.dart';

/// Shared boutique header for every World (`Plan`, `Focus`, `Life`, `Mind`, `Vault`)
/// with clean top-right Quick Add (`+`), Global Search (`🔍`), and Settings (`⚙️`),
/// plus crisp Porcelain Sub-Tab Pills respecting `Customize Your OS`.
class WorldStudioHeader extends StatelessWidget {
  const WorldStudioHeader({
    super.key,
    required this.controller,
    required this.world,
    required this.headline,
    required this.subtabs,
    required this.activeSubtab,
    required this.onSelectSubtab,
    this.trailingExtra,
  });

  final TempoController controller;
  final DotaroWorld world;
  final String headline;
  final List<String> subtabs;
  final String activeSubtab;
  final ValueChanged<String> onSelectSubtab;
  final Widget? trailingExtra;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final accent = Color(world.accentHex);
    final visibleTabs = subtabs
        .where((s) => controller.lifeOs.isSubtabVisible(world, s))
        .toList();
    final effectiveTabs = visibleTabs.isEmpty ? [subtabs.first] : visibleTabs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          iconForDotaroWorld(world),
                          size: 12,
                          color: accent,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${world.label.toUpperCase()} WORLD',
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: accent,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.1,
                                  ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ],
                ),
              ),
              if (trailingExtra != null) ...[
                trailingExtra!,
                const SizedBox(width: 6),
              ],
              _TopCircleAction(
                icon: LucideIcons.plus,
                tooltip: 'Quick Add Dot',
                onTap: () => AddEditItemSheet.show(
                  context,
                  controller: controller,
                  sourceColor: p.claySurface,
                  sourceRadius: 20,
                ),
              ),
              const SizedBox(width: 6),
              _TopCircleAction(
                icon: LucideIcons.search,
                tooltip: 'All Tools & Search',
                onTap: () => AllToolsBentoSheet.show(
                  context,
                  controller: controller,
                ),
              ),
              const SizedBox(width: 6),
              _TopCircleAction(
                icon: LucideIcons.settings,
                tooltip: 'Settings',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      body: AmbientMeshBackground(
                        livingSky: controller.lifeOs.prefs.livingSkyEnabled,
                        child: SafeArea(
                          child: Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                                child: Row(
                                  children: [
                                    ClayIconButton(
                                      icon: LucideIcons.arrowLeft,
                                      tooltip: 'Back',
                                      onPressed: () =>
                                          Navigator.of(context).pop(),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      'Settings',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge,
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: SettingsScreen(controller: controller),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (effectiveTabs.length > 1)
          SizedBox(
            height: 38,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              itemCount: effectiveTabs.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final tab = effectiveTabs[idx];
                final active = tab == activeSubtab;
                return GestureDetector(
                  onTap: () {
                    SoundHaptics.tap();
                    onSelectSubtab(tab);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: active ? p.textPrimary : p.claySurface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: active ? p.textPrimary : p.clayBorder,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        tab,
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: active
                                  ? (p.isDark
                                      ? const Color(0xFF14131C)
                                      : Colors.white)
                                  : p.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _TopCircleAction extends StatelessWidget {
  const _TopCircleAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () {
          SoundHaptics.tap();
          onTap();
        },
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: p.claySurface,
            shape: BoxShape.circle,
            border: Border.all(color: p.clayBorder),
          ),
          child: Icon(icon, size: 16, color: p.textPrimary),
        ),
      ),
    );
  }
}

/// Global Spotlight Search & Live Porcelain Bento Switcher for all 6 Worlds / 34 Tools.
class AllToolsBentoSheet extends StatefulWidget {
  const AllToolsBentoSheet({super.key, required this.controller});

  final TempoController controller;

  static Future<void> show(
    BuildContext context, {
    required TempoController controller,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AllToolsBentoSheet(controller: controller),
    );
  }

  @override
  State<AllToolsBentoSheet> createState() => _AllToolsBentoSheetState();
}

class _AllToolsBentoSheetState extends State<AllToolsBentoSheet> {
  final TextEditingController _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = widget.controller.lifeOs;
    final q = _query.text.trim().toLowerCase();

    final tiles = [
      (
        world: DotaroWorld.today,
        sub: 'Flow',
        title: 'Today Flow & Auto-Fit',
        stat: '${widget.controller.widgetSnapshot.doneCount}/${widget.controller.widgetSnapshot.totalCount} done · Replanner',
        icon: LucideIcons.sun,
        color: p.schedule,
        tags: 'today schedule auto-fit morning evening sunday review',
      ),
      (
        world: DotaroWorld.today,
        sub: 'Inbox',
        title: 'Brain Dump Inbox',
        stat: '${widget.controller.inboxItems.length} thoughts waiting',
        icon: LucideIcons.inbox,
        color: p.accent,
        tags: 'inbox capture voice dump',
      ),
      (
        world: DotaroWorld.plan,
        sub: 'Calendar',
        title: 'Calendar & Blueprints',
        stat: '${los.blueprints.length} full-day templates',
        icon: LucideIcons.calendarDays,
        color: p.schedule,
        tags: 'calendar day week month blueprints templates',
      ),
      (
        world: DotaroWorld.plan,
        sub: 'Matrix',
        title: 'Eisenhower Matrix',
        stat: '2×2 Priority Board',
        icon: LucideIcons.layoutGrid,
        color: p.deadline,
        tags: 'matrix priority urgent important kanban',
      ),
      (
        world: DotaroWorld.plan,
        sub: 'Goals',
        title: 'Goals, Wheel & D-Day',
        stat: '${los.goals.length} goals · ${los.pinnedCountdown?.title ?? 'Countdowns'}',
        icon: LucideIcons.compass,
        color: p.routine,
        tags: 'goals life balance wheel countdowns milestones',
      ),
      (
        world: DotaroWorld.focus,
        sub: 'Timer',
        title: 'Focus Dial & Sprint',
        stat: 'Pomodoro · Flowtime · Breath',
        icon: LucideIcons.target,
        color: p.warning,
        tags: 'pomodoro focus dial flowtime sprint',
      ),
      (
        world: DotaroWorld.focus,
        sub: 'Audio',
        title: 'Song Player & 24/7 Radio',
        stat: 'Ambient · Radio · YouTube · Spotify',
        icon: LucideIcons.music,
        color: p.schedule,
        tags: 'music song player audio radio spotify youtube soundcloud links ambient mixer lofi',
      ),
      (
        world: DotaroWorld.focus,
        sub: 'Rituals',
        title: 'Chained Ritual Player',
        stat: '${los.rituals.length} timed sequences',
        icon: LucideIcons.listChecks,
        color: p.routine,
        tags: 'ritual routinery morning wind-down steps dynamic island',
      ),
      (
        world: DotaroWorld.focus,
        sub: 'Study',
        title: 'Spaced Flashcards',
        stat: '${los.flashcards.where((f) => f.isDue()).length} cards due',
        icon: LucideIcons.bookOpen,
        color: p.warning,
        tags: 'study flashcards anki deck spaced repetition',
      ),
      (
        world: DotaroWorld.focus,
        sub: 'Desk',
        title: 'Obsidian Desk Clock',
        stat: 'StandBy full-screen clock',
        icon: LucideIcons.clock,
        color: p.textPrimary,
        tags: 'desk standby flip clock fullscreen',
      ),
      (
        world: DotaroWorld.life,
        sub: 'Fitness',
        title: 'Gym & GPS Morning Run',
        stat: '${los.weeklyWorkoutCount} sessions · ${los.weeklyRunKm.toStringAsFixed(1)} km',
        icon: LucideIcons.dumbbell,
        color: p.deadline,
        tags: 'gym workout splits sets pr strava gps run map route hiit',
      ),
      (
        world: DotaroWorld.life,
        sub: 'Fuel',
        title: 'Hydration, Caffeine & Protein',
        stat: '${los.todayHydrationMl}ml · ${los.todayProteinGrams}g protein',
        icon: LucideIcons.droplets,
        color: const Color(0xFF249BB3),
        tags: 'water hydration carafe coffee matcha caffeine protein calories',
      ),
      (
        world: DotaroWorld.life,
        sub: 'Rhythm',
        title: 'Routines & Clean Streaks',
        stat: '${los.cleanStreaks.length} clean streaks · Wrapped',
        icon: LucideIcons.flame,
        color: p.routine,
        tags: 'routines habits mastery streaks quit clean wrapped',
      ),
      (
        world: DotaroWorld.life,
        sub: 'Rest',
        title: 'Auto-Sleep, Trackers & Care',
        stat: los.activeIdleSession != null
            ? 'Live: ${los.activeIdleSession!.trackerName}'
            : '${los.customTrackers.length} custom trackers · ${los.sleepLogs.length} nights',
        icon: LucideIcons.moon,
        color: p.schedule,
        tags: 'sleep auto sleep wake dynamic island custom tracker nap reading wind-down vitamins creatine skincare supplements',
      ),
      (
        world: DotaroWorld.mind,
        sub: 'Journal',
        title: 'Mood Journal & Year Beads',
        stat: 'Today: ${los.todayJournal?.mood.label ?? 'Tap mood'}',
        icon: LucideIcons.sparkles,
        color: const Color(0xFF9B63E8),
        tags: 'mood journal diary year in beads insights pin lock',
      ),
      (
        world: DotaroWorld.mind,
        sub: 'Calm',
        title: 'Breathwork & Gratitude Jar',
        stat: '${los.gratitudeJar.length} happy memories',
        icon: LucideIcons.wind,
        color: p.routine,
        tags: 'breathe box 4-7-8 grounding worry dissolver gratitude jar',
      ),
      (
        world: DotaroWorld.mind,
        sub: 'Kiln',
        title: 'Kiln Ceramic Sanctuary',
        stat: '${los.clayDrops} Clay · ${los.unlockedKilnIds.length}/6 vessels',
        icon: LucideIcons.award,
        color: p.deadline,
        tags: 'kiln pottery vessels collectibles shelf clay drops rewards',
      ),
      (
        world: DotaroWorld.vault,
        sub: 'Notes',
        title: 'Porcelain Notes & Lists',
        stat: '${los.notes.length} notes saved',
        icon: LucideIcons.fileText,
        color: p.schedule,
        tags: 'notes checklist scratchpad groceries ideas',
      ),
      (
        world: DotaroWorld.vault,
        sub: 'Money',
        title: 'Expenses, Bill Deadlines & Jars',
        stat: '${los.prefs.currencySymbol}${los.todaySpend.toStringAsFixed(0)} today · ${los.unpaidBillsSorted.length} bills due',
        icon: LucideIcons.wallet,
        color: const Color(0xFF249BB3),
        tags: 'money expense expenses bills bill deadlines due date rent utilities budget spend savings jars subscriptions finance',
      ),
      (
        world: DotaroWorld.vault,
        sub: 'Shelf',
        title: 'Books, Media & Reading Timer',
        stat: '${los.shelfItems.length} items tracked',
        icon: LucideIcons.library,
        color: p.warning,
        tags: 'books reading timer movies anime watchlist places games',
      ),
      (
        world: DotaroWorld.vault,
        sub: 'Circle',
        title: 'Circle (Birthdays & Gifts)',
        stat: '${los.circlePeople.length} people remembered',
        icon: LucideIcons.heart,
        color: p.deadline,
        tags: 'circle friends family birthdays gifts',
      ),
      (
        world: DotaroWorld.vault,
        sub: 'Tools',
        title: 'Everyday Ceramic Toolbox',
        stat: 'Spinner · Bill Split · Clocks · Units',
        icon: LucideIcons.wrench,
        color: p.textSecondary,
        tags: 'tools decision spinner coin bill tip split world clock unit converter',
      ),
    ].where((t) {
      if (!los.isSubtabVisible(t.world, t.sub)) return false;
      if (q.isEmpty) return true;
      return '${t.title} ${t.stat} ${t.tags}'.toLowerCase().contains(q);
    }).toList();

    // Also search live user items & notes when typing!
    final matchedItems = q.length < 2
        ? const []
        : widget.controller.items
            .where((i) => !i.isDeleted && i.title.toLowerCase().contains(q))
            .take(4)
            .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      builder: (context, scrollCtrl) {
        return Container(
          decoration: BoxDecoration(
            color: p.canvasBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(color: p.clayBorder),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.textMuted.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Dotaro Life OS · All Spaces',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            'Jump anywhere in 1 tap across all 6 worlds',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    ClayIconButton(
                      icon: LucideIcons.x,
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: TextField(
                  controller: _query,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Search gym, gps run, water, flashcards, budget...',
                    prefixIcon: Icon(LucideIcons.search, size: 17),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  children: [
                    if (matchedItems.isNotEmpty) ...[
                      Text(
                        'MATCHING DOTS',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 8),
                      for (final item in matchedItems)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: ClayCard(
                            borderRadius: 18,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            onTap: () {
                              final nav = Navigator.of(context);
                              nav.pop();
                              nav.push(
                                MaterialPageRoute<void>(
                                  builder: (_) => ItemDetailScreen(
                                    controller: widget.controller,
                                    itemId: item.id,
                                  ),
                                ),
                              );
                            },
                            child: Row(
                              children: [
                                Icon(
                                  LucideIcons.circleDot,
                                  size: 14,
                                  color: p.colorForType(item.type.key),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                  ),
                                ),
                                Text(
                                  item.type.label,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                    ],
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: tiles.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 1.32,
                      ),
                      itemBuilder: (context, idx) {
                        final t = tiles[idx];
                        return ClayCard(
                          borderRadius: 22,
                          padding: const EdgeInsets.all(12),
                          onTap: () {
                            SoundHaptics.tap();
                            Navigator.of(context).pop();
                            los.navigateTo(t.world, subtab: t.sub);
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: t.color.withValues(alpha: 0.16),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(t.icon, size: 15, color: t.color),
                                  ),
                                  Text(
                                    t.world.label,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(color: p.textMuted),
                                  ),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontSize: 12.5),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    t.stat,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(fontSize: 10.5),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Optional 4-Digit Ceramic PIN Gate protecting private Journal & Money views.
class CeramicPinGate extends StatefulWidget {
  const CeramicPinGate({
    super.key,
    required this.title,
    required this.onUnlock,
  });

  final String title;
  final bool Function(String pin) onUnlock;

  @override
  State<CeramicPinGate> createState() => _CeramicPinGateState();
}

class _CeramicPinGateState extends State<CeramicPinGate> {
  String _entered = '';
  bool _error = false;

  void _tapDigit(String d) {
    if (_entered.length >= 4) return;
    SoundHaptics.tap();
    setState(() {
      _entered += d;
      _error = false;
    });
    if (_entered.length == 4) {
      final ok = widget.onUnlock(_entered);
      if (!ok) {
        setState(() {
          _error = true;
          _entered = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ClayCard(
          borderRadius: 28,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.lock, size: 28, color: p.schedule),
              const SizedBox(height: 10),
              Text(
                '${widget.title} Locked',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                _error
                    ? 'Incorrect PIN — try again'
                    : 'Enter your 4-digit Ceramic PIN',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: _error ? p.danger : p.textMuted,
                    ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  4,
                  (i) => Container(
                    width: 14,
                    height: 14,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: i < _entered.length ? p.schedule : p.clayWell,
                      shape: BoxShape.circle,
                      border: Border.all(color: p.clayBorder),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: 228,
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9', 'C', '0', '⌫'])
                      GestureDetector(
                        onTap: () {
                          if (d == 'C') {
                            setState(() => _entered = '');
                          } else if (d == '⌫') {
                            if (_entered.isNotEmpty) {
                              setState(() => _entered =
                                  _entered.substring(0, _entered.length - 1));
                            }
                          } else {
                            _tapDigit(d);
                          }
                        },
                        child: Container(
                          width: 64,
                          height: 48,
                          decoration: BoxDecoration(
                            color: p.clayWell,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: p.clayBorder),
                          ),
                          child: Center(
                            child: Text(
                              d,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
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
  }
}

/// Guided 5-Min Sunday Weekly Review Ritual (4 clean interactive steps!).
class SundayWeeklyReviewSheet extends StatefulWidget {
  const SundayWeeklyReviewSheet({super.key, required this.controller});

  final TempoController controller;

  static Future<void> show(
    BuildContext context, {
    required TempoController controller,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SundayWeeklyReviewSheet(controller: controller),
    );
  }

  @override
  State<SundayWeeklyReviewSheet> createState() =>
      _SundayWeeklyReviewSheetState();
}

class _SundayWeeklyReviewSheetState extends State<SundayWeeklyReviewSheet> {
  int _step = 0;
  final TextEditingController _intent1 = TextEditingController();
  final TextEditingController _intent2 = TextEditingController();
  final TextEditingController _intent3 = TextEditingController();

  @override
  void dispose() {
    _intent1.dispose();
    _intent2.dispose();
    _intent3.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = widget.controller.lifeOs;
    final scores = los.computeLifeBalanceScores(
      focusMinutesLast7d: widget.controller.focusMinutesLast7Days,
      routineRate: widget.controller.routineCompletionRateLast7Days,
    );

    return Container(
      margin: EdgeInsets.only(
        top: MediaQuery.sizeOf(context).height * 0.14,
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: p.canvasBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border.all(color: p.clayBorder),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.textMuted.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const ClaySculpture(
                  assetName: 'review_trophy.png',
                  fallbackIcon: LucideIcons.trophy,
                  fallbackColor: Color(0xFFEC6454),
                  size: 46,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SUNDAY WEEKLY REVIEW · STEP ${_step + 1}/4',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: p.deadline,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      Text(
                        switch (_step) {
                          0 => 'Celebrate Your Week',
                          1 => 'Clear Your Brain Dump',
                          2 => 'Life Balance Check-In',
                          _ => 'Top 3 Intentions Next Week',
                        },
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ],
                  ),
                ),
                ClayIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_step == 0) ...[
              ClayCard(
                borderRadius: 24,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your 7-Day Highlights',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _StatChip(
                          label:
                              '${widget.controller.lifetimeRoutineCompletions} routines',
                          color: p.routine,
                        ),
                        _StatChip(
                          label:
                              '${widget.controller.lifetimeFocusMinutes}m focus',
                          color: p.schedule,
                        ),
                        _StatChip(
                          label: '${los.weeklyWorkoutCount} workouts',
                          color: p.deadline,
                        ),
                        _StatChip(
                          label: '${los.weeklyRunKm.toStringAsFixed(1)} km run',
                          color: const Color(0xFF249BB3),
                        ),
                        _StatChip(
                          label: '${los.clayDrops} Clay Drops',
                          color: p.warning,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else if (_step == 1) ...[
              ClayCard(
                borderRadius: 24,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${widget.controller.inboxItems.length} undated thoughts in Inbox',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.controller.inboxItems.isEmpty
                          ? 'Your mind is clear — Inbox Zero achieved!'
                          : 'Triage loose thoughts into Today, Plan, or Notes so Monday feels calm.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (widget.controller.inboxItems.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      for (final item in widget.controller.inboxItems.take(4))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Icon(LucideIcons.circle, size: 10, color: p.accent),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  item.title,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ] else if (_step == 2) ...[
              ClayCard(
                borderRadius: 24,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '6-Pillar Life Balance',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    for (final pillar in LifePillar.values) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 112,
                              child: Text(
                                pillar.label,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  minHeight: 8,
                                  value: scores[pillar] ?? 0.5,
                                  backgroundColor: p.clayWell,
                                  color: Color(pillar.accentHex),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${((scores[pillar] ?? 0.5) * 100).round()}%',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ] else ...[
              ClayCard(
                borderRadius: 24,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pick up to 3 calm priorities for next week',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _intent1,
                      decoration: const InputDecoration(
                        hintText: '1. Main creative or work win...',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _intent2,
                      decoration: const InputDecoration(
                        hintText: '2. Fitness or body goal...',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _intent3,
                      decoration: const InputDecoration(
                        hintText: '3. Personal joy or relationship moment...',
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                if (_step > 0)
                  OutlinedButton(
                    onPressed: () => setState(() => _step--),
                    child: const Text('Back'),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: () async {
                    if (_step < 3) {
                      SoundHaptics.tap();
                      setState(() => _step++);
                    } else {
                      final intentions = [_intent1.text, _intent2.text, _intent3.text]
                          .where((s) => s.trim().isNotEmpty)
                          .toList();
                      for (final text in intentions) {
                        await widget.controller.captureInboxThought(text.trim());
                      }
                      await los.markWeeklyReviewDone();
                      SoundHaptics.celebrate();
                      if (context.mounted) {
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Weekly Review complete! +30 Clay Drops earned',
                            ),
                          ),
                        );
                      }
                    }
                  },
                  child: Text(_step < 3 ? 'Next Step' : 'Finish (+30 Clay)'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

/// Reusable confirmation dialog preventing accidental one-tap deletion of
/// notes, bills, goals, savings jars, subscriptions, contacts, and workouts.
Future<bool> confirmDotaroDelete(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = 'Delete',
}) async {
  final p = TempoPalette.of(context);
  final ok = await showDialog<bool>(
    context: context,
    useRootNavigator: false,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(
        message ?? 'This item will be permanently removed from this device.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: p.danger),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}
