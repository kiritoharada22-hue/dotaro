import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../domain/models.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import '../widgets/item_card.dart';
import '../widgets/snooze_sheet.dart';
import 'focus_screen.dart';
import 'inbox_triage_screen.dart';
import 'item_detail_screen.dart';
import 'routines_hub_screen.dart';
import 'timetable_scan_screen.dart';
import 'widget_studio_screen.dart';

/// Boutique Editorial All Dots & Studio Library:
/// Replaces the bulky 2×2 pastel box grid with ONE crisp horizontal Studio
/// Tools Strip so search, lenses, and a seamless `PorcelainGroupedList` take
/// center stage immediately above the fold!
class AllItemsScreen extends StatefulWidget {
  const AllItemsScreen({
    super.key,
    required this.controller,
    this.embeddedInShell = false,
    this.externalTagFilter,
  });

  final TempoController controller;
  final bool embeddedInShell;
  final String? externalTagFilter;

  @override
  State<AllItemsScreen> createState() => _AllItemsScreenState();
}

class _AllItemsScreenState extends State<AllItemsScreen> {
  static const _sortKeys = ['time', 'priority', 'updated'];
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String _filter = 'all';
  String? _tagFilter;
  int _sortIndex = 0;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleDoneWithUndo(TempoItemModel item, DateTime now) async {
    final ctrl = widget.controller;
    final isRecurringDeadline =
        item.type == ItemType.deadline && item.repeatRule.isRepeating;
    final undo = await ctrl.toggleItemDoneWithUndo(item, day: now);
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
    final now = DateTime.now();

    final activeCount = ctrl.items
        .where((i) => !i.isDeleted && i.status != ItemStatus.archived)
        .length;
    final inboxCount = ctrl.inboxItems.length;
    final archivedCount = ctrl.items
        .where((i) => !i.isDeleted && i.status == ItemStatus.archived)
        .length;

    final filtered = ctrl.items.where((item) {
      if (item.isDeleted) return false;
      if (_filter != 'archived' && item.status == ItemStatus.archived) {
        return false;
      }
      if (_query.trim().isNotEmpty) {
        final q = _query.trim().toLowerCase();
        if (!item.title.toLowerCase().contains(q) &&
            !item.notes.toLowerCase().contains(q) &&
            !(item.tag ?? '').toLowerCase().contains(q)) {
          return false;
        }
      }
      final effectiveTag = widget.externalTagFilter ?? _tagFilter;
      if (effectiveTag != null && item.tag != effectiveTag) {
        return false;
      }
      switch (_filter) {
        case 'inbox':
          return item.isInbox;
        case 'schedule':
          return item.type == ItemType.schedule;
        case 'deadline':
          return item.type == ItemType.deadline;
        case 'routine':
          return item.type == ItemType.routine;
        case 'done':
          if (item.type == ItemType.routine ||
              (item.type == ItemType.schedule && item.repeatRule.isRepeating)) {
            return ctrl.completionStateFor(item.id, now) ==
                CompletionState.done;
          }
          return item.isDone;
        case 'archived':
          return item.status == ItemStatus.archived;
        default:
          return true;
      }
    }).toList();

    final sortKey = _sortKeys[_sortIndex];
    filtered.sort((a, b) {
      switch (sortKey) {
        case 'priority':
          return b.priority.value.compareTo(a.priority.value);
        case 'updated':
          return b.updatedAt.compareTo(a.updatedAt);
        default:
          final ta = a.primaryTime ?? DateTime(2099);
          final tb = b.primaryTime ?? DateTime(2099);
          return ta.compareTo(tb);
      }
    });

    return ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        widget.embeddedInShell ? 4 : 12,
        20,
        136,
      ),
      children: [
        if (!widget.embeddedInShell) ...[
          // Editorial Header
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  'Library',
                  style: Theme.of(context).textTheme.displayLarge,
                ),
              ),
              Text(
                '$activeCount active',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],

        // Sleek Horizontal Studio Instrument Dock (replaces 4 chunky boxes!)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              _StudioDockPill(
                label: 'Focus',
                icon: LucideIcons.timer,
                beadColor: p.deadline,
                onTapWithContext: (ctx) => ClayMorphRoute.pushFromContext<void>(
                  originContext: ctx,
                  sourceColor: p.claySurface,
                  sourceRadius: 20,
                  builder: (_) => FocusScreen(controller: ctrl),
                ),
              ),
              const SizedBox(width: 9),
              _StudioDockPill(
                label: 'Routines',
                icon: LucideIcons.flame,
                beadColor: p.routine,
                onTapWithContext: (ctx) => ClayMorphRoute.pushFromContext<void>(
                  originContext: ctx,
                  sourceColor: p.claySurface,
                  sourceRadius: 20,
                  builder: (_) => RoutinesHubScreen(controller: ctrl),
                ),
              ),
              const SizedBox(width: 9),
              _StudioDockPill(
                label: inboxCount > 0 ? 'Inbox ($inboxCount)' : 'Inbox',
                icon: LucideIcons.inbox,
                beadColor: p.sunshine,
                onTapWithContext: (ctx) => InboxTriageScreen.open(
                  ctx,
                  controller: ctrl,
                ),
              ),
              const SizedBox(width: 9),
              _StudioDockPill(
                label: 'Scan',
                icon: LucideIcons.camera,
                beadColor: p.schedule,
                onTapWithContext: (ctx) => ClayMorphRoute.pushFromContext<void>(
                  originContext: ctx,
                  sourceColor: p.claySurface,
                  sourceRadius: 20,
                  builder: (_) => TimetableScanScreen(controller: ctrl),
                ),
              ),
              const SizedBox(width: 9),
              _StudioDockPill(
                label: 'Widgets',
                icon: LucideIcons.layoutGrid,
                beadColor: p.accent,
                onTapWithContext: (ctx) => ClayMorphRoute.pushFromContext<void>(
                  originContext: ctx,
                  sourceColor: p.claySurface,
                  sourceRadius: 20,
                  builder: (_) => WidgetStudioScreen(controller: ctrl),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Minimal recessed search capsule
        TextField(
          controller: _searchCtrl,
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: 'Search dots, notes, #tags...',
            prefixIcon: const Icon(LucideIcons.search, size: 17),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(LucideIcons.x, size: 16),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                  )
                : null,
          ),
        ),
        const SizedBox(height: 12),

        // Type Filter Strip
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ClayChip(
                label: 'All',
                selected: _filter == 'all',
                color: p.textPrimary,
                onTap: () => setState(() => _filter = 'all'),
              ),
              const SizedBox(width: 7),
              ClayChip(
                label: 'Schedule',
                color: p.schedule,
                selected: _filter == 'schedule',
                onTap: () => setState(() => _filter = 'schedule'),
              ),
              const SizedBox(width: 7),
              ClayChip(
                label: 'Deadline',
                color: p.deadline,
                selected: _filter == 'deadline',
                onTap: () => setState(() => _filter = 'deadline'),
              ),
              const SizedBox(width: 7),
              ClayChip(
                label: 'Routine',
                color: p.routine,
                selected: _filter == 'routine',
                onTap: () => setState(() => _filter = 'routine'),
              ),
              const SizedBox(width: 7),
              ClayChip(
                label: 'Inbox',
                color: p.sunshine,
                selected: _filter == 'inbox',
                onTap: () => setState(() => _filter = 'inbox'),
              ),
              const SizedBox(width: 7),
              ClayChip(
                label: 'Done',
                color: p.success,
                selected: _filter == 'done',
                onTap: () => setState(() => _filter = 'done'),
              ),
              if (archivedCount > 0 || _filter == 'archived') ...[
                const SizedBox(width: 7),
                ClayChip(
                  label: 'Archived ($archivedCount)',
                  color: p.textMuted,
                  selected: _filter == 'archived',
                  onTap: () => setState(() => _filter = 'archived'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Quiet Ceramic Tag Lenses (evenly wrapped — zero right-edge clip!)
        Wrap(
          spacing: 4,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          children: [
            for (final t in ItemTag.values)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(
                  () => _tagFilter = _tagFilter == t.key ? null : t.key,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _tagFilter == t.key
                        ? _tagColor(p, t)
                            .withValues(alpha: p.isDark ? 0.25 : 0.14)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DotaroBead(color: _tagColor(p, t), size: 7),
                      const SizedBox(width: 5),
                      Text(
                        t.label,
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(
                              color: _tagFilter == t.key
                                  ? _tagColor(p, t)
                                  : p.textSecondary,
                              fontWeight: _tagFilter == t.key
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),

        ClayMorphSegmentBar(
          labels: const ['By Time', 'Priority', 'Updated'],
          selectedIndex: _sortIndex,
          height: 36,
          activeColor: p.isDark ? p.schedule : p.textPrimary,
          onSelected: (idx) => setState(() => _sortIndex = idx),
        ),
        const SizedBox(height: 16),

        if (filtered.isEmpty)
          GlassSurface(
            borderRadius: 24,
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                'No matching dots found.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          )
        else
          PorcelainGroupedList(
            children: filtered.map((item) {
              final comp = ctrl.completionStateFor(item.id, now);
              final done = (item.type == ItemType.routine ||
                      (item.type == ItemType.schedule &&
                          item.repeatRule.isRepeating))
                  ? comp == CompletionState.done
                  : item.isDone;
              return TempoItemCard(
                grouped: true,
                item: item,
                isDone: done,
                isSkipped: comp == CompletionState.skipped,
                streak: item.type == ItemType.routine
                    ? ctrl.streakFor(item, today: now)
                    : null,
                routineProgress: item.isQuantityRoutine
                    ? ctrl.routineProgressFor(item.id, now)
                    : 0,
                onStepProgress: item.isQuantityRoutine
                    ? (delta) =>
                        ctrl.stepRoutineProgress(item, delta, day: now)
                    : null,
                onStartStepTimer: item.type == ItemType.routine &&
                        item.routineSteps.isNotEmpty
                    ? () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => RoutineStepTimerScreen(
                              controller: ctrl,
                              routine: item,
                            ),
                          ),
                        )
                    : null,
                onToggleDone: () => _handleDoneWithUndo(item, now),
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

  Color _tagColor(TempoPalette p, ItemTag t) => switch (t) {
        ItemTag.work => p.schedule,
        ItemTag.study => p.accent,
        ItemTag.health => p.routine,
        ItemTag.personal => p.sunshine,
      };
}

class _StudioDockPill extends StatelessWidget {
  const _StudioDockPill({
    required this.label,
    required this.icon,
    required this.beadColor,
    required this.onTapWithContext,
  });

  final String label;
  final IconData icon;
  final Color beadColor;
  final void Function(BuildContext ctx) onTapWithContext;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return Builder(
      builder: (pillCtx) => ClayCard(
        borderRadius: 20,
        elevation: 0.7,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        onTap: () => onTapWithContext(pillCtx),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DotaroBead(color: beadColor, size: 10),
            const SizedBox(width: 8),
            Icon(icon, size: 15, color: p.textPrimary),
            const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ],
        ),
      ),
    );
  }
}
