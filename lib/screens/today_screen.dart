import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../domain/models.dart';
import '../domain/repeat_engine.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import '../widgets/item_card.dart';
import '../widgets/snooze_sheet.dart';
import 'add_edit_sheet.dart';
import 'evening_shutdown_sheet.dart';
import 'focus_screen.dart';
import 'inbox_triage_screen.dart';
import 'item_detail_screen.dart';
import 'routines_hub_screen.dart';

/// Editorial 3-Layer Warm Ceramic Today Screen:
/// 1. Airy Header (date + greeting + quiet porcelain progress pill)
/// 2. ONE Sculptural "Now" Stage (advances cleanly on Done; cross-morphs with Holiday Island)
/// 3. Breathable Rhythm List (Timeline, Scoped Deadlines + Overdue Triage, Daily Routines)
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.controller});

  final TempoController controller;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  late Timer _ticker;
  DateTime _now = DateTime.now();
  bool _showLaterDeadlines = false;
  bool _showEveningItems = false;
  bool _showRestingItems = false;
  bool _editingEnergy = false;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  Future<void> _handleDoneWithUndo(TempoItemModel item) async {
    final prevState = widget.controller.completionStateFor(item.id, _now);
    final prevStatus = item.status;
    await widget.controller.markItemDone(item, day: _now);
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Updated "${item.title}"'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            if (item.type == ItemType.routine || item.repeatRule.isRepeating) {
              if (prevState == null) {
                await widget.controller
                    .setItemDoneExplicit(item, done: false, day: _now);
              } else if (prevState == CompletionState.done) {
                await widget.controller
                    .setItemDoneExplicit(item, done: true, day: _now);
              } else if (prevState == CompletionState.skipped) {
                await widget.controller.markRoutineSkipped(item, day: _now);
              }
            } else {
              await widget.controller.setItemDoneExplicit(
                item,
                done: prevStatus == ItemStatus.done,
                day: _now,
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _handleSnoozeWithUndo(TempoItemModel item,
      {DateTime? until}) async {
    if (until != null) {
      await widget.controller.snoozeItemUntil(item, until);
    } else {
      await widget.controller.snoozeItem(item, const Duration(minutes: 30));
    }
    if (!mounted) return;
    final label = until != null
        ? 'Snoozed "${item.title}" until ${DateFormat('EEE HH:mm').format(until)}'
        : 'Snoozed "${item.title}" for 30 min';
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(label),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => widget.controller.unsnoozeItem(item),
        ),
      ),
    );
  }

  Future<void> _openSmartSnooze(TempoItemModel item) async {
    final picked = await showSmartSnoozeSheet(context, item: item);
    if (picked != null && mounted) {
      await _handleSnoozeWithUndo(item, until: picked);
    }
  }

  Future<void> _handleShiftLate(Duration delta) async {
    final originals = await widget.controller
        .shiftRemainingSchedulesToday(delta, now: _now);
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    if (originals.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No remaining one-off schedules today to shift.'),
        ),
      );
      return;
    }
    SoundHaptics.tap();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Shifted ${originals.length} schedule${originals.length > 1 ? 's' : ''} +${delta.inMinutes}m',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => widget.controller.restoreItemsBatch(originals),
        ),
      ),
    );
  }

  void _openItemDetail(BuildContext cardCtx, TempoItemModel item) {
    final p = TempoPalette.of(cardCtx);
    ClayMorphRoute.pushFromContext<void>(
      originContext: cardCtx,
      sourceColor: p.claySurface,
      sourceRadius: 24,
      builder: (_) => ItemDetailScreen(
        controller: widget.controller,
        itemId: item.id,
      ),
    );
  }

  String _greeting() {
    final h = _now.hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _assetForType(String type) {
    switch (type) {
      case 'schedule':
        return 'clay_schedule.png';
      case 'deadline':
        return 'clay_deadline.png';
      case 'routine':
        return 'clay_routine.png';
      default:
        return 'clay_schedule.png';
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final p = TempoPalette.of(context);
    final settings = ctrl.settings;
    final todayOnly = RepeatEngine.dateOnly(_now);
    final sevenDaysOut = todayOnly.add(const Duration(days: 7));

    final schedulesToday = RepeatEngine.schedulesForDay(
      ctrl.items,
      _now,
      holidayMode: settings.holidayMode,
      holidayStart: settings.holidayStart,
      holidayEnd: settings.holidayEnd,
    );
    final clashingIds = RepeatEngine.clashingItemIds(schedulesToday);
    final clashes = RepeatEngine.detectClashes(schedulesToday);

    final allDeadlines = ctrl.items
        .where(
          (i) =>
              !i.isDeleted &&
              i.type == ItemType.deadline &&
              i.status != ItemStatus.archived &&
              i.dueAt != null,
        )
        .toList()
      ..sort((a, b) {
        if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
        return a.dueAt!.compareTo(b.dueAt!);
      });

    // Scoped Today Deadlines: overdue + due within 7 days + start-by active + done today
    final todayDeadlines = <TempoItemModel>[];
    final laterDeadlines = <TempoItemModel>[];
    for (final d in allDeadlines) {
      if (d.isDone) {
        if (RepeatEngine.dateOnly(d.updatedAt) == todayOnly) {
          todayDeadlines.add(d);
        }
        continue;
      }
      final dueSoon = !RepeatEngine.dateOnly(d.dueAt!).isAfter(sevenDaysOut);
      final startByActive =
          d.startByAt != null && !d.startByAt!.isAfter(_now);
      if (dueSoon || startByActive) {
        todayDeadlines.add(d);
      } else {
        laterDeadlines.add(d);
      }
    }

    final overdueCount = todayDeadlines
        .where((d) => !d.isDone && d.dueAt != null && d.dueAt!.isBefore(_now))
        .length;

    final routinesToday = ctrl.items
        .where(
          (i) =>
              !i.isDeleted &&
              i.type == ItemType.routine &&
              i.status == ItemStatus.active &&
              RepeatEngine.occursOn(
                i,
                _now,
                holidayMode: settings.holidayMode,
                holidayStart: settings.holidayStart,
                holidayEnd: settings.holidayEnd,
              ),
        )
        .toList();

    final snapshot = ctrl.widgetSnapshot;
    final todayKey = RepeatEngine.dateKey(_now);
    final todayEnergy = ctrl.energyFor(_now);
    final isGentleDay = todayEnergy == DailyEnergyLevel.gentle;
    final hasShutdownToday = settings.hasShutdownFor(todayKey);
    final inboxCount = ctrl.inboxItems.length;

    // Gentle Day folds low-priority active items into a zero-guilt "Resting for later" group
    final restingSchedules = <ScheduledOccurrence>[];
    final activeSchedules = <ScheduledOccurrence>[];
    for (final occ in schedulesToday) {
      final state = ctrl.completionStateFor(occ.item.id, _now);
      final done = occ.item.repeatRule.isRepeating
          ? state == CompletionState.done
          : occ.item.isDone;
      if (isGentleDay && !done && occ.item.priority == ItemPriority.low) {
        restingSchedules.add(occ);
      } else {
        activeSchedules.add(occ);
      }
    }

    final restingDeadlines = <TempoItemModel>[];
    final activeTodayDeadlines = <TempoItemModel>[];
    for (final d in todayDeadlines) {
      if (isGentleDay && !d.isDone && d.priority == ItemPriority.low) {
        restingDeadlines.add(d);
      } else {
        activeTodayDeadlines.add(d);
      }
    }

    // Things 3–style "This Evening" split (items scheduled/due today at >= 17:00)
    final daySchedules = <ScheduledOccurrence>[];
    final eveningSchedules = <ScheduledOccurrence>[];
    for (final occ in activeSchedules) {
      if (occ.start.hour >= 17) {
        eveningSchedules.add(occ);
      } else {
        daySchedules.add(occ);
      }
    }

    final dayDeadlines = <TempoItemModel>[];
    final eveningDeadlines = <TempoItemModel>[];
    for (final d in activeTodayDeadlines) {
      final isDueTodayEvening = d.dueAt != null &&
          !d.dueAt!.isBefore(_now) &&
          RepeatEngine.dateOnly(d.dueAt!) == todayOnly &&
          d.dueAt!.hour >= 17;
      if (isDueTodayEvening) {
        eveningDeadlines.add(d);
      } else {
        dayDeadlines.add(d);
      }
    }

    final dayRoutines = <TempoItemModel>[];
    final eveningRoutines = <TempoItemModel>[];
    for (final r in routinesToday) {
      if (r.startAt != null && r.startAt!.hour >= 17) {
        eveningRoutines.add(r);
      } else {
        dayRoutines.add(r);
      }
    }

    final eveningTotal =
        eveningSchedules.length + eveningDeadlines.length + eveningRoutines.length;
    final eveningExpanded = _now.hour >= 17 || _showEveningItems;
    final restingTotal = restingSchedules.length + restingDeadlines.length;

    final hasShiftableSchedules = schedulesToday.any(
      (occ) =>
          !occ.item.repeatRule.isRepeating &&
          occ.item.status == ItemStatus.active &&
          occ.start.isAfter(_now.subtract(const Duration(minutes: 10))),
    );

    final allEmpty = schedulesToday.isEmpty &&
        todayDeadlines.isEmpty &&
        laterDeadlines.isEmpty &&
        routinesToday.isEmpty;

    // Resolve the exact Next Up item computed by WidgetSyncService (skips completed schedules!)
    final nextUpItem = snapshot.nextUpItemId == null
        ? null
        : ctrl.items
            .where((i) => i.id == snapshot.nextUpItemId && !i.isDeleted)
            .firstOrNull;

    final heroColor = p.colorForType(snapshot.nextUpType);
    final heroCardFill = p.cardFillForType(snapshot.nextUpType);
    final allDone =
        snapshot.totalCount > 0 && snapshot.doneCount >= snapshot.totalCount;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 142),
      children: [
        // -------------------------------------------------------------------
        // LAYER 1: AIRY EDITORIAL HEADER
        // -------------------------------------------------------------------
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat('EEEE, d MMM').format(_now).toUpperCase(),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: p.textMuted,
                          letterSpacing: 1.15,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _greeting(),
                    style: Theme.of(context)
                        .textTheme
                        .displayLarge
                        ?.copyWith(fontSize: 30),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ClayCard(
              borderRadius: 20,
              surfaceColor: allDone ? p.routineCard : p.claySurface,
              accentColor: allDone ? p.routine : null,
              elevation: 0.7,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: allDone ? p.routine : p.sunshine,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  RollingClayCounter(
                    value: snapshot.doneCount,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: allDone ? p.routine : p.textPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  Text(
                    '/${snapshot.totalCount}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: p.textMuted,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),

        // First-Run Sample Workspace Helper Pill (1-tap "Start fresh" or dismiss!)
        if (settings.showSampleBanner && ctrl.items.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 9, 8, 9),
            decoration: BoxDecoration(
              color: p.claySurface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.clayBorder),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.sparkles, size: 15, color: p.schedule),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Exploring sample workspace',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: p.textPrimary,
                        ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: p.deadline,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () async {
                    await ctrl.clearSampleDataAndStartFresh();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Cleared sample items — fresh canvas ready.'),
                        ),
                      );
                    }
                  },
                  child: const Text('Start fresh'),
                ),
                IconButton(
                  tooltip: 'Dismiss',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => ctrl.dismissSampleBanner(),
                  icon: Icon(LucideIcons.x, size: 15, color: p.textMuted),
                ),
              ],
            ),
          ),
        ],

        // Zero-Guilt Daily Energy Check-In + Quiet Utility Pills (Inbox / Evening Wind-Down)
        const SizedBox(height: 14),
        if (todayEnergy == null || _editingEnergy)
          _EnergyCheckInBar(
            selected: todayEnergy,
            onSelect: (level) async {
              SoundHaptics.tap();
              await ctrl.setDailyEnergy(level, now: _now);
              if (mounted) setState(() => _editingEnergy = false);
            },
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ClayChip(
                label: todayEnergy.label,
                icon: _energyIcon(todayEnergy),
                selected: true,
                color: _energyColor(p, todayEnergy),
                onTap: () => setState(() => _editingEnergy = true),
              ),
              if (inboxCount > 0)
                Builder(
                  builder: (pillCtx) => ClayChip(
                    label: 'Inbox ($inboxCount)',
                    icon: LucideIcons.inbox,
                    selected: false,
                    color: p.accent,
                    onTap: () => InboxTriageScreen.open(
                      pillCtx,
                      controller: ctrl,
                    ),
                  ),
                ),
              Builder(
                builder: (pillCtx) => ClayChip(
                  label: hasShutdownToday ? 'Day closed' : 'Wind down',
                  icon: hasShutdownToday
                      ? LucideIcons.check
                      : LucideIcons.moon,
                  selected: hasShutdownToday,
                  color: hasShutdownToday ? p.routine : p.accentSecondary,
                  onTap: () => EveningShutdownScreen.open(
                    pillCtx,
                    controller: ctrl,
                  ),
                ),
              ),
            ],
          ),
        if ((todayEnergy == null || _editingEnergy) && inboxCount > 0) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Builder(
                builder: (pillCtx) => ClayChip(
                  label: 'Inbox ($inboxCount)',
                  icon: LucideIcons.inbox,
                  selected: false,
                  color: p.accent,
                  onTap: () => InboxTriageScreen.open(
                    pillCtx,
                    controller: ctrl,
                  ),
                ),
              ),
              Builder(
                builder: (pillCtx) => ClayChip(
                  label: hasShutdownToday ? 'Day closed' : 'Wind down',
                  icon: hasShutdownToday
                      ? LucideIcons.check
                      : LucideIcons.moon,
                  selected: hasShutdownToday,
                  color: hasShutdownToday ? p.routine : p.accentSecondary,
                  onTap: () => EveningShutdownScreen.open(
                    pillCtx,
                    controller: ctrl,
                  ),
                ),
              ),
            ],
          ),
        ],

        const SizedBox(height: 18),

        // -------------------------------------------------------------------
        // LAYER 2: ONE SCULPTURAL "NOW" MORPHING STAGE (OR HOLIDAY ISLAND)
        // -------------------------------------------------------------------
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 420),
          switchInCurve: Curves.easeInOutCubicEmphasized,
          switchOutCurve: Curves.easeInOutCubic,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1.0).animate(anim),
              child: child,
            ),
          ),
          child: settings.holidayMode
              ? _HolidayStageCard(
                  key: const ValueKey('holiday-stage'),
                  start: settings.holidayStart,
                  end: settings.holidayEnd,
                  onResume: () => ctrl.updateSettings(
                    settings.copyWith(holidayMode: false),
                  ),
                )
              : GlassSurface(
                  key: ValueKey(
                    'now-stage-${snapshot.nextUpItemId}-${snapshot.nextUpTitle}',
                  ),
                  strong: true,
                  tint: heroCardFill,
                  borderRadius: 30,
                  padding: const EdgeInsets.fromLTRB(20, 20, 18, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: heroColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      nextUpItem == null
                                          ? 'ALL CLEAR'
                                          : 'NEXT UP · ${snapshot.nextUpType.toUpperCase()}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: heroColor,
                                            letterSpacing: 1.0,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  snapshot.nextUpTitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium
                                      ?.copyWith(
                                        fontSize: 23,
                                        height: 1.18,
                                      ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  snapshot.nextUpSubtitle,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(color: p.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Static sculpted organic ceramic halo (zero idle GPU battery drain!)
                          SizedBox(
                            width: 92,
                            height: 92,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                OrganicClayContour(
                                  color: heroColor.withValues(
                                    alpha: p.isDark ? 0.35 : 0.24,
                                  ),
                                  size: 92,
                                  active: false,
                                ),
                                ClaySculpture(
                                  assetName: _assetForType(snapshot.nextUpType),
                                  fallbackIcon:
                                      TypeBadge.iconFor(snapshot.nextUpType),
                                  fallbackColor: heroColor,
                                  size: 74,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (nextUpItem != null) ...[
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Builder(
                                builder: (btnCtx) => ClayButton(
                                  label: 'Focus',
                                  icon: LucideIcons.play,
                                  color: heroColor,
                                  compact: true,
                                  onPressed: () {
                                    ctrl.startFocusFor(nextUpItem);
                                    ClayMorphRoute.pushFromContext<void>(
                                      originContext: btnCtx,
                                      sourceColor: heroColor,
                                      sourceRadius: 18,
                                      builder: (_) => FocusScreen(
                                        controller: ctrl,
                                        linkedItem: nextUpItem,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            ClayButton(
                              label: 'Done',
                              icon: LucideIcons.check,
                              color: p.claySurfaceElevated,
                              textColor: p.textPrimary,
                              compact: true,
                              onPressed: () {
                                SoundHaptics.checkDone();
                                _handleDoneWithUndo(nextUpItem);
                              },
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
        ),

        // Quiet inline overlap whisper (only when a real clash exists)
        if (clashes.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: p.deadlineSoft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.triangleAlert, color: p.danger, size: 16),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '${clashes.length} overlap today · '
                    '${clashes.first.first.item.title} & ${clashes.first.second.item.title}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: p.danger,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // -------------------------------------------------------------------
        // LAYER 3: BREATHABLE RHYTHM LIST
        // -------------------------------------------------------------------
        if (allEmpty) ...[
          const SizedBox(height: 28),
          ClayCard(
            borderRadius: 30,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: Column(
              children: [
                const ClaySculpture(
                  assetName: 'empty_today.png',
                  fallbackIcon: LucideIcons.sun,
                  fallbackColor: Color(0xFFDFAB42),
                  size: 148,
                ),
                const SizedBox(height: 16),
                Text(
                  'Nothing today. Add your first item.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  'Tap + whenever you’re ready to capture a schedule, deadline, or routine.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                Builder(
                  builder: (btnCtx) => ClayButton(
                    label: 'Add First Item',
                    icon: LucideIcons.plus,
                    color: p.deadline,
                    compact: true,
                    onPressed: () => AddEditItemSheet.show(
                      btnCtx,
                      controller: ctrl,
                      sourceColor: p.deadline,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          if (daySchedules.isNotEmpty) ...[
            _EditorialSectionHeader(
              title: 'Today’s Timeline',
              count: daySchedules.length,
              accent: p.schedule,
              trailingWidget: hasShiftableSchedules
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _QuickShiftChip(
                          label: '+15m',
                          color: p.warning,
                          onTap: () =>
                              _handleShiftLate(const Duration(minutes: 15)),
                        ),
                        const SizedBox(width: 6),
                        _QuickShiftChip(
                          label: '+30m',
                          color: p.deadline,
                          onTap: () =>
                              _handleShiftLate(const Duration(minutes: 30)),
                        ),
                      ],
                    )
                  : null,
            ),
            ...daySchedules.map((occ) {
              final state = ctrl.completionStateFor(occ.item.id, _now);
              final done = occ.item.repeatRule.isRepeating
                  ? state == CompletionState.done
                  : occ.item.isDone;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TempoItemCard(
                  item: occ.item,
                  isDone: done,
                  hasClash: clashingIds.contains(occ.item.id),
                  now: _now,
                  showTypeInSubtitle: false,
                  onToggleDone: () => _handleDoneWithUndo(occ.item),
                  onSnooze: () => _handleSnoozeWithUndo(occ.item),
                  onLongPress: () => _openSmartSnooze(occ.item),
                  onTapWithContext: (ctx) => _openItemDetail(ctx, occ.item),
                ),
              );
            }),
          ],

          if (dayDeadlines.isNotEmpty || laterDeadlines.isNotEmpty) ...[
            _EditorialSectionHeader(
              title: 'Deadlines',
              count: dayDeadlines.where((d) => !d.isDone).length,
              accent: p.deadline,
              trailingLabel: overdueCount > 0 ? 'Move overdue' : null,
              onTrailingTapWithContext: overdueCount > 0
                  ? (_) async {
                      final tomorrow =
                          todayOnly.add(const Duration(days: 1, hours: 18));
                      final moved =
                          await ctrl.rescheduleOverdueDeadlines(tomorrow);
                      if (context.mounted && moved > 0) {
                        SoundHaptics.tap();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Rescheduled $moved overdue deadline${moved > 1 ? 's' : ''} to tomorrow.',
                            ),
                          ),
                        );
                      }
                    }
                  : null,
            ),
            ...dayDeadlines.map((d) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TempoItemCard(
                  item: d,
                  isDone: d.isDone,
                  now: _now,
                  showTypeInSubtitle: false,
                  onToggleDone: () => _handleDoneWithUndo(d),
                  onSnooze: () => _handleSnoozeWithUndo(d),
                  onLongPress: () => _openSmartSnooze(d),
                  onTapWithContext: (ctx) => _openItemDetail(ctx, d),
                ),
              );
            }),
            if (laterDeadlines.isNotEmpty) ...[
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () =>
                    setState(() => _showLaterDeadlines = !_showLaterDeadlines),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      Icon(
                        _showLaterDeadlines
                            ? LucideIcons.chevronUp
                            : LucideIcons.chevronDown,
                        size: 15,
                        color: p.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Upcoming later (${laterDeadlines.length})',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeInOutCubicEmphasized,
                child: _showLaterDeadlines
                    ? Column(
                        children: laterDeadlines
                            .map(
                              (d) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: TempoItemCard(
                                  item: d,
                                  isDone: d.isDone,
                                  now: _now,
                                  showTypeInSubtitle: false,
                                  onToggleDone: () => _handleDoneWithUndo(d),
                                  onSnooze: () => _handleSnoozeWithUndo(d),
                                  onLongPress: () => _openSmartSnooze(d),
                                  onTapWithContext: (ctx) =>
                                      _openItemDetail(ctx, d),
                                ),
                              ),
                            )
                            .toList(),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],

          if (dayRoutines.isNotEmpty) ...[
            _EditorialSectionHeader(
              title: 'Daily Routines',
              count: dayRoutines.length,
              accent: p.routine,
              trailingLabel: 'Heatmap',
              onTrailingTapWithContext: (btnCtx) {
                ClayMorphRoute.pushFromContext<void>(
                  originContext: btnCtx,
                  sourceColor: p.routineCard,
                  sourceRadius: 16,
                  builder: (_) => RoutinesHubScreen(controller: ctrl),
                );
              },
            ),
            ...dayRoutines.map((r) {
              final state = ctrl.completionStateFor(r.id, _now);
              final streak = ctrl.streakFor(r, today: _now);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TempoItemCard(
                  item: r,
                  isDone: state == CompletionState.done,
                  isSkipped: state == CompletionState.skipped,
                  streak: streak,
                  now: _now,
                  showTypeInSubtitle: false,
                  onToggleDone: () => _handleDoneWithUndo(r),
                  onSnooze: () => _handleSnoozeWithUndo(r),
                  onLongPress: () => _openSmartSnooze(r),
                  onSkipRoutine: () => ctrl.markRoutineSkipped(r, day: _now),
                  onStartStepTimer: r.routineSteps.isNotEmpty
                      ? () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => RoutineStepTimerScreen(
                                controller: ctrl,
                                routine: r,
                              ),
                            ),
                          )
                      : null,
                  onTapWithContext: (ctx) => _openItemDetail(ctx, r),
                ),
              );
            }),
          ],

          // Things 3–style "This Evening" section (tucked calmly until 17:00)
          if (eveningTotal > 0) ...[
            const SizedBox(height: 14),
            ClayCard(
              borderRadius: 22,
              elevation: 0.55,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              onTap: _now.hour < 17
                  ? () => setState(() => _showEveningItems = !_showEveningItems)
                  : null,
              child: Row(
                children: [
                  Icon(LucideIcons.moon, size: 16, color: p.accent),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'This Evening ($eveningTotal)',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (_now.hour < 17)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          eveningExpanded ? 'Hide' : 'After 17:00',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          eveningExpanded
                              ? LucideIcons.chevronUp
                              : LucideIcons.chevronDown,
                          size: 16,
                          color: p.textMuted,
                        ),
                      ],
                    ),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeInOutCubicEmphasized,
              child: eveningExpanded
                  ? Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Column(
                        children: [
                          ...eveningSchedules.map((occ) {
                            final state =
                                ctrl.completionStateFor(occ.item.id, _now);
                            final done = occ.item.repeatRule.isRepeating
                                ? state == CompletionState.done
                                : occ.item.isDone;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: TempoItemCard(
                                item: occ.item,
                                isDone: done,
                                hasClash: clashingIds.contains(occ.item.id),
                                now: _now,
                                onToggleDone: () =>
                                    _handleDoneWithUndo(occ.item),
                                onSnooze: () => _handleSnoozeWithUndo(occ.item),
                                onLongPress: () => _openSmartSnooze(occ.item),
                                onTapWithContext: (ctx) =>
                                    _openItemDetail(ctx, occ.item),
                              ),
                            );
                          }),
                          ...eveningDeadlines.map(
                            (d) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: TempoItemCard(
                                item: d,
                                isDone: d.isDone,
                                now: _now,
                                onToggleDone: () => _handleDoneWithUndo(d),
                                onSnooze: () => _handleSnoozeWithUndo(d),
                                onLongPress: () => _openSmartSnooze(d),
                                onTapWithContext: (ctx) =>
                                    _openItemDetail(ctx, d),
                              ),
                            ),
                          ),
                          ...eveningRoutines.map((r) {
                            final state = ctrl.completionStateFor(r.id, _now);
                            final streak = ctrl.streakFor(r, today: _now);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: TempoItemCard(
                                item: r,
                                isDone: state == CompletionState.done,
                                isSkipped: state == CompletionState.skipped,
                                streak: streak,
                                now: _now,
                                onToggleDone: () => _handleDoneWithUndo(r),
                                onSnooze: () => _handleSnoozeWithUndo(r),
                                onLongPress: () => _openSmartSnooze(r),
                                onSkipRoutine: () =>
                                    ctrl.markRoutineSkipped(r, day: _now),
                                onTapWithContext: (ctx) =>
                                    _openItemDetail(ctx, r),
                              ),
                            );
                          }),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],

          // Gentle Day folded low-priority items (zero-guilt pacing)
          if (isGentleDay && restingTotal > 0) ...[
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () =>
                  setState(() => _showRestingItems = !_showRestingItems),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    Icon(LucideIcons.feather, size: 15, color: p.routine),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Resting for Gentle Day ($restingTotal low-priority)',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: p.routine,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    Icon(
                      _showRestingItems
                          ? LucideIcons.chevronUp
                          : LucideIcons.chevronDown,
                      size: 16,
                      color: p.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeInOutCubicEmphasized,
              child: _showRestingItems
                  ? Column(
                      children: [
                        ...restingSchedules.map(
                          (occ) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: TempoItemCard(
                              item: occ.item,
                              isDone: occ.item.isDone,
                              now: _now,
                              onToggleDone: () => _handleDoneWithUndo(occ.item),
                              onSnooze: () => _handleSnoozeWithUndo(occ.item),
                              onLongPress: () => _openSmartSnooze(occ.item),
                              onTapWithContext: (ctx) =>
                                  _openItemDetail(ctx, occ.item),
                            ),
                          ),
                        ),
                        ...restingDeadlines.map(
                          (d) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: TempoItemCard(
                              item: d,
                              isDone: d.isDone,
                              now: _now,
                              onToggleDone: () => _handleDoneWithUndo(d),
                              onSnooze: () => _handleSnoozeWithUndo(d),
                              onLongPress: () => _openSmartSnooze(d),
                              onTapWithContext: (ctx) =>
                                  _openItemDetail(ctx, d),
                            ),
                          ),
                        ),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
          ],

          // Quiet Evening Shutdown Closing Invitation
          const SizedBox(height: 18),
          Builder(
            builder: (cardCtx) => ClayCard(
              borderRadius: 24,
              elevation: 0.6,
              surfaceColor:
                  hasShutdownToday ? p.routineCard : p.claySurface,
              accentColor: hasShutdownToday ? p.routine : p.accentSecondary,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              onTap: () => EveningShutdownScreen.open(
                cardCtx,
                controller: ctrl,
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: (hasShutdownToday ? p.routine : p.accentSecondary)
                          .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      hasShutdownToday
                          ? LucideIcons.checkCircle2
                          : LucideIcons.moon,
                      size: 19,
                      color:
                          hasShutdownToday ? p.routine : p.accentSecondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasShutdownToday
                              ? 'Today peacefully closed'
                              : 'Evening Shutdown Ritual',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hasShutdownToday
                              ? 'Rest easy — tap anytime to review tomorrow.'
                              : 'Celebrate wins & tuck leftovers neatly into tomorrow.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(LucideIcons.chevronRight, size: 17, color: p.textMuted),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _HolidayStageCard extends StatelessWidget {
  const _HolidayStageCard({
    super.key,
    required this.onResume,
    this.start,
    this.end,
  });

  final VoidCallback onResume;
  final DateTime? start;
  final DateTime? end;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final rangeLabel = (start != null && end != null)
        ? '${DateFormat('d MMM').format(start!)} – ${DateFormat('d MMM').format(end!)} · streaks safely protected.'
        : 'Repeating schedules paused and streaks safely protected.';

    return GlassSurface(
      strong: true,
      tint: p.sunshineCard,
      borderRadius: 30,
      padding: const EdgeInsets.fromLTRB(20, 20, 18, 20),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'HOLIDAY MODE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: p.warning,
                        letterSpacing: 1.1,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Resting gently',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  rangeLabel,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 14),
                ClayButton(
                  label: 'Resume Rhythm',
                  color: p.warning,
                  compact: true,
                  onPressed: onResume,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const ClaySculpture(
            assetName: 'holiday_island.png',
            fallbackIcon: LucideIcons.palmtree,
            fallbackColor: Color(0xFFDFAB42),
            size: 86,
          ),
        ],
      ),
    );
  }
}

class _EditorialSectionHeader extends StatelessWidget {
  const _EditorialSectionHeader({
    required this.title,
    required this.count,
    required this.accent,
    this.trailingLabel,
    this.onTrailingTapWithContext,
    this.trailingWidget,
  });

  final String title;
  final int count;
  final Color accent;
  final String? trailingLabel;
  final void Function(BuildContext ctx)? onTrailingTapWithContext;
  final Widget? trailingWidget;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
          ),
          const SizedBox(width: 9),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(width: 8),
          Text(
            '$count',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: p.textMuted,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const Spacer(),
          if (trailingWidget != null)
            trailingWidget!
          else if (trailingLabel != null && onTrailingTapWithContext != null)
            Builder(
              builder: (btnCtx) => TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(44, 44),
                ),
                onPressed: () => onTrailingTapWithContext!(btnCtx),
                child: Text(trailingLabel!),
              ),
            ),
        ],
      ),
    );
  }
}

IconData _energyIcon(DailyEnergyLevel level) => switch (level) {
      DailyEnergyLevel.high => LucideIcons.zap,
      DailyEnergyLevel.steady => LucideIcons.sun,
      DailyEnergyLevel.gentle => LucideIcons.feather,
    };

Color _energyColor(TempoPalette p, DailyEnergyLevel level) => switch (level) {
      DailyEnergyLevel.high => p.deadline,
      DailyEnergyLevel.steady => p.schedule,
      DailyEnergyLevel.gentle => p.routine,
    };

class _EnergyCheckInBar extends StatelessWidget {
  const _EnergyCheckInBar({
    required this.selected,
    required this.onSelect,
  });

  final DailyEnergyLevel? selected;
  final ValueChanged<DailyEnergyLevel> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return ClayCard(
      borderRadius: 22,
      elevation: 0.55,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'HOW IS YOUR ENERGY TODAY?',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: p.textMuted,
                  letterSpacing: 0.9,
                ),
          ),
          const SizedBox(height: 9),
          Row(
            children: DailyEnergyLevel.values.map((level) {
              final active = selected == level;
              final color = _energyColor(p, level);
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: level == DailyEnergyLevel.values.last ? 0 : 7,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(15),
                    onTap: () => onSelect(level),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: active ? color : p.clayWell,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _energyIcon(level),
                            size: 14,
                            color: active ? Colors.white : color,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              level.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: active
                                        ? Colors.white
                                        : p.textPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _QuickShiftChip extends StatelessWidget {
  const _QuickShiftChip({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 34, minWidth: 44),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
        ),
      ),
    );
  }
}
