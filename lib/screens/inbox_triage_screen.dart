import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import '../domain/repeat_engine.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import 'item_detail_screen.dart';

/// Things 3 / ADHD-friendly Brain Dump Inbox + One-at-a-Time Ceramic Triage:
/// Capture undated thoughts in 2 seconds, then calmly triage ONE card at a time
/// into Today, Tomorrow, a specific date/time, or Archive.
class InboxTriageScreen extends StatefulWidget {
  const InboxTriageScreen({
    super.key,
    required this.controller,
    this.embeddedInShell = false,
  });

  final TempoController controller;
  final bool embeddedInShell;

  static Future<void> open(
    BuildContext originCtx, {
    required TempoController controller,
  }) {
    final p = TempoPalette.of(originCtx);
    return ClayMorphRoute.pushFromContext<void>(
      originContext: originCtx,
      sourceColor: p.claySurface,
      sourceRadius: 24,
      builder: (_) => InboxTriageScreen(controller: controller),
    );
  }

  @override
  State<InboxTriageScreen> createState() => _InboxTriageScreenState();
}

class _InboxTriageScreenState extends State<InboxTriageScreen> {
  final TextEditingController _dumpCtrl = TextEditingController();

  @override
  void dispose() {
    _dumpCtrl.dispose();
    super.dispose();
  }

  Future<void> _addThought() async {
    final text = _dumpCtrl.text.trim();
    if (text.isEmpty) return;
    await widget.controller.captureInboxThought(text);
    _dumpCtrl.clear();
    SoundHaptics.tap();
  }

  Future<void> _pickCustomDateTime(TempoItemModel item) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (d == null || !mounted) return;
    final bool isPickedToday =
        RepeatEngine.dateOnly(d) == RepeatEngine.dateOnly(now);
    final TimeOfDay initialT;
    if (isPickedToday && now.hour >= 20) {
      final bump = now.add(const Duration(minutes: 30));
      final cap = DateTime(now.year, now.month, now.day, 23, 55);
      final chosen = bump.isAfter(cap) ? cap : bump;
      initialT = TimeOfDay(hour: chosen.hour, minute: chosen.minute);
    } else {
      initialT = TimeOfDay(hour: (now.hour + 1).clamp(9, 20), minute: 0);
    }
    final t = await showTimePicker(
      context: context,
      useRootNavigator: false,
      initialTime: initialT,
    );
    if (t == null || !mounted) return;
    final dt = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    SoundHaptics.checkDone();
    await widget.controller.triageInboxItem(
      item,
      scheduleStart: dt,
      scheduleEnd: dt.add(const Duration(minutes: 45)),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Scheduled "${item.title}" for ${DateFormat('EEE d MMM, HH:mm').format(dt)}',
          ),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => widget.controller.saveItem(item),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final inbox = widget.controller.inboxItems;
        final current = inbox.firstOrNull;
        final now = DateTime.now();
        final today = RepeatEngine.dateOnly(now);

        final listBody = ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            widget.embeddedInShell ? 6 : 12,
            20,
            widget.embeddedInShell ? 136 : 32,
          ),
          children: [
            if (!widget.embeddedInShell) ...[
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
                      'Brain Dump Inbox',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  ClayCard(
                    borderRadius: 16,
                    elevation: 0.5,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    child: Text(
                      '${inbox.length} waiting',
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: p.accent),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Brain Dump & Triage',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ClayCard(
                    borderRadius: 16,
                    elevation: 0.4,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Text(
                      '${inbox.length} waiting',
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: p.accent),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],

                  // 2-Second Frictionless Brain Dump Capture
                  ClayCard(
                    borderRadius: 24,
                    padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _dumpCtrl,
                            onSubmitted: (_) => _addThought(),
                            decoration: const InputDecoration(
                              hintText: 'Dump an undated thought...',
                              fillColor: Colors.transparent,
                              prefixIcon: Icon(LucideIcons.inbox, size: 17),
                            ),
                          ),
                        ),
                        TapRegion(
                          groupId: EditableText,
                          child: ClayIconButton(
                            icon: LucideIcons.plus,
                            tooltip: 'Add to Inbox',
                            size: 42,
                            color: p.accent,
                            filled: true,
                            onPressed: _addThought,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // One-at-a-Time Focus Triage Stage
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 340),
                    switchInCurve: Curves.easeInOutCubicEmphasized,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: ScaleTransition(
                        scale: Tween<double>(begin: 0.95, end: 1.0).animate(anim),
                        child: child,
                      ),
                    ),
                    child: current == null
                        ? ClayCard(
                            key: const ValueKey('inbox-zero'),
                            borderRadius: 30,
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              children: [
                                const ClaySculpture(
                                  assetName: 'empty_today.png',
                                  fallbackIcon: LucideIcons.checkCircle2,
                                  fallbackColor: Color(0xFF47A67D),
                                  size: 130,
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  'Inbox Zero — Mind Clear',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Dump quick thoughts above anytime without worrying about dates.',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          )
                        : GlassSurface(
                            key: ValueKey('triage-${current.id}'),
                            strong: true,
                            tint: p.accentSoft,
                            borderRadius: 30,
                            padding: const EdgeInsets.all(22),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: p.claySurface,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        'TRIAGE 1 OF ${inbox.length}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: p.accent,
                                              letterSpacing: 0.9,
                                            ),
                                      ),
                                    ),
                                    const Spacer(),
                                    Icon(
                                      LucideIcons.sparkles,
                                      size: 16,
                                      color: p.accent,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  current.title,
                                  style:
                                      Theme.of(context).textTheme.displaySmall,
                                ),
                                if (current.notes.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    current.notes,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                                const SizedBox(height: 22),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ClayButton(
                                        label: 'Today',
                                        icon: LucideIcons.sun,
                                        color: p.schedule,
                                        compact: true,
                                        onPressed: () async {
                                          SoundHaptics.checkDone();
                                          final DateTime slot;
                                          if (now.hour >= 21) {
                                            final bump = now.add(
                                              const Duration(minutes: 30),
                                            );
                                            final lateCap = DateTime(
                                              today.year,
                                              today.month,
                                              today.day,
                                              23,
                                              55,
                                            );
                                            slot = bump.isAfter(lateCap)
                                                ? lateCap
                                                : bump;
                                          } else {
                                            slot = DateTime(
                                              today.year,
                                              today.month,
                                              today.day,
                                              (now.hour + 1).clamp(9, 21),
                                              0,
                                            );
                                          }
                                          await widget.controller
                                              .triageInboxItem(
                                            current,
                                            scheduleStart: slot,
                                          );
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context)
                                              .clearSnackBars();
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Scheduled "${current.title}" for today at ${DateFormat('HH:mm').format(slot)}.',
                                              ),
                                              action: SnackBarAction(
                                                label: 'Undo',
                                                onPressed: () => widget
                                                    .controller
                                                    .saveItem(current),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: ClayButton(
                                        label: 'Tomorrow',
                                        icon: LucideIcons.calendarPlus,
                                        color: p.deadline,
                                        compact: true,
                                        onPressed: () async {
                                          SoundHaptics.checkDone();
                                          final due = DateTime(
                                            today.year,
                                            today.month,
                                            today.day + 1,
                                            18,
                                            0,
                                          );
                                          await widget.controller
                                              .triageInboxItem(
                                            current,
                                            dueAt: due,
                                          );
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context)
                                              .clearSnackBars();
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Moved "${current.title}" to tomorrow.',
                                              ),
                                              action: SnackBarAction(
                                                label: 'Undo',
                                                onPressed: () => widget
                                                    .controller
                                                    .saveItem(current),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ClayButton(
                                        label: 'Pick Time',
                                        icon: LucideIcons.clock,
                                        color: p.claySurfaceElevated,
                                        textColor: p.textPrimary,
                                        compact: true,
                                        onPressed: () =>
                                            _pickCustomDateTime(current),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: ClayButton(
                                        label: 'Archive',
                                        icon: LucideIcons.archive,
                                        color: p.claySurfaceElevated,
                                        textColor: p.textSecondary,
                                        compact: true,
                                        onPressed: () async {
                                          SoundHaptics.tap();
                                          await widget.controller
                                              .triageInboxItem(
                                            current,
                                            archive: true,
                                          );
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context)
                                              .clearSnackBars();
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Archived "${current.title}".',
                                              ),
                                              action: SnackBarAction(
                                                label: 'Undo',
                                                onPressed: () => widget
                                                    .controller
                                                    .saveItem(current),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    ClayIconButton(
                                      icon: LucideIcons.trash2,
                                      tooltip: 'Delete thought',
                                      size: 40,
                                      iconColor: p.danger,
                                      onPressed: () async {
                                        SoundHaptics.tap();
                                        await widget.controller
                                            .deleteItem(current.id);
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context)
                                            .clearSnackBars();
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Deleted "${current.title}".',
                                            ),
                                            action: SnackBarAction(
                                              label: 'Undo',
                                              onPressed: () => widget.controller
                                                  .restoreSoftDeleted(current),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                  ),

                  if (inbox.length > 1) ...[
                    const SizedBox(height: 22),
                    Text(
                      'Queued Next (${inbox.length - 1})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 10),
                    ...inbox.skip(1).map(
                          (item) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Builder(
                              builder: (rowCtx) => ClayCard(
                                borderRadius: 20,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                onTap: () => ClayMorphRoute.pushFromContext<void>(
                                  originContext: rowCtx,
                                  sourceColor: p.claySurface,
                                  sourceRadius: 20,
                                  builder: (_) => ItemDetailScreen(
                                    controller: widget.controller,
                                    itemId: item.id,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(LucideIcons.circleDot,
                                        size: 14, color: p.accent),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        item.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall,
                                      ),
                                    ),
                                    Icon(
                                      LucideIcons.chevronRight,
                                      size: 15,
                                      color: p.textMuted,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                  ],
                ],
              );

        if (widget.embeddedInShell) return listBody;
        return Scaffold(
          body: AmbientMeshBackground(
            child: SafeArea(child: listBody),
          ),
        );
      },
    );
  }
}
