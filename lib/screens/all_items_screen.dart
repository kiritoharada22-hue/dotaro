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

class AllItemsScreen extends StatefulWidget {
  const AllItemsScreen({super.key, required this.controller});

  final TempoController controller;

  @override
  State<AllItemsScreen> createState() => _AllItemsScreenState();
}

class _AllItemsScreenState extends State<AllItemsScreen> {
  static const _sortKeys = ['time', 'priority', 'updated'];
  String _query = '';
  String _filter = 'all';
  int _sortIndex = 0;

  Future<void> _handleDoneWithUndo(TempoItemModel item, DateTime now) async {
    final ctrl = widget.controller;
    final prevState = ctrl.completionStateFor(item.id, now);
    final prevStatus = item.status;
    await ctrl.markItemDone(item, day: now);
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
                await ctrl.setItemDoneExplicit(item, done: false, day: now);
              } else if (prevState == CompletionState.done) {
                await ctrl.setItemDoneExplicit(item, done: true, day: now);
              } else if (prevState == CompletionState.skipped) {
                await ctrl.markRoutineSkipped(item, day: now);
              }
            } else {
              await ctrl.setItemDoneExplicit(
                item,
                done: prevStatus == ItemStatus.done,
                day: now,
              );
            }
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
            !item.notes.toLowerCase().contains(q)) {
          return false;
        }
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

    final sessionLabel =
        '${ctrl.focusSessions.length} ${ctrl.focusSessions.length == 1 ? 'session' : 'sessions'}';

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 128),
      children: [
        Text('All Items', style: Theme.of(context).textTheme.displaySmall),
        const SizedBox(height: 16),

        // Clean 2×2 Warm Ceramic Hub Tiles — each morphs seamlessly into its room!
        Row(
          children: [
            Expanded(
              child: _CeramicHubTile(
                assetName: 'clay_pomodoro.png',
                fallbackIcon: LucideIcons.timer,
                title: 'Pomodoro',
                subtitle: sessionLabel,
                color: p.deadline,
                cardColor: p.deadlineCard,
                onTapWithContext: (tileCtx) {
                  ClayMorphRoute.pushFromContext<void>(
                    originContext: tileCtx,
                    sourceColor: p.deadlineCard,
                    sourceRadius: 24,
                    builder: (_) => FocusScreen(controller: ctrl),
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _CeramicHubTile(
                assetName: 'clay_routine.png',
                fallbackIcon: LucideIcons.flame,
                title: 'Routines',
                subtitle: 'Heatmap & timers',
                color: p.routine,
                cardColor: p.routineCard,
                onTapWithContext: (tileCtx) {
                  ClayMorphRoute.pushFromContext<void>(
                    originContext: tileCtx,
                    sourceColor: p.routineCard,
                    sourceRadius: 24,
                    builder: (_) => RoutinesHubScreen(controller: ctrl),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _CeramicHubTile(
                assetName: 'clay_camera.png',
                fallbackIcon: LucideIcons.camera,
                title: 'Scan Table',
                subtitle: 'Photo to events',
                color: p.schedule,
                cardColor: p.scheduleCard,
                onTapWithContext: (tileCtx) {
                  ClayMorphRoute.pushFromContext<void>(
                    originContext: tileCtx,
                    sourceColor: p.scheduleCard,
                    sourceRadius: 24,
                    builder: (_) => TimetableScanScreen(controller: ctrl),
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _CeramicHubTile(
                assetName: 'clay_widgets.png',
                fallbackIcon: LucideIcons.layoutGrid,
                title: 'Widgets',
                subtitle: '3 live widgets',
                color: p.accent,
                cardColor: p.accentSoft,
                onTapWithContext: (tileCtx) {
                  ClayMorphRoute.pushFromContext<void>(
                    originContext: tileCtx,
                    sourceColor: p.accentSoft,
                    sourceRadius: 24,
                    builder: (_) => WidgetStudioScreen(controller: ctrl),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Brain Dump Inbox Triage Banner
        Builder(
          builder: (inboxCtx) => ClayCard(
            borderRadius: 24,
            elevation: 0.75,
            surfaceColor: inboxCount > 0 ? p.sunshineCard : p.claySurface,
            accentColor: inboxCount > 0 ? p.warning : p.accent,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            onTap: () => InboxTriageScreen.open(inboxCtx, controller: ctrl),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: (inboxCount > 0 ? p.warning : p.accent)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    LucideIcons.inbox,
                    size: 20,
                    color: inboxCount > 0 ? p.warning : p.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Brain Dump Inbox',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        inboxCount == 0
                            ? 'Clear mind · tap to capture undated thoughts'
                            : '$inboxCount undated ${inboxCount == 1 ? 'thought' : 'thoughts'} ready to triage',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (inboxCount > 0)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: p.warning,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '$inboxCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  )
                else
                  Icon(LucideIcons.chevronRight, size: 17, color: p.textMuted),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        // Clean recessed search capsule
        ClayCard(
          borderRadius: 22,
          padding: const EdgeInsets.all(6),
          elevation: 0.65,
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: const InputDecoration(
              hintText: 'Search items...',
              prefixIcon: Icon(LucideIcons.search, size: 18),
              fillColor: Colors.transparent,
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Filter chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ClayChip(
                label: 'All ($activeCount)',
                selected: _filter == 'all',
                color: p.textPrimary,
                onTap: () => setState(() => _filter = 'all'),
              ),
              const SizedBox(width: 8),
              ClayChip(
                label: inboxCount > 0 ? 'Inbox ($inboxCount)' : 'Inbox',
                color: p.warning,
                selected: _filter == 'inbox',
                onTap: () => setState(() => _filter = 'inbox'),
              ),
              const SizedBox(width: 8),
              ClayChip(
                label: 'Schedule',
                color: p.schedule,
                selected: _filter == 'schedule',
                onTap: () => setState(() => _filter = 'schedule'),
              ),
              const SizedBox(width: 8),
              ClayChip(
                label: 'Deadline',
                color: p.deadline,
                selected: _filter == 'deadline',
                onTap: () => setState(() => _filter = 'deadline'),
              ),
              const SizedBox(width: 8),
              ClayChip(
                label: 'Routine',
                color: p.routine,
                selected: _filter == 'routine',
                onTap: () => setState(() => _filter = 'routine'),
              ),
              const SizedBox(width: 8),
              ClayChip(
                label: 'Done',
                color: p.success,
                selected: _filter == 'done',
                onTap: () => setState(() => _filter = 'done'),
              ),
              const SizedBox(width: 8),
              ClayChip(
                label: archivedCount > 0 ? 'Archived ($archivedCount)' : 'Archived',
                color: p.textMuted,
                selected: _filter == 'archived',
                onTap: () => setState(() => _filter = 'archived'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Unified morphing sort bar
        ClayMorphSegmentBar(
          labels: const ['By Time', 'Priority', 'Updated'],
          selectedIndex: _sortIndex,
          height: 38,
          onSelected: (idx) => setState(() => _sortIndex = idx),
        ),
        const SizedBox(height: 18),

        if (filtered.isEmpty)
          ClayCard(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                'No matching items found.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          )
        else
          ...filtered.map((item) {
            final comp = ctrl.completionStateFor(item.id, now);
            final done =
                item.type == ItemType.routine || item.repeatRule.isRepeating
                    ? comp == CompletionState.done
                    : item.isDone;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TempoItemCard(
                item: item,
                isDone: done,
                isSkipped: comp == CompletionState.skipped,
                streak: item.type == ItemType.routine
                    ? ctrl.streakFor(item, today: now)
                    : null,
                onToggleDone: () => _handleDoneWithUndo(item, now),
                onSnooze: () => _handleSnoozeWithUndo(item),
                onLongPress: () async {
                  final picked = await showSmartSnoozeSheet(context, item: item);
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
              ),
            );
          }),
      ],
    );
  }
}

class _CeramicHubTile extends StatelessWidget {
  const _CeramicHubTile({
    required this.assetName,
    required this.fallbackIcon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.cardColor,
    required this.onTapWithContext,
  });

  final String assetName;
  final IconData fallbackIcon;
  final String title;
  final String subtitle;
  final Color color;
  final Color cardColor;
  final void Function(BuildContext tileCtx) onTapWithContext;

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (tileCtx) => ClayCard(
        surfaceColor: cardColor,
        accentColor: color,
        borderRadius: 24,
        elevation: 0.85,
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 15),
        onTap: () => onTapWithContext(tileCtx),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClaySculpture(
              assetName: assetName,
              fallbackIcon: fallbackIcon,
              fallbackColor: color,
              size: 52,
            ),
            const SizedBox(height: 10),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
