import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/models.dart';
import '../services/sound_haptics.dart';
import '../services/widget_sync_service.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import '../widgets/snooze_sheet.dart';
import 'add_edit_sheet.dart';
import 'focus_screen.dart';
import 'routines_hub_screen.dart';

class ItemDetailScreen extends StatelessWidget {
  const ItemDetailScreen({
    super.key,
    required this.controller,
    required this.itemId,
  });

  final TempoController controller;
  final String itemId;

  String _assetForType(ItemType type) {
    switch (type) {
      case ItemType.schedule:
        return 'clay_schedule.png';
      case ItemType.deadline:
        return 'clay_deadline.png';
      case ItemType.routine:
        return 'clay_routine.png';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final item = controller.items.where((i) => i.id == itemId).firstOrNull;
        if (item == null) {
          return Scaffold(
            body: AmbientMeshBackground(
              child: SafeArea(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Item no longer exists.'),
                      const SizedBox(height: 12),
                      ClayButton(
                        label: 'Back',
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        final p = TempoPalette.of(context);
        final accent = p.colorForType(item.type.key);
        final cardTint = p.cardFillForType(item.type.key);
        final now = DateTime.now();
        final compState = controller.completionStateFor(item.id, now);
        final isDone = item.type == ItemType.routine || item.repeatRule.isRepeating
            ? compState == CompletionState.done
            : item.isDone;
        final isSkipped = compState == CompletionState.skipped;
        final streak = item.type == ItemType.routine
            ? controller.streakFor(item)
            : null;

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
                          item.type.label,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                      Builder(
                        builder: (editCtx) => ClayIconButton(
                          icon: LucideIcons.pencil,
                          tooltip: 'Edit item',
                          onPressed: () => AddEditItemSheet.show(
                            editCtx,
                            controller: controller,
                            existing: item,
                            sourceColor: p.claySurfaceElevated,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ClayIconButton(
                        icon: LucideIcons.trash2,
                        tooltip: 'Delete item',
                        iconColor: p.danger,
                        onPressed: () async {
                          await controller.deleteItem(item.id);
                          if (!context.mounted) return;
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Deleted "${item.title}"'),
                              action: SnackBarAction(
                                label: 'Undo',
                                onPressed: () =>
                                    controller.restoreSoftDeleted(item),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Warm Sculpted Ceramic Hero Card (blends smoothly from TempoItemCard morph)
                  GlassSurface(
                    strong: true,
                    tint: cardTint,
                    borderRadius: 30,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      TypeBadge(
                                        type: item.type.key,
                                        compact: true,
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: p.claySurface,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          item.priority.label,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(color: p.textSecondary),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    item.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .displaySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            ClaySculpture(
                              assetName: _assetForType(item.type),
                              fallbackIcon: TypeBadge.iconFor(item.type.key),
                              fallbackColor: accent,
                              size: 62,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (streak != null)
                          _DetailMetaRow(
                            icon: LucideIcons.flame,
                            color: p.routine,
                            text: '${streak.currentStreak}-day active streak',
                          ),
                        if (item.isInbox)
                          _DetailMetaRow(
                            icon: LucideIcons.inbox,
                            color: p.warning,
                            text: 'Brain Dump Inbox · No date set yet',
                          ),
                        if (item.startAt != null)
                          _DetailMetaRow(
                            icon: LucideIcons.calendarClock,
                            color: accent,
                            text: item.isAllDay
                                ? '${DateFormat('EEE, d MMM').format(item.startAt!)} · All day'
                                : (item.endAt != null
                                    ? '${DateFormat('EEE, d MMM · HH:mm').format(item.startAt!)}–${DateFormat('HH:mm').format(item.endAt!)}'
                                    : DateFormat('EEE, d MMM · HH:mm')
                                        .format(item.startAt!)),
                          ),
                        if (item.tag != null && ItemTag.fromKey(item.tag) != null)
                          _DetailMetaRow(
                            icon: LucideIcons.tag,
                            color: p.accent,
                            text: 'Tag: #${ItemTag.fromKey(item.tag)!.label}',
                          ),
                        if (item.bufferMinutes > 0)
                          _DetailMetaRow(
                            icon: LucideIcons.hourglass,
                            color: p.schedule,
                            text: 'Prep buffer: ${item.bufferMinutes} min before',
                          ),
                        if (item.reminderOffsetsMinutes != null)
                          _DetailMetaRow(
                            icon: item.isMuted
                                ? LucideIcons.bellOff
                                : LucideIcons.bellRing,
                            color: item.isMuted ? p.textMuted : p.warning,
                            text: item.isMuted
                                ? 'Reminders muted for this dot'
                                : 'Reminders: ${item.reminderOffsetsMinutes!.map((m) => m == 0 ? 'At time' : (m >= 1440 ? '${m ~/ 1440}d' : (m >= 60 ? '${m ~/ 60}h' : '${m}m'))).join(', ')} before',
                          ),
                        if (item.isQuantityRoutine)
                          _DetailMetaRow(
                            icon: LucideIcons.circleDot,
                            color: p.routine,
                            text:
                                'Daily target: ${controller.routineProgressFor(item.id, now)}/${item.targetCount}',
                          ),
                        if (item.dueAt != null)
                          _DetailMetaRow(
                            icon: LucideIcons.hourglass,
                            color: accent,
                            text:
                                '${DateFormat('EEE, d MMM · HH:mm').format(item.dueAt!)} (${WidgetSyncService.formatCountdown(item.dueAt!, now)})',
                          ),
                        if (item.startByAt != null)
                          _DetailMetaRow(
                            icon: LucideIcons.bellRing,
                            color: p.warning,
                            text:
                                'Start by ${DateFormat('EEE, d MMM · HH:mm').format(item.startByAt!)}',
                          ),
                        if (item.repeatRule.isRepeating)
                          _DetailMetaRow(
                            icon: LucideIcons.repeat,
                            color: accent,
                            text: item.repeatRule.summary,
                          ),
                        if (item.locationReminder != null)
                          _DetailMetaRow(
                            icon: LucideIcons.mapPin,
                            color: p.routine,
                            text:
                                '${item.locationReminder!.label} (${item.locationReminder!.radiusMeters.round()}m · ${item.locationReminder!.triggerOnEnter ? 'On arrival' : 'On exit'})',
                          ),
                        if (item.notes.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            item.notes,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Quick action bar
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      ClayButton(
                        label: isDone ? 'Mark Active' : 'Mark Done',
                        icon: isDone ? LucideIcons.rotateCcw : LucideIcons.check,
                        color: isDone ? p.textMuted : p.routine,
                        compact: true,
                        onPressed: () async {
                          SoundHaptics.checkDone();
                          final undo =
                              await controller.toggleItemDoneWithUndo(item);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).clearSnackBars();
                          ScaffoldMessenger.of(context).showSnackBar(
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
                      ClayChip(
                        label: 'Snooze',
                        icon: LucideIcons.alarmClock,
                        selected: false,
                        color: p.warning,
                        onTap: () async {
                          final picked =
                              await showSmartSnoozeSheet(context, item: item);
                          if (picked == null) return;
                          await controller.snoozeItemUntil(item, picked);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Snoozed until ${DateFormat('EEE HH:mm').format(picked)}',
                                ),
                                action: SnackBarAction(
                                  label: 'Undo',
                                  onPressed: () =>
                                      controller.unsnoozeItem(item),
                                ),
                              ),
                            );
                          }
                        },
                      ),
                      ClayChip(
                        label: item.status == ItemStatus.archived
                            ? 'Unarchive'
                            : 'Archive',
                        icon: item.status == ItemStatus.archived
                            ? LucideIcons.archiveRestore
                            : LucideIcons.archive,
                        selected: item.status == ItemStatus.archived,
                        color: p.textSecondary,
                        onTap: () async {
                          final wasArchived =
                              item.status == ItemStatus.archived;
                          if (wasArchived) {
                            await controller.unarchiveItem(item);
                          } else {
                            await controller.archiveItem(item);
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  wasArchived
                                      ? 'Restored "${item.title}" to active'
                                      : 'Archived "${item.title}"',
                                ),
                              ),
                            );
                          }
                        },
                      ),
                      if (item.type == ItemType.routine)
                        ClayChip(
                          label: isSkipped ? 'Unskip' : 'Skip Today',
                          icon: LucideIcons.fastForward,
                          selected: isSkipped,
                          color: p.accent,
                          onTap: () => controller.markRoutineSkipped(item),
                        ),
                      if (item.type == ItemType.schedule &&
                          item.repeatRule.isRepeating)
                        ClayChip(
                          label: 'Skip Just Today',
                          icon: LucideIcons.calendarX,
                          selected: false,
                          color: p.warning,
                          onTap: () async {
                            await controller.skipSingleOccurrence(item, now);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Skipped today’s occurrence of "${item.title}" — series kept.',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      if (!kIsWeb &&
                          defaultTargetPlatform == TargetPlatform.iOS &&
                          !item.isInbox)
                        ClayChip(
                          label: controller.pinnedIslandItemId == item.id
                              ? 'Pinned to Island'
                              : 'Pin to Island',
                          icon: LucideIcons.sparkles,
                          selected: controller.pinnedIslandItemId == item.id,
                          color: p.accent,
                          onTap: () async {
                            SoundHaptics.tap();
                            final wasPinned =
                                controller.pinnedIslandItemId == item.id;
                            final pinned =
                                await controller.pinItemToDynamicIsland(item);
                            if (context.mounted) {
                              final msg = pinned
                                  ? 'Pinned "${item.title}" to Dynamic Island.'
                                  : (wasPinned
                                      ? 'Removed from Dynamic Island.'
                                      : 'Enable Live Activities in iOS Settings → Dotaro to pin items.');
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(msg)),
                              );
                            }
                          },
                        ),
                      Builder(
                        builder: (btnCtx) => ClayChip(
                          label: 'Focus',
                          icon: LucideIcons.flame,
                          selected: false,
                          color: p.deadline,
                          onTap: () {
                            ClayMorphRoute.pushFromContext<void>(
                              originContext: btnCtx,
                              sourceColor: p.deadlineCard,
                              sourceRadius: 18,
                              builder: (_) => FocusScreen(
                                controller: controller,
                                linkedItem: item,
                              ),
                            );
                          },
                        ),
                      ),
                      if (item.routineSteps.isNotEmpty)
                        Builder(
                          builder: (btnCtx) => ClayChip(
                            label: 'Step Timer',
                            icon: LucideIcons.timer,
                            selected: false,
                            color: p.routine,
                            onTap: () {
                              ClayMorphRoute.pushFromContext<void>(
                                originContext: btnCtx,
                                sourceColor: p.routineCard,
                                sourceRadius: 18,
                                builder: (_) => RoutineStepTimerScreen(
                                  controller: controller,
                                  routine: item,
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),

                  // Subtasks
                  if (item.subtasks.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    ClayCard(
                      accentColor: accent,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Subtasks',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const Spacer(),
                              Text(
                                '${(item.subtaskProgress * 100).round()}%',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(color: accent),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ClayProgressBar(
                            value: item.subtaskProgress,
                            color: accent,
                          ),
                          const SizedBox(height: 8),
                          ...item.subtasks.map(
                            (st) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: ClayCheckbox(
                                checked: st.done,
                                color: accent,
                                onTap: () async {
                                  SoundHaptics.checkDone();
                                  final allDoneNow =
                                      await controller.toggleSubtask(
                                    item,
                                    st.id,
                                  );
                                  if (allDoneNow && context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: const Text(
                                          'All subtasks complete!',
                                        ),
                                        action: SnackBarAction(
                                          label: 'Mark Done',
                                          onPressed: () =>
                                              controller.setItemDoneExplicit(
                                            item,
                                            done: true,
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                },
                              ),
                              title: Text(
                                st.title,
                                style: TextStyle(
                                  decoration: st.done
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Routine Steps preview
                  if (item.routineSteps.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    ClayCard(
                      accentColor: p.routine,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Routine Steps (${(item.totalRoutineSeconds / 60).ceil()} min)',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 10),
                          ...item.routineSteps.asMap().entries.map(
                                (entry) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 13,
                                        backgroundColor: p.routineSoft,
                                        child: Text(
                                          '${entry.key + 1}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: p.routine,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(child: Text(entry.value.title)),
                                      Text(
                                        entry.value.formattedDuration,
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
                  ],

                  // Links & Attachments
                  if (item.links.isNotEmpty || item.attachments.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    ClayCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Links & Attachments',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          ...item.links.map(
                            (link) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(LucideIcons.externalLink,
                                  color: p.accent),
                              title: Text(link.label),
                              subtitle: Text(
                                link.url,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () async {
                                final raw = link.url.trim();
                                final normalized = raw.contains('://')
                                    ? raw
                                    : 'https://$raw';
                                final uri = Uri.tryParse(normalized);
                                if (uri == null) return;
                                try {
                                  await launchUrl(
                                    uri,
                                    mode: LaunchMode.externalApplication,
                                  );
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Could not open link.'),
                                      ),
                                    );
                                  }
                                }
                              },
                            ),
                          ),
                          ...item.attachments.map(
                            (att) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(LucideIcons.fileText,
                                  color: p.accentSecondary),
                              title: Text(att.name),
                              subtitle: Text(att.mimeType),
                              trailing: IconButton(
                                tooltip: 'Remove attachment',
                                icon: Icon(LucideIcons.trash2,
                                    size: 16, color: p.textMuted),
                                onPressed: () {
                                  final next = item.attachments
                                      .where((a) => a != att)
                                      .toList();
                                  controller
                                      .saveItem(item.copyWith(attachments: next));
                                },
                              ),
                              onTap: () async {
                                if (!kIsWeb && att.path.isNotEmpty) {
                                  try {
                                    final box =
                                        context.findRenderObject() as RenderBox?;
                                    final origin = (box != null && box.hasSize)
                                        ? box.localToGlobal(Offset.zero) &
                                            box.size
                                        : const Rect.fromLTWH(0, 0, 120, 120);
                                    await SharePlus.instance.share(
                                      ShareParams(
                                        files: [XFile(att.path)],
                                        text: att.name,
                                        sharePositionOrigin: origin,
                                      ),
                                    );
                                    return;
                                  } catch (_) {}
                                }
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Attached file: ${att.name}',
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 18),
                  ClayButton(
                    label: 'Save as Reusable Template',
                    icon: LucideIcons.bookmarkPlus,
                    color: p.claySurfaceElevated,
                    textColor: p.textPrimary,
                    expanded: true,
                    onPressed: () async {
                      await controller.saveAsTemplate(item);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Saved "${item.title}" to Templates'),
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

class _DetailMetaRow extends StatelessWidget {
  const _DetailMetaRow({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
