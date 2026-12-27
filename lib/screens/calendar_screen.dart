import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../domain/models.dart';
import '../domain/repeat_engine.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import '../widgets/item_card.dart';
import '../widgets/precision_time_sheet.dart';
import '../widgets/proportional_timeline.dart';
import '../widgets/snooze_sheet.dart';
import 'add_edit_sheet.dart';
import 'item_detail_screen.dart';

enum _CalendarMode { day, week, month }

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({
    super.key,
    required this.controller,
    this.embeddedInShell = false,
  });

  final TempoController controller;
  final bool embeddedInShell;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  _CalendarMode _mode = _CalendarMode.week;
  DateTime _selectedDay = RepeatEngine.dateOnly(DateTime.now());
  Timer? _nowTicker;

  @override
  void initState() {
    super.initState();
    _nowTicker = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted && _mode == _CalendarMode.day) setState(() {});
    });
  }

  @override
  void dispose() {
    _nowTicker?.cancel();
    super.dispose();
  }

  void _shift(int delta) {
    setState(() {
      switch (_mode) {
        case _CalendarMode.day:
          _selectedDay = _selectedDay.add(Duration(days: delta));
        case _CalendarMode.week:
          _selectedDay = _selectedDay.add(Duration(days: delta * 7));
        case _CalendarMode.month:
          _selectedDay =
              DateTime(_selectedDay.year, _selectedDay.month + delta, 1);
      }
    });
  }

  DateTime _mondayOf(DateTime d) =>
      RepeatEngine.dateOnly(d).subtract(Duration(days: d.weekday - 1));

  List<TempoItemModel> _itemsForDay(DateTime day) {
    final s = widget.controller.settings;
    return widget.controller.items
        .where(
          (item) => RepeatEngine.occursOn(
            item,
            day,
            holidayMode: s.holidayMode,
            holidayStart: s.holidayStart,
            holidayEnd: s.holidayEnd,
          ),
        )
        .toList();
  }

  Future<void> _handleDoneWithUndo(TempoItemModel item) async {
    final ctrl = widget.controller;
    final isRecurringDeadline =
        item.type == ItemType.deadline && item.repeatRule.isRepeating;
    final undo = await ctrl.toggleItemDoneWithUndo(item, day: _selectedDay);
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
    final ctrl = widget.controller;
    if (until != null) {
      await ctrl.snoozeItemUntil(item, until);
    } else {
      await ctrl.snoozeItem(item, const Duration(minutes: 30));
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Snoozed "${item.title}"'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => ctrl.unsnoozeItem(item),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final p = TempoPalette.of(context);
    final s = ctrl.settings;
    final today = RepeatEngine.dateOnly(DateTime.now());

    final daySchedules = RepeatEngine.schedulesForDay(
      ctrl.items,
      _selectedDay,
      holidayMode: s.holidayMode,
      holidayStart: s.holidayStart,
      holidayEnd: s.holidayEnd,
    );
    final clashIds = RepeatEngine.clashingItemIds(daySchedules);
    final dayClashes = RepeatEngine.detectClashes(daySchedules);
    final dayItems = _itemsForDay(_selectedDay);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        widget.embeddedInShell ? 4 : 14,
        20,
        136,
      ),
      children: [
        if (!widget.embeddedInShell) ...[
          // Editorial Header
          Row(
            children: [
              Expanded(
                child: Text(
                  'Calendar',
                  style: Theme.of(context).textTheme.displaySmall,
                ),
              ),
              ClayChip(
                label: s.holidayMode ? 'Holiday On' : 'Holiday',
                icon: LucideIcons.palmtree,
                selected: s.holidayMode,
                color: p.warning,
                onTap: () => ctrl.updateSettings(
                  s.copyWith(holidayMode: !s.holidayMode),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],

        // Gliding Clay-Taffy Segment Switcher + Copy Week
        Row(
          children: [
            Expanded(
              child: ClayMorphSegmentBar(
                labels: const ['Day', 'Week', 'Month'],
                selectedIndex: _mode.index,
                activeColor: p.schedule,
                onSelected: (idx) =>
                    setState(() => _mode = _CalendarMode.values[idx]),
              ),
            ),
            const SizedBox(width: 10),
            ClayChip(
              label: 'Copy Wk',
              icon: LucideIcons.copy,
              selected: false,
              color: p.accent,
              onTap: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  useRootNavigator: false,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Copy this week to next week?'),
                    content: const Text(
                      'Clones all active one-off schedules from this week into next week (repeating schedules already repeat automatically).',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Copy Week'),
                      ),
                    ],
                  ),
                );
                if (confirmed != true) return;
                final createdIds = await ctrl.copyWeekToNextWithIds(_selectedDay);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).clearSnackBars();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      createdIds.isEmpty
                          ? 'No one-off schedules in this week to copy (repeating events auto-repeat).'
                          : 'Copied ${createdIds.length} schedule${createdIds.length > 1 ? 's' : ''} to next week.',
                    ),
                    action: createdIds.isEmpty
                        ? null
                        : SnackBarAction(
                            label: 'Undo',
                            onPressed: () async {
                              for (final id in createdIds) {
                                await ctrl.deleteItem(id);
                              }
                            },
                          ),
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Warm Ceramic Date Navigation Capsule
        ClayCard(
          borderRadius: 24,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            children: [
              ClayIconButton(
                icon: LucideIcons.chevronLeft,
                tooltip: 'Previous',
                size: 40,
                color: p.clayWell,
                iconColor: p.textPrimary,
                onPressed: () => _shift(-1),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _mode == _CalendarMode.month
                          ? DateFormat('MMMM yyyy').format(_selectedDay)
                          : DateFormat('EEE, d MMM yyyy').format(_selectedDay),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (_selectedDay != today)
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: p.schedule,
                          minimumSize: const Size(0, 22),
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => setState(() => _selectedDay = today),
                        child: const Text('Return to Today'),
                      ),
                  ],
                ),
              ),
              ClayIconButton(
                icon: LucideIcons.chevronRight,
                tooltip: 'Next',
                size: 40,
                color: p.clayWell,
                iconColor: p.textPrimary,
                onPressed: () => _shift(1),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          switchInCurve: Curves.easeOutCubic,
          child: KeyedSubtree(
            key: ValueKey(_mode),
            child: _mode == _CalendarMode.week
                ? _buildWeekStrip(context, p)
                : _mode == _CalendarMode.month
                    ? _buildMonthGrid(context, p)
                    : _buildDayTimeline(context, p, daySchedules, clashIds),
          ),
        ),

        if (dayClashes.isNotEmpty) ...[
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
                    'Overlap on ${DateFormat('EEE d MMM').format(_selectedDay)} · '
                    '${dayClashes.first.first.item.title} & ${dayClashes.first.second.item.title}',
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

        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Text(
                DateFormat('EEEE, d MMM').format(_selectedDay),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Builder(
              builder: (btnCtx) => ClayChip(
                label: 'Add',
                icon: LucideIcons.plus,
                selected: false,
                color: p.schedule,
                onTap: () => AddEditItemSheet.show(
                  btnCtx,
                  controller: ctrl,
                  initialDate: _selectedDay,
                  sourceColor: p.schedule,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (dayItems.isEmpty)
          GlassSurface(
            borderRadius: 24,
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                s.holidayMode
                    ? 'Holiday Mode active — an open, restful day.'
                    : 'Nothing planned for this date.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          )
        else
          PorcelainGroupedList(
            children: dayItems.map((item) {
              final comp = ctrl.completionStateFor(item.id, _selectedDay);
              final done =
                  item.type == ItemType.routine || item.repeatRule.isRepeating
                      ? comp == CompletionState.done
                      : item.isDone;
              return TempoItemCard(
                grouped: true,
                item: item,
                isDone: done,
                isSkipped: comp == CompletionState.skipped,
                hasClash: clashIds.contains(item.id),
                streak: item.type == ItemType.routine
                    ? ctrl.streakFor(item, today: _selectedDay)
                    : null,
                routineProgress: item.isQuantityRoutine
                    ? ctrl.routineProgressFor(item.id, _selectedDay)
                    : 0,
                onStepProgress: item.isQuantityRoutine
                    ? (delta) => ctrl.stepRoutineProgress(
                          item,
                          delta,
                          day: _selectedDay,
                        )
                    : null,
                onToggleDone: () => _handleDoneWithUndo(item),
                onSnooze: () => _handleSnoozeWithUndo(item),
                onLongPress: () async {
                  final picked =
                      await showSmartSnoozeSheet(context, item: item);
                  if (picked != null) {
                    await _handleSnoozeWithUndo(item, until: picked);
                  }
                },
                onTapWithContext: (cardCtx) {
                  ClayMorphRoute.pushFromContext<void>(
                    originContext: cardCtx,
                    sourceColor: p.claySurface,
                    sourceRadius: 24,
                    builder: (_) => ItemDetailScreen(
                      controller: ctrl,
                      itemId: item.id,
                    ),
                  );
                },
              );
            }).toList(),
          ),
      ],
    );
  }

  DateTime? _cachedWeekMonday;
  int _cachedWeekItemsIdentity = -1;
  bool _cachedWeekHoliday = false;
  List<({Set<ItemType> types, bool hasClash})>? _cachedWeekMeta;

  List<({Set<ItemType> types, bool hasClash})> _weekMetaFor(DateTime monday) {
    final s = widget.controller.settings;
    final itemsIdentity = Object.hash(
      widget.controller.items.length,
      widget.controller.items.isEmpty
          ? 0
          : widget.controller.items.first.updatedAt.millisecondsSinceEpoch,
      widget.controller.items.fold<int>(
        0,
        (acc, i) => acc ^ i.updatedAt.millisecondsSinceEpoch,
      ),
    );
    if (_cachedWeekMonday == monday &&
        _cachedWeekItemsIdentity == itemsIdentity &&
        _cachedWeekHoliday == s.holidayMode &&
        _cachedWeekMeta != null) {
      return _cachedWeekMeta!;
    }
    final list = List.generate(7, (idx) {
      final day = monday.add(Duration(days: idx));
      final items = _itemsForDay(day);
      final occs = RepeatEngine.schedulesForDay(
        widget.controller.items,
        day,
        holidayMode: s.holidayMode,
        holidayStart: s.holidayStart,
        holidayEnd: s.holidayEnd,
      );
      return (
        types: items.map((i) => i.type).toSet(),
        hasClash: RepeatEngine.detectClashes(occs).isNotEmpty,
      );
    });
    _cachedWeekMonday = monday;
    _cachedWeekItemsIdentity = itemsIdentity;
    _cachedWeekHoliday = s.holidayMode;
    _cachedWeekMeta = list;
    return list;
  }

  Widget _buildWeekStrip(BuildContext context, TempoPalette p) {
    final monday = _mondayOf(_selectedDay);
    final today = RepeatEngine.dateOnly(DateTime.now());
    final weekMeta = _weekMetaFor(monday);

    return Row(
      children: List.generate(7, (idx) {
        final day = monday.add(Duration(days: idx));
        final selected = day == _selectedDay;
        final isToday = day == today;
        final meta = weekMeta[idx];
        final types = meta.types;
        final hasClash = meta.hasClash;

        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2.5),
            child: ClayCard(
              borderRadius: 19,
              elevation: selected ? 1.0 : 0.55,
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 3),
              surfaceColor: selected
                  ? p.schedule
                  : (isToday ? p.scheduleCard : p.claySurface),
              accentColor: selected ? p.schedule : (hasClash ? p.danger : null),
              showGloss: selected,
              onTap: () => setState(() => _selectedDay = day),
              child: Column(
                children: [
                  Text(
                    DateFormat('E').format(day).substring(0, 2),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: selected ? Colors.white70 : p.textMuted,
                        ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${day.day}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: selected
                              ? Colors.white
                              : (isToday ? p.schedule : p.textPrimary),
                        ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (types.contains(ItemType.schedule))
                        _Dot(color: selected ? Colors.white : p.schedule),
                      if (types.contains(ItemType.deadline))
                        _Dot(color: selected ? p.sunshine : p.deadline),
                      if (types.contains(ItemType.routine))
                        _Dot(
                          color: selected
                              ? const Color(0xFFD5F3E4)
                              : p.routine,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildMonthGrid(BuildContext context, TempoPalette p) {
    final first = DateTime(_selectedDay.year, _selectedDay.month, 1);
    final daysInMonth =
        DateTime(_selectedDay.year, _selectedDay.month + 1, 0).day;
    final leadingBlanks = first.weekday - 1;
    final today = RepeatEngine.dateOnly(DateTime.now());
    final totalCells = leadingBlanks + daysInMonth;
    // Compute month occurrence indicators once per build instead of per grid item
    final dayTypes = <int, Set<ItemType>>{};
    for (var dayNum = 1; dayNum <= daysInMonth; dayNum++) {
      final d = DateTime(_selectedDay.year, _selectedDay.month, dayNum);
      dayTypes[dayNum] = _itemsForDay(d).map((i) => i.type).toSet();
    }

    return ClayCard(
      borderRadius: 26,
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            children: const ['M', 'T', 'W', 'T', 'F', 'S', 'S']
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                          color: p.textMuted,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: totalCells,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 4,
              childAspectRatio: 0.92,
            ),
            itemBuilder: (context, idx) {
              if (idx < leadingBlanks) return const SizedBox.shrink();
              final dayNum = idx - leadingBlanks + 1;
              final day =
                  DateTime(_selectedDay.year, _selectedDay.month, dayNum);
              final selected = day == _selectedDay;
              final isToday = day == today;
              final types = dayTypes[dayNum] ?? const <ItemType>{};

              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => _selectedDay = day),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    color: selected
                        ? p.schedule
                        : isToday
                            ? p.scheduleSoft
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$dayNum',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: selected
                                  ? Colors.white
                                  : (isToday ? p.schedule : p.textPrimary),
                            ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (types.contains(ItemType.schedule))
                            _Dot(color: selected ? Colors.white : p.schedule),
                          if (types.contains(ItemType.deadline))
                            _Dot(color: selected ? p.sunshine : p.deadline),
                          if (types.contains(ItemType.routine))
                            _Dot(
                              color: selected
                                  ? const Color(0xFFD5F3E4)
                                  : p.routine,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _scheduleItemAtSlot(
    TempoItemModel item,
    DateTime slotStart,
  ) async {
    final ctrl = widget.controller;
    final original = item;
    final scheduled = item.copyWith(
      type: ItemType.schedule,
      startAt: slotStart,
      endAt: slotStart.add(const Duration(minutes: 45)),
      clearDueAt: true,
      isAllDay: false,
    );
    await ctrl.saveItem(scheduled);
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Time-blocked "${item.title}" at ${DateFormat('HH:mm').format(slotStart)}',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => ctrl.saveItem(original),
        ),
      ),
    );
  }

  Widget _buildDayTimeline(
    BuildContext context,
    TempoPalette p,
    List<ScheduledOccurrence> occs,
    Set<String> clashIds,
  ) {
    final ctrl = widget.controller;
    final unscheduled = [
      ...ctrl.inboxItems,
      ...ctrl.items.where(
        (i) =>
            !i.isDeleted &&
            i.type == ItemType.deadline &&
            i.status == ItemStatus.active &&
            !i.isInbox,
      ),
    ].take(6).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (unscheduled.isNotEmpty) ...[
          ClayCard(
            borderRadius: 22,
            elevation: 0.55,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.gripHorizontal,
                        size: 15, color: p.accent),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'Drag onto timeline (or tap to pick time)',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: p.textSecondary,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: unscheduled.map((item) {
                      final chipColor = item.isInbox ? p.warning : p.deadline;
                      final pill = Container(
                        constraints: const BoxConstraints(maxWidth: 168),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: chipColor.withValues(
                            alpha: p.isDark ? 0.22 : 0.13,
                          ),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: chipColor.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              item.isInbox
                                  ? LucideIcons.inbox
                                  : LucideIcons.hourglass,
                              size: 13,
                              color: chipColor,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      color: p.textPrimary,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      );
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: LongPressDraggable<TempoItemModel>(
                          data: item,
                          delay: const Duration(milliseconds: 160),
                          feedback: Material(
                            color: Colors.transparent,
                            child: Transform.scale(scale: 1.05, child: pill),
                          ),
                          childWhenDragging: Opacity(opacity: 0.35, child: pill),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(15),
                            onTap: () async {
                              final picked = await showPrecisionTimeSheet(
                                context,
                                initialTime:
                                    const TimeOfDay(hour: 10, minute: 0),
                                title: 'Time-Block "${item.title}"',
                                accentColor: chipColor,
                                showQuickJumps: false,
                              );
                              if (picked != null) {
                                final slot = DateTime(
                                  _selectedDay.year,
                                  _selectedDay.month,
                                  _selectedDay.day,
                                  picked.time.hour,
                                  picked.time.minute,
                                );
                                await _scheduleItemAtSlot(item, slot);
                              }
                            },
                            child: pill,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        ProportionalDayTimeline(
          day: _selectedDay,
          occurrences: occs,
          clashIds: clashIds,
          onDropItemAtSlot: _scheduleItemAtSlot,
          onTapOccurrence: (blockCtx, occ) {
            ClayMorphRoute.pushFromContext<void>(
              originContext: blockCtx,
              sourceColor: p.claySurface,
              sourceRadius: 20,
              builder: (_) => ItemDetailScreen(
                controller: ctrl,
                itemId: occ.item.id,
              ),
            );
          },
          onShiftLate: (delta) async {
            final originals = await ctrl.shiftRemainingSchedulesToday(delta);
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).clearSnackBars();
            if (originals.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('No remaining one-off schedules today to shift.'),
                ),
              );
              return;
            }
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Shifted ${originals.length} schedule${originals.length > 1 ? 's' : ''} +${delta.inMinutes}m',
                ),
                action: SnackBarAction(
                  label: 'Undo',
                  onPressed: () => ctrl.restoreItemsBatch(originals),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 5.0,
      height: 5.0,
      margin: const EdgeInsets.symmetric(horizontal: 1.2),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
