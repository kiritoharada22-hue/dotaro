import 'dart:async';
import 'dart:math' as math;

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
import 'morning_plan_screen.dart';
import 'routines_hub_screen.dart';

/// Boutique Editorial Satin-Porcelain Today Screen (Zero Card Soup!):
/// 1. Airy Swiss-Japanese Header (bold Outfit date + 3 minimal top-right orbs:
///    Inbox, Plan/Wind-Down, & live circular Progress Ring)
/// 2. ONE Sculptural Focal Artifact — The **Dotaro Day Ribbon Stage**:
///    a live translucent silk-glass thread connecting today's 3D ceramic beads
///    directly echoing the Dotaro brand icon, paired with today's Next Up dot,
///    Obsidian Focus pill, Done orb, and a whisper-clean Energy + Capacity bar
/// 3. Seamless Grouped Satin-Porcelain Lists (`PorcelainGroupedList`) separated
///    by 0.7px inset hairlines — zero stacked-boxes clutter!
class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    required this.controller,
    this.embeddedInShell = false,
  });

  final TempoController controller;
  final bool embeddedInShell;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  late Timer _ticker;
  DateTime _now = DateTime.now();
  bool _showLaterDeadlines = false;
  bool _showEveningItems = false;
  bool _showRestingItems = false;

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
    final isRecurringDeadline =
        item.type == ItemType.deadline && item.repeatRule.isRepeating;
    final undo = await widget.controller.toggleItemDoneWithUndo(item, day: _now);
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isRecurringDeadline
              ? 'Completed "${item.title}" · advanced to next cycle'
              : 'Updated "${item.title}"',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            undo();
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

  Future<void> _cycleEnergy(DailyEnergyLevel? current) async {
    SoundHaptics.tap();
    final next = switch (current) {
      null => DailyEnergyLevel.high,
      DailyEnergyLevel.high => DailyEnergyLevel.steady,
      DailyEnergyLevel.steady => DailyEnergyLevel.gentle,
      DailyEnergyLevel.gentle => DailyEnergyLevel.high,
    };
    await widget.controller.setDailyEnergy(next, now: _now);
  }

  String _greeting() {
    final h = _now.hour;
    if (h < 12) return 'Morning';
    if (h < 17) return 'Afternoon';
    return 'Evening';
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

    final todayDeadlines = <TempoItemModel>[];
    final laterDeadlines = <TempoItemModel>[];
    final todayDateKey = RepeatEngine.dateKey(_now);
    final doneTodayIds = <String>{
      for (final c in ctrl.completions)
        if (c.state == CompletionState.done && c.dateKey == todayDateKey)
          c.itemId,
    };
    final recordedCompletionIds = <String>{
      for (final c in ctrl.completions) c.itemId,
    };
    for (final d in allDeadlines) {
      if (d.isDone) {
        final completedToday = doneTodayIds.contains(d.id) ||
            (!recordedCompletionIds.contains(d.id) &&
                RepeatEngine.dateOnly(d.updatedAt) == todayOnly);
        if (completedToday) {
          todayDeadlines.add(d);
        }
        continue;
      }
      final dueSoon = !RepeatEngine.dateOnly(d.dueAt!).isAfter(sevenDaysOut);
      final startByActive = d.startByAt != null && !d.startByAt!.isAfter(_now);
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
    final hasMorningPlanToday = settings.hasMorningPlanFor(todayKey);
    final scheduledMinsToday = ctrl.scheduledMinutesForDay(_now);
    final capacityMins = settings.dailyCapacityMinutes;
    final capacityRatio =
        capacityMins == 0 ? 0.0 : (scheduledMinsToday / capacityMins);
    final inboxCount = ctrl.inboxItems.length;

    // Gentle Day folds low-priority active items cleanly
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

    // "This Evening" split (>= 17:00)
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

    final nextUpItem = snapshot.nextUpItemId == null
        ? null
        : ctrl.items
            .where((i) => i.id == snapshot.nextUpItemId && !i.isDeleted)
            .firstOrNull;

    final heroColor = p.colorForType(snapshot.nextUpType);
    final allDone =
        snapshot.totalCount > 0 && snapshot.doneCount >= snapshot.totalCount;

    // Build live 3D beads for the Signature Dotaro Ribbon Stage
    final ribbonBeads = <_DayBeadSpec>[];
    for (final occ in schedulesToday) {
      final done = occ.item.repeatRule.isRepeating
          ? ctrl.completionStateFor(occ.item.id, _now) == CompletionState.done
          : occ.item.isDone;
      ribbonBeads.add(
        _DayBeadSpec(
          color: p.schedule,
          done: done,
          isFocal: occ.item.id == snapshot.nextUpItemId,
        ),
      );
    }
    for (final d in todayDeadlines.take(3)) {
      ribbonBeads.add(
        _DayBeadSpec(
          color: p.deadline,
          done: d.isDone,
          isFocal: d.id == snapshot.nextUpItemId,
        ),
      );
    }
    for (final r in routinesToday.take(3)) {
      final done = ctrl.completionStateFor(r.id, _now) == CompletionState.done;
      ribbonBeads.add(
        _DayBeadSpec(
          color: p.routine,
          done: done,
          isFocal: r.id == snapshot.nextUpItemId,
        ),
      );
    }
    final displayBeads = ribbonBeads.take(7).toList();

    final schedHours = scheduledMinsToday / 60.0;
    final schedStr = schedHours == schedHours.roundToDouble()
        ? '${schedHours.round()}h'
        : '${schedHours.toStringAsFixed(1)}h';

    return ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        widget.embeddedInShell ? 4 : 12,
        20,
        136,
      ),
      children: [
        if (!widget.embeddedInShell) ...[
          // -------------------------------------------------------------------
          // 1. CRISP SWISS-JAPANESE EDITORIAL HEADER (Zero Stacked Banners!)
          // -------------------------------------------------------------------
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      DateFormat('EEEE · d MMM').format(_now),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: p.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _greeting(),
                      style: Theme.of(context).textTheme.displayLarge,
                    ),
                  ],
                ),
              ),
              // Minimalist top-right studio action orbs
              Builder(
                builder: (inboxCtx) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ClayIconButton(
                      icon: LucideIcons.inbox,
                      tooltip: 'Brain Dump Inbox ($inboxCount)',
                      size: 40,
                      onPressed: () => InboxTriageScreen.open(
                        inboxCtx,
                        controller: ctrl,
                      ),
                    ),
                    if (inboxCount > 0)
                      Positioned(
                        right: -2,
                        top: -2,
                        child: Container(
                          width: 16,
                          height: 16,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: p.deadline,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '$inboxCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Builder(
                builder: (ritualCtx) => ClayIconButton(
                  icon: !hasMorningPlanToday
                      ? LucideIcons.sunrise
                      : (hasShutdownToday
                          ? LucideIcons.check
                          : LucideIcons.moon),
                  tooltip: !hasMorningPlanToday
                      ? 'Morning Plan'
                      : 'Evening Shutdown',
                  size: 40,
                  iconColor: !hasMorningPlanToday
                      ? p.sunshine
                      : (hasShutdownToday ? p.routine : p.accent),
                  onPressed: () {
                    if (!hasMorningPlanToday) {
                      MorningPlanScreen.open(ritualCtx, controller: ctrl);
                    } else {
                      EveningShutdownScreen.open(ritualCtx, controller: ctrl);
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              // Live tactile progress ring pill
              _ProgressRingBadge(
                done: snapshot.doneCount,
                total: snapshot.totalCount,
                color: allDone ? p.routine : p.schedule,
              ),
            ],
          ),
          const SizedBox(height: 20),
        ] else ...[
          // Compact v3.0 ritual & progress strip (zero duplicate date header!)
          Row(
            children: [
              Text(
                _greeting(),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Spacer(),
              Builder(
                builder: (ritualCtx) => ClayIconButton(
                  icon: !hasMorningPlanToday
                      ? LucideIcons.sunrise
                      : (hasShutdownToday
                          ? LucideIcons.check
                          : LucideIcons.moon),
                  tooltip: !hasMorningPlanToday
                      ? 'Morning Plan'
                      : 'Evening Shutdown',
                  size: 36,
                  iconColor: !hasMorningPlanToday
                      ? p.sunshine
                      : (hasShutdownToday ? p.routine : p.accent),
                  onPressed: () {
                    if (!hasMorningPlanToday) {
                      MorningPlanScreen.open(ritualCtx, controller: ctrl);
                    } else {
                      EveningShutdownScreen.open(ritualCtx, controller: ctrl);
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              _ProgressRingBadge(
                done: snapshot.doneCount,
                total: snapshot.totalCount,
                color: allDone ? p.routine : p.schedule,
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],

        // -------------------------------------------------------------------
        // 2. ONE SIGNATURE FOCAL ARTIFACT: THE DOTARO DAY RIBBON STAGE
        //    (Directly echoes the luminous 3-bead ceramic logo!)
        // -------------------------------------------------------------------
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          switchInCurve: Curves.easeInOutCubicEmphasized,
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
                    'ribbon-stage-${snapshot.nextUpItemId}-${snapshot.nextUpTitle}',
                  ),
                  strong: true,
                  borderRadius: 32,
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Signature Flowing 3D Ceramic Bead Thread
                      if (displayBeads.isNotEmpty) ...[
                        SizedBox(
                          height: 44,
                          width: double.infinity,
                          child: CustomPaint(
                            painter: _DotaroDayRibbonPainter(
                              beads: displayBeads,
                              palette: p,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Crisp Next Up Focal Typography (no ALL-CAPS clutter!)
                      Row(
                        children: [
                          DotaroBead(
                            color: heroColor,
                            size: 10,
                            glow: nextUpItem != null,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            nextUpItem == null
                                ? 'All clear today'
                                : 'Next · ${snapshot.nextUpType[0].toUpperCase()}${snapshot.nextUpType.substring(1)}',
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: heroColor,
                                      fontWeight: FontWeight.w700,
                                    ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              nextUpItem == null
                                  ? 'Calm slate'
                                  : snapshot.nextUpSubtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: p.textSecondary,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        snapshot.nextUpTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .displaySmall
                            ?.copyWith(fontSize: 25, height: 1.14),
                      ),
                      if (nextUpItem == null &&
                          snapshot.nextUpSubtitle.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          snapshot.nextUpSubtitle,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: p.textSecondary,
                              ),
                        ),
                      ],

                      if (nextUpItem != null) ...[
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Builder(
                                builder: (btnCtx) => ClayButton(
                                  label: 'Focus Now',
                                  icon: LucideIcons.play,
                                  // Crisp Obsidian button in Light Mode / luminous coral in Dark!
                                  color: p.isDark ? heroColor : p.textPrimary,
                                  textColor: Colors.white,
                                  compact: true,
                                  expanded: true,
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
                              color: p.clayWell,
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

                      // Whisper-clean hairline footer: Energy + Capacity in ONE calm row
                      const SizedBox(height: 16),
                      Divider(
                        height: 1,
                        thickness: 0.7,
                        color: p.clayBorder.withValues(alpha: 0.65),
                      ),
                      const SizedBox(height: 11),
                      Row(
                        children: [
                          Flexible(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => _cycleEnergy(todayEnergy),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 3,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      todayEnergy == null
                                          ? LucideIcons.sparkles
                                          : _energyIcon(todayEnergy),
                                      size: 13.5,
                                      color: todayEnergy == null
                                          ? p.textMuted
                                          : _energyColor(p, todayEnergy),
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        todayEnergy?.label ?? 'Set pace',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: p.textPrimary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Builder(
                                builder: (capCtx) {
                                  final capColor = capacityRatio > 1.0
                                      ? p.danger
                                      : (capacityRatio >= 0.85
                                          ? p.warning
                                          : p.routine);
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => MorningPlanScreen.open(
                                      capCtx,
                                      controller: ctrl,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 3,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 7,
                                            height: 7,
                                            decoration: BoxDecoration(
                                              color: capColor,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              '$schedStr / ${capacityMins ~/ 60}h load',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: p.textSecondary,
                                                    fontFeatures: const [
                                                      FontFeature
                                                          .tabularFigures(),
                                                    ],
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
        ),

        // Whisper-quiet inline clash notice (only when schedules genuinely overlap)
        if (clashes.isNotEmpty) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                Icon(LucideIcons.triangleAlert, color: p.danger, size: 14),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Overlap · ${clashes.first.first.item.title} & ${clashes.first.second.item.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
        // 3. SEAMLESS GROUPED SATIN-PORCELAIN RHYTHM LISTS (ZERO CARD SOUP!)
        // -------------------------------------------------------------------
        if (allEmpty) ...[
          const SizedBox(height: 28),
          GlassSurface(
            borderRadius: 30,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
            child: Column(
              children: [
                const ClaySculpture(
                  assetName: 'empty_today.png',
                  fallbackIcon: LucideIcons.sun,
                  fallbackColor: Color(0xFFE6B04A),
                  size: 124,
                ),
                const SizedBox(height: 16),
                Text(
                  'A clear porcelain slate',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  'Tap + whenever you’re ready to place your first dot.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                Builder(
                  builder: (btnCtx) => ClayButton(
                    label: 'Place First Dot',
                    icon: LucideIcons.plus,
                    color: p.textPrimary,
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
              title: 'Timeline',
              count: daySchedules.length,
              trailingWidget: hasShiftableSchedules
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _QuietActionText(
                          label: '+15m',
                          color: p.warning,
                          onTap: () =>
                              _handleShiftLate(const Duration(minutes: 15)),
                        ),
                        const SizedBox(width: 4),
                        _QuietActionText(
                          label: '+30m',
                          color: p.deadline,
                          onTap: () =>
                              _handleShiftLate(const Duration(minutes: 30)),
                        ),
                      ],
                    )
                  : null,
            ),
            PorcelainGroupedList(
              children: daySchedules.map((occ) {
                final state = ctrl.completionStateFor(occ.item.id, _now);
                final done = occ.item.repeatRule.isRepeating
                    ? state == CompletionState.done
                    : occ.item.isDone;
                return TempoItemCard(
                  grouped: true,
                  item: occ.item,
                  isDone: done,
                  hasClash: clashingIds.contains(occ.item.id),
                  now: _now,
                  showTypeInSubtitle: false,
                  onToggleDone: () => _handleDoneWithUndo(occ.item),
                  onSnooze: () => _handleSnoozeWithUndo(occ.item),
                  onLongPress: () => _openSmartSnooze(occ.item),
                  onTapWithContext: (ctx) => _openItemDetail(ctx, occ.item),
                );
              }).toList(),
            ),
          ],

          if (dayDeadlines.isNotEmpty || laterDeadlines.isNotEmpty) ...[
            _EditorialSectionHeader(
              title: 'Deadlines',
              count: dayDeadlines.where((d) => !d.isDone).length,
              trailingLabel: overdueCount > 0 ? 'Move overdue' : null,
              trailingColor: p.deadline,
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
            if (dayDeadlines.isNotEmpty)
              PorcelainGroupedList(
                children: dayDeadlines
                    .map(
                      (d) => TempoItemCard(
                        grouped: true,
                        item: d,
                        isDone: d.isDone,
                        now: _now,
                        showTypeInSubtitle: false,
                        onToggleDone: () => _handleDoneWithUndo(d),
                        onSnooze: () => _handleSnoozeWithUndo(d),
                        onLongPress: () => _openSmartSnooze(d),
                        onTapWithContext: (ctx) => _openItemDetail(ctx, d),
                      ),
                    )
                    .toList(),
              ),
            if (laterDeadlines.isNotEmpty) ...[
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () =>
                    setState(() => _showLaterDeadlines = !_showLaterDeadlines),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 10, 6, 4),
                  child: Row(
                    children: [
                      Icon(
                        _showLaterDeadlines
                            ? LucideIcons.chevronUp
                            : LucideIcons.chevronDown,
                        size: 14,
                        color: p.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Later (${laterDeadlines.length})',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeInOutCubicEmphasized,
                child: _showLaterDeadlines
                    ? Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: PorcelainGroupedList(
                          children: laterDeadlines
                              .map(
                                (d) => TempoItemCard(
                                  grouped: true,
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
                              )
                              .toList(),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],

          if (dayRoutines.isNotEmpty) ...[
            _EditorialSectionHeader(
              title: 'Routines',
              count: dayRoutines.length,
              trailingLabel: 'Heatmap',
              trailingColor: p.routine,
              onTrailingTapWithContext: (btnCtx) {
                ClayMorphRoute.pushFromContext<void>(
                  originContext: btnCtx,
                  sourceColor: p.routineCard,
                  sourceRadius: 16,
                  builder: (_) => RoutinesHubScreen(controller: ctrl),
                );
              },
            ),
            PorcelainGroupedList(
              children: dayRoutines.map((r) {
                final state = ctrl.completionStateFor(r.id, _now);
                final streak = ctrl.streakFor(r, today: _now);
                return TempoItemCard(
                  grouped: true,
                  item: r,
                  isDone: state == CompletionState.done,
                  isSkipped: state == CompletionState.skipped,
                  streak: streak,
                  now: _now,
                  showTypeInSubtitle: false,
                  routineProgress: r.isQuantityRoutine
                      ? ctrl.routineProgressFor(r.id, _now)
                      : 0,
                  onStepProgress: r.isQuantityRoutine
                      ? (delta) => ctrl.stepRoutineProgress(r, delta, day: _now)
                      : null,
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
                );
              }).toList(),
            ),
          ],

          // Quiet "This Evening" section
          if (eveningTotal > 0) ...[
            _EditorialSectionHeader(
              title: 'This Evening',
              count: eveningTotal,
              trailingLabel: _now.hour < 17
                  ? (eveningExpanded ? 'Hide' : 'Show')
                  : null,
              trailingColor: p.accent,
              onTrailingTapWithContext: _now.hour < 17
                  ? (_) =>
                      setState(() => _showEveningItems = !_showEveningItems)
                  : null,
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeInOutCubicEmphasized,
              child: eveningExpanded
                  ? PorcelainGroupedList(
                      children: [
                        ...eveningSchedules.map((occ) {
                          final state =
                              ctrl.completionStateFor(occ.item.id, _now);
                          final done = occ.item.repeatRule.isRepeating
                              ? state == CompletionState.done
                              : occ.item.isDone;
                          return TempoItemCard(
                            grouped: true,
                            item: occ.item,
                            isDone: done,
                            hasClash: clashingIds.contains(occ.item.id),
                            now: _now,
                            showTypeInSubtitle: false,
                            onToggleDone: () => _handleDoneWithUndo(occ.item),
                            onSnooze: () => _handleSnoozeWithUndo(occ.item),
                            onLongPress: () => _openSmartSnooze(occ.item),
                            onTapWithContext: (ctx) =>
                                _openItemDetail(ctx, occ.item),
                          );
                        }),
                        ...eveningDeadlines.map(
                          (d) => TempoItemCard(
                            grouped: true,
                            item: d,
                            isDone: d.isDone,
                            now: _now,
                            showTypeInSubtitle: false,
                            onToggleDone: () => _handleDoneWithUndo(d),
                            onSnooze: () => _handleSnoozeWithUndo(d),
                            onLongPress: () => _openSmartSnooze(d),
                            onTapWithContext: (ctx) => _openItemDetail(ctx, d),
                          ),
                        ),
                        ...eveningRoutines.map((r) {
                          final state = ctrl.completionStateFor(r.id, _now);
                          final streak = ctrl.streakFor(r, today: _now);
                          return TempoItemCard(
                            grouped: true,
                            item: r,
                            isDone: state == CompletionState.done,
                            isSkipped: state == CompletionState.skipped,
                            streak: streak,
                            now: _now,
                            showTypeInSubtitle: false,
                            routineProgress: r.isQuantityRoutine
                                ? ctrl.routineProgressFor(r.id, _now)
                                : 0,
                            onStepProgress: r.isQuantityRoutine
                                ? (delta) => ctrl.stepRoutineProgress(
                                      r,
                                      delta,
                                      day: _now,
                                    )
                                : null,
                            onToggleDone: () => _handleDoneWithUndo(r),
                            onSnooze: () => _handleSnoozeWithUndo(r),
                            onLongPress: () => _openSmartSnooze(r),
                            onSkipRoutine: () =>
                                ctrl.markRoutineSkipped(r, day: _now),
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
                          );
                        }),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
          ],

          // Gentle Day folded low-priority items
          if (isGentleDay && restingTotal > 0) ...[
            const SizedBox(height: 14),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () =>
                  setState(() => _showRestingItems = !_showRestingItems),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Row(
                  children: [
                    Icon(LucideIcons.feather, size: 14, color: p.routine),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Resting for Gentle Day ($restingTotal)',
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
                      size: 15,
                      color: p.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeInOutCubicEmphasized,
              child: _showRestingItems
                  ? PorcelainGroupedList(
                      children: [
                        ...restingSchedules.map((occ) {
                          final state =
                              ctrl.completionStateFor(occ.item.id, _now);
                          final done = occ.item.repeatRule.isRepeating
                              ? state == CompletionState.done
                              : occ.item.isDone;
                          return TempoItemCard(
                            grouped: true,
                            item: occ.item,
                            isDone: done,
                            now: _now,
                            showTypeInSubtitle: false,
                            onToggleDone: () => _handleDoneWithUndo(occ.item),
                            onSnooze: () => _handleSnoozeWithUndo(occ.item),
                            onLongPress: () => _openSmartSnooze(occ.item),
                            onTapWithContext: (ctx) =>
                                _openItemDetail(ctx, occ.item),
                          );
                        }),
                        ...restingDeadlines.map(
                          (d) => TempoItemCard(
                            grouped: true,
                            item: d,
                            isDone: d.isDone,
                            now: _now,
                            showTypeInSubtitle: false,
                            onToggleDone: () => _handleDoneWithUndo(d),
                            onSnooze: () => _handleSnoozeWithUndo(d),
                            onLongPress: () => _openSmartSnooze(d),
                            onTapWithContext: (ctx) => _openItemDetail(ctx, d),
                          ),
                        ),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
          ],

          // Quiet Editorial Footer Actions (Wind Down + Sample Dismiss — Zero Card Clutter!)
          const SizedBox(height: 20),
          Row(
            children: [
              Builder(
                builder: (shutCtx) => InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => EveningShutdownScreen.open(
                    shutCtx,
                    controller: ctrl,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          hasShutdownToday
                              ? LucideIcons.check
                              : LucideIcons.moon,
                          size: 14,
                          color: hasShutdownToday ? p.routine : p.textMuted,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          hasShutdownToday
                              ? 'Day closed'
                              : 'Close your day',
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: hasShutdownToday
                                        ? p.routine
                                        : p.textSecondary,
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Live compact circular porcelain progress ring in the Today header.
class _ProgressRingBadge extends StatelessWidget {
  const _ProgressRingBadge({
    required this.done,
    required this.total,
    required this.color,
  });

  final int done;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final ratio = total == 0 ? 1.0 : (done / total).clamp(0.0, 1.0);
    return SizedBox(
      width: 42,
      height: 42,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size.square(42),
            painter: _MiniRingPainter(
              progress: ratio,
              color: color,
              track: p.clayWell,
            ),
          ),
          Text(
            '$done/$total',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: p.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
        ],
      ),
    );
  }
}

class _MiniRingPainter extends CustomPainter {
  _MiniRingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 3;
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.04, 1.0),
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniRingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}

class _DayBeadSpec {
  const _DayBeadSpec({
    required this.color,
    required this.done,
    required this.isFocal,
  });

  final Color color;
  final bool done;
  final bool isFocal;
}

/// Signature Dotaro Flowing Ribbon — draws a luminous translucent glass ribbon
/// weaving across today's 3D ceramic beads, directly echoing the Dotaro icon.
class _DotaroDayRibbonPainter extends CustomPainter {
  _DotaroDayRibbonPainter({
    required this.beads,
    required this.palette,
  });

  final List<_DayBeadSpec> beads;
  final TempoPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    if (beads.isEmpty) return;
    final count = beads.length;
    final padX = 18.0;
    final usableW = (size.width - padX * 2).clamp(40.0, 1000.0);
    final step = count == 1 ? 0.0 : usableW / (count - 1);

    final pts = <Offset>[];
    for (var i = 0; i < count; i++) {
      final x = count == 1 ? size.width / 2 : padX + i * step;
      final y = size.height / 2 + math.sin(i * 1.15) * 8.5;
      pts.add(Offset(x, y));
    }

    if (pts.length > 1) {
      final ribbon = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 0; i < pts.length - 1; i++) {
        final p0 = pts[i];
        final p1 = pts[i + 1];
        final midX = (p0.dx + p1.dx) / 2;
        ribbon.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
      }
      canvas.drawPath(
        ribbon,
        Paint()
          ..color = palette.schedule.withValues(alpha: palette.isDark ? 0.25 : 0.16)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.0
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawPath(
        ribbon,
        Paint()
          ..color = Colors.white.withValues(alpha: palette.isDark ? 0.14 : 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round,
      );
    }

    for (var i = 0; i < count; i++) {
      final b = beads[i];
      final pt = pts[i];
      final r = b.isFocal ? 9.5 : (b.done ? 6.0 : 7.0);
      final c = b.done
          ? Color.lerp(b.color, palette.clayWell, 0.55)!
          : b.color;

      if (b.isFocal) {
        canvas.drawCircle(
          pt,
          r + 4.5,
          Paint()
            ..color = b.color.withValues(alpha: palette.isDark ? 0.28 : 0.18),
        );
      }

      canvas.drawCircle(
        pt.translate(0, 2.5),
        r,
        Paint()
          ..color = c.withValues(alpha: palette.isDark ? 0.35 : 0.22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );

      canvas.drawCircle(
        pt,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.4),
            radius: 0.95,
            colors: [
              Color.lerp(c, Colors.white, palette.isDark ? 0.24 : 0.44)!,
              c,
              Color.lerp(c, Colors.black, palette.isDark ? 0.30 : 0.16)!,
            ],
          ).createShader(Rect.fromCircle(center: pt, radius: r)),
      );

      // Signature obsidian charcoal arc above the active focal bead (from Dotaro's logo!)
      if (b.isFocal) {
        canvas.drawArc(
          Rect.fromCircle(center: pt, radius: r + 3.5),
          -math.pi * 0.75,
          math.pi * 0.50,
          false,
          Paint()
            ..color = palette.textPrimary.withValues(alpha: 0.85)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotaroDayRibbonPainter old) {
    if (old.palette.isDark != palette.isDark ||
        old.palette.schedule != palette.schedule ||
        old.beads.length != beads.length) {
      return true;
    }
    for (var i = 0; i < beads.length; i++) {
      if (old.beads[i].color != beads[i].color ||
          old.beads[i].done != beads[i].done ||
          old.beads[i].isFocal != beads[i].isFocal) {
        return true;
      }
    }
    return false;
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
        ? '${DateFormat('d MMM').format(start!)} – ${DateFormat('d MMM').format(end!)} · streaks protected.'
        : 'Repeating schedules paused · streaks protected.';

    return GlassSurface(
      strong: true,
      tint: p.sunshineCard,
      borderRadius: 32,
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Holiday Mode',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: p.warning,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Resting gently',
                  style: Theme.of(context).textTheme.displaySmall,
                ),
                const SizedBox(height: 4),
                Text(rangeLabel, style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 14),
                ClayButton(
                  label: 'Resume Rhythm',
                  color: p.textPrimary,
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
            fallbackColor: Color(0xFFE6B04A),
            size: 76,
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
    this.trailingLabel,
    this.trailingColor,
    this.onTrailingTapWithContext,
    this.trailingWidget,
  });

  final String title;
  final int count;
  final String? trailingLabel;
  final Color? trailingColor;
  final void Function(BuildContext ctx)? onTrailingTapWithContext;
  final Widget? trailingWidget;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 22, 4, 8),
      child: Row(
        children: [
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontSize: 16.5,
                  ),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            '$count',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: p.textMuted,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(width: 8),
          if (trailingWidget != null)
            Flexible(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: trailingWidget!,
                ),
              ),
            )
          else if (trailingLabel != null && onTrailingTapWithContext != null)
            Flexible(
              child: Align(
                alignment: Alignment.centerRight,
                child: Builder(
                  builder: (btnCtx) => InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => onTrailingTapWithContext!(btnCtx),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 6,
                      ),
                      child: Text(
                        trailingLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: trailingColor ?? p.schedule,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _QuietActionText extends StatelessWidget {
  const _QuietActionText({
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
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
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
