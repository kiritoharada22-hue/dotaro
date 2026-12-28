import 'dart:async';
import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:uuid/uuid.dart';

import '../domain/life_os_models.dart';
import '../domain/models.dart';
import '../services/run_route_service.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import '../widgets/life_os_shared.dart';

/// World 6 — VAULT (`Notes` · `Money` · `Shelf` · `Circle` · `Tools`)
/// - Porcelain Notes & Checklists (1-tap checklist line -> real Today Dot)
/// - Money Spaces (Daily Spend Pulse, Ceramic Savings Jars, Subscription Radar,
///   optional 4-digit Ceramic PIN Lock)
/// - Media Shelf (Books + Live Reading Session Timer, Watchlist, Places, Games)
/// - Circle (People, Birthdays & Gift Ideas, 1-tap Caught Up)
/// - Everyday Ceramic Toolbox (Decision Spinner / Coin Flip, Bill & Tip
///   Splitter, Live World Clocks, Unit Converter)
class VaultWorldScreen extends StatelessWidget {
  const VaultWorldScreen({super.key, required this.controller});

  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final los = controller.lifeOs;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, los]),
      builder: (context, _) {
        const tabs = ['Notes', 'Money', 'Shelf', 'Circle', 'Tools'];
        final rawSub = los.activeSubtabFor(DotaroWorld.vault);
        final active = tabs.contains(rawSub) ? rawSub : 'Notes';

        return Column(
          children: [
            WorldStudioHeader(
              controller: controller,
              world: DotaroWorld.vault,
              headline: 'Personal Vault',
              subtabs: tabs,
              activeSubtab: active,
              onSelectSubtab: (s) => los.setSubtab(DotaroWorld.vault, s),
            ),
            Expanded(
              child: switch (active) {
                'Money' => los.isMoneyLocked
                    ? CeramicPinGate(
                        title: 'Money Spaces',
                        onUnlock: (pin) => los.verifyPin(pin, forMoney: true),
                      )
                    : _MoneySpacesTab(controller: controller),
                'Shelf' => _MediaShelfTab(controller: controller),
                'Circle' => _CirclePeopleTab(controller: controller),
                'Tools' => const _CeramicToolboxTab(),
                _ => _PorcelainNotesTab(controller: controller),
              },
            ),
          ],
        );
      },
    );
  }
}

// =============================================================================
// 1. PORCELAIN NOTES & CHECKLISTS (1-TAP SEND BULLET TO TODAY)
// =============================================================================
class _PorcelainNotesTab extends StatelessWidget {
  const _PorcelainNotesTab({required this.controller});
  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = controller.lifeOs;
    final sorted = List<PorcelainNote>.from(los.notes)
      ..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 136),
      children: [
        ClayButton(
          label: 'New Porcelain Note or Checklist',
          icon: LucideIcons.plus,
          color: const Color(0xFF249BB3),
          expanded: true,
          onPressed: () => _openAddNoteDialog(context),
        ),
        const SizedBox(height: 14),
        if (sorted.isEmpty)
          ClayCard(
            borderRadius: 24,
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                Icon(LucideIcons.stickyNote, size: 32, color: p.textMuted),
                const SizedBox(height: 10),
                Text(
                  'Your Porcelain Note Drawer is clean',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Capture ideas, packing lists, or book excerpts — tap the arrow on any checklist line to send it straight into Today.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          )
        else
          ...sorted.map(
            (note) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ClayCard(
                borderRadius: 24,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (note.pinned) ...[
                          Icon(LucideIcons.pin, size: 14, color: p.schedule),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            note.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Edit note',
                          onPressed: () =>
                              _openAddNoteDialog(context, existing: note),
                          icon: Icon(
                            LucideIcons.pencil,
                            size: 15,
                            color: p.textMuted,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: note.pinned ? 'Unpin' : 'Pin',
                          onPressed: () => los.toggleNotePin(note.id),
                          icon: Icon(
                            LucideIcons.pin,
                            size: 16,
                            color: note.pinned ? p.schedule : p.textMuted,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Delete note',
                          onPressed: () async {
                            if (await confirmDotaroDelete(
                              context,
                              title: 'Delete "${note.title}"?',
                              message: 'This note and its checklist will be permanently deleted.',
                            )) {
                              await los.deleteNote(note.id);
                            }
                          },
                          icon: Icon(
                            LucideIcons.trash2,
                            size: 15,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                    if (note.body.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        note.body,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                    if (note.checklist.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      ...List.generate(note.checklist.length, (i) {
                        final line = note.checklist[i];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              GestureDetector(
                                onTap: () =>
                                    los.toggleNoteChecklistLine(note.id, i),
                                child: Icon(
                                  line.done
                                      ? LucideIcons.checkCircle2
                                      : LucideIcons.circle,
                                  size: 18,
                                  color: line.done ? p.routine : p.textMuted,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  line.text,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        decoration: line.done
                                            ? TextDecoration.lineThrough
                                            : null,
                                      ),
                                ),
                              ),
                              Tooltip(
                                message: 'Send to Today Inbox',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () async {
                                    SoundHaptics.tap();
                                    await controller
                                        .captureInboxThought(line.text);
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Sent "${line.text}" to Today Inbox.',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(5),
                                    child: Icon(
                                      LucideIcons.arrowUpRight,
                                      size: 15,
                                      color: p.schedule,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  void _openAddNoteDialog(BuildContext context, {PorcelainNote? existing}) {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final bodyCtrl = TextEditingController(text: existing?.body ?? '');
    final checksCtrl = TextEditingController(
      text: existing == null
          ? ''
          : existing.checklist.map((c) => c.text).join('\n'),
    );
    String? errorMsg;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(existing == null ? 'New Porcelain Note' : 'Edit Note'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    hintText: 'Weekend Packing List',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: checksCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Checklist lines (one per line)',
                    hintText: 'Passport\nRunning shoes\nCharger',
                  ),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMsg!,
                    style: TextStyle(
                      color: Theme.of(ctx).colorScheme.error,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final lines = checksCtrl.text
                    .split('\n')
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList();
                if (titleCtrl.text.trim().isEmpty &&
                    bodyCtrl.text.trim().isEmpty &&
                    lines.isEmpty) {
                  setS(() => errorMsg = 'Enter a title, note, or checklist line.');
                  return;
                }
                if (existing == null) {
                  controller.lifeOs.addNote(
                    title: titleCtrl.text,
                    body: bodyCtrl.text,
                    checklistLines: lines,
                  );
                } else {
                  final prevDone = {
                    for (final c in existing.checklist) c.text: c.done,
                  };
                  controller.lifeOs.updateNote(
                    existing.copyWith(
                      title: titleCtrl.text.trim().isEmpty
                          ? 'Quick Note'
                          : titleCtrl.text.trim(),
                      body: bodyCtrl.text.trim(),
                      checklist: lines
                          .map((t) => NoteCheckLine(text: t, done: prevDone[t] ?? false))
                          .toList(),
                    ),
                  );
                }
                Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        titleCtrl.dispose();
        bodyCtrl.dispose();
        checksCtrl.dispose();
      });
    });
  }
}

// =============================================================================
// 2. MONEY SPACES (EXPENSE TRACKER + BILL DEADLINES + SAVINGS JARS + SUBS)
// =============================================================================
class _MoneySpacesTab extends StatelessWidget {
  const _MoneySpacesTab({required this.controller});
  final TempoController controller;

  static const _uuid = Uuid();

  Color _categoryColor(String cat, TempoPalette p) => switch (cat) {
        'Bills' || 'Rent' || 'Utilities' || 'Internet' || 'Card' || 'Insurance' =>
          p.deadline,
        'Food' || 'Coffee' => p.sunshine,
        'Transit' => const Color(0xFF249BB3),
        'Health' => p.routine,
        'Shopping' => p.accent,
        _ => p.schedule,
      };

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = controller.lifeOs;
    final cur = los.prefs.currencySymbol;
    final budget = los.prefs.dailyBudget;
    final ratio = budget <= 0 ? 0.0 : (los.todaySpend / budget).clamp(0.0, 1.0);
    final overBudget = los.todaySpend > budget;

    final unpaidBills = los.unpaidBillsSorted;
    final paidBills = los.bills.where((b) => b.paid).toList();
    final catMap = los.monthSpendByCategory;
    final monthTotal = los.monthSpend;

    final sortedSubs = List<SubscriptionRadarItem>.from(los.subscriptions)
      ..sort((a, b) => a.daysUntilRenewal().compareTo(b.daysUntilRenewal()));
    final monthlySubTotal =
        los.subscriptions.fold<double>(0, (s, e) => s + e.amount);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 136),
      children: [
        // 1. Daily Spend Pulse + Budget & Currency Quick Config
        ClayCard(
          borderRadius: 28,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const ClaySculpture(
                    assetName: 'vault_jar.png',
                    fallbackIcon: LucideIcons.wallet,
                    fallbackColor: Color(0xFF249BB3),
                    size: 56,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$cur${los.todaySpend.toStringAsFixed(2)}',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        Text(
                          'Today · limit $cur${budget.toStringAsFixed(0)} · month $cur${monthTotal.toStringAsFixed(0)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  ClayIconButton(
                    icon: LucideIcons.slidersHorizontal,
                    tooltip: 'Budget & Currency',
                    size: 36,
                    onPressed: () => _budgetConfigDialog(context),
                  ),
                  if (los.prefs.lockMoney &&
                      (los.prefs.pinCode?.length ?? 0) == 4) ...[
                    const SizedBox(width: 6),
                    ClayIconButton(
                      icon: LucideIcons.lock,
                      tooltip: 'Lock Money',
                      size: 36,
                      onPressed: () => los.lockPrivateTabs(),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 8,
                  backgroundColor: p.clayWell,
                  valueColor: AlwaysStoppedAnimation(
                    overBudget ? p.danger : const Color(0xFF249BB3),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ClayButton(
                      label: 'Expense',
                      icon: LucideIcons.plus,
                      color: const Color(0xFF249BB3),
                      compact: true,
                      expanded: true,
                      onPressed: () => _logExpenseDialog(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ClayButton(
                      label: 'Add Bill',
                      icon: LucideIcons.calendarClock,
                      color: p.deadline,
                      compact: true,
                      expanded: true,
                      onPressed: () => _addBillDialog(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. BILL DEADLINES (Due Dates + Urgency Badges + 1-Tap Mark Paid + Alert Sync!)
        Row(
          children: [
            Expanded(
              child: Text(
                unpaidBills.isEmpty
                    ? 'Bill Deadlines'
                    : 'Bill Deadlines ($cur${los.upcomingUnpaidBillsTotal.toStringAsFixed(0)} due)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ClayChip(
              label: 'New Bill',
              icon: LucideIcons.plus,
              selected: false,
              color: p.deadline,
              onTap: () => _addBillDialog(context),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (unpaidBills.isEmpty && paidBills.isEmpty)
          ClayCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(16),
            child: Text(
              'Track rent, utilities, Wi-Fi, or credit card bill due dates. Sync bills to Today Deadlines for push reminders, and tap Mark Paid to log the expense automatically.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else ...[
          ...unpaidBills.map((bill) {
            final days = bill.daysUntilDue();
            final urgentColor = days < 0
                ? p.danger
                : (days <= 3 ? p.deadline : p.schedule);
            final dueBadge = days < 0
                ? 'Overdue ${-days}d'
                : (days == 0
                    ? 'Due today'
                    : (days == 1 ? 'Due tomorrow' : 'In ${days}d'));
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ClayCard(
                borderRadius: 22,
                accentColor: days <= 3 ? urgentColor : null,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: urgentColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            bill.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: urgentColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            dueBadge,
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: urgentColor,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${bill.category} · ${DateFormat('EEE, d MMM').format(bill.dueDate)}${bill.recurringMonthly ? ' · Monthly' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        Text(
                          '$cur${bill.amount.toStringAsFixed(2)}',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: urgentColor),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: ClayButton(
                              label: bill.recurringMonthly
                                  ? 'Mark Paid · Next Mo'
                                  : 'Mark Paid',
                              icon: LucideIcons.check,
                              color: p.routine,
                              compact: true,
                              onPressed: () async {
                                final paidBill =
                                    await los.markBillPaid(bill.id);
                                if (paidBill?.linkedDeadlineId != null) {
                                  final linked = controller.items
                                      .where((i) =>
                                          i.id == paidBill!.linkedDeadlineId)
                                      .firstOrNull;
                                  if (linked != null) {
                                    await controller.setItemDoneExplicit(
                                      linked,
                                      done: true,
                                      skipLinkedBillSync: true,
                                    );
                                  }
                                }
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        bill.recurringMonthly
                                            ? 'Paid "${bill.title}" · logged expense & rolled to next month (+10 Clay)'
                                            : 'Paid "${bill.title}" & logged expense (+10 Clay)',
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Delete bill',
                          onPressed: () async {
                            if (!await confirmDotaroDelete(
                              context,
                              title: 'Delete "${bill.title}" bill?',
                              message:
                                  'Removes this bill deadline and its synced alert.',
                            )) {
                              return;
                            }
                            if (bill.linkedDeadlineId != null) {
                              await controller.deleteItem(bill.linkedDeadlineId!);
                            }
                            await los.deleteBillDeadline(bill.id);
                          },
                          icon: Icon(
                            LucideIcons.trash2,
                            size: 15,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
          if (paidBills.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${paidBills.length} one-off bill${paidBills.length == 1 ? '' : 's'} paid',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: p.routine,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
        ],
        const SizedBox(height: 16),

        // 3. Monthly Expense Breakdown by Category
        if (catMap.isNotEmpty) ...[
          ClayCard(
            borderRadius: 24,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'This Month by Category',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$cur${monthTotal.toStringAsFixed(2)}',
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(color: const Color(0xFF249BB3)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ...catMap.entries.take(6).map((entry) {
                  final frac = monthTotal <= 0
                      ? 0.0
                      : (entry.value / monthTotal).clamp(0.0, 1.0);
                  final col = _categoryColor(entry.key, p);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.key,
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                            ),
                            Text(
                              '$cur${entry.value.toStringAsFixed(2)} (${(frac * 100).round()}%)',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: frac,
                            minHeight: 6,
                            backgroundColor: p.clayWell,
                            valueColor: AlwaysStoppedAnimation(col),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // 4. Recent Expenses (with instant delete)
        if (los.expenses.isNotEmpty) ...[
          Text(
            'Recent Expenses (${los.expenses.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          ...los.expenses.take(10).map(
                (e) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ClayCard(
                    borderRadius: 18,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _categoryColor(e.category, p),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                '${e.category} · ${DateFormat('d MMM, HH:mm').format(e.timestamp)}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '-$cur${e.amount.toStringAsFixed(2)}',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                color: p.deadline,
                              ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Delete expense',
                          onPressed: () async {
                            if (await confirmDotaroDelete(
                              context,
                              title: 'Delete "${e.title}"?',
                              message: 'Remove this expense entry?',
                            )) {
                              await los.deleteExpense(e.id);
                            }
                          },
                          icon: Icon(
                            LucideIcons.x,
                            size: 14,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          const SizedBox(height: 16),
        ],

        // 5. Ceramic Savings Jars
        Row(
          children: [
            Expanded(
              child: Text(
                'Ceramic Savings Jars',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ClayChip(
              label: 'New Jar',
              icon: LucideIcons.plus,
              selected: false,
              color: p.schedule,
              onTap: () => _addJarDialog(context),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (los.savingsJars.isEmpty)
          ClayCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(16),
            child: Text(
              'Create a savings jar for a trip, camera lens, or rainy-day fund and top it up in 1 tap.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          ...los.savingsJars.map((jar) {
            final col = Color(jar.accentHex);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ClayCard(
                borderRadius: 22,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            jar.title,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        Text(
                          '$cur${jar.saved.toStringAsFixed(0)} / $cur${jar.target.toStringAsFixed(0)}',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(color: col, fontWeight: FontWeight.w800),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Delete jar',
                          onPressed: () async {
                            if (await confirmDotaroDelete(
                              context,
                              title: 'Delete "${jar.title}" jar?',
                              message: 'Remove this savings jar and its tracked balance?',
                            )) {
                              await los.deleteSavingsJar(jar.id);
                            }
                          },
                          icon: Icon(
                            LucideIcons.trash2,
                            size: 14,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: jar.progress,
                        minHeight: 7,
                        backgroundColor: p.clayWell,
                        valueColor: AlwaysStoppedAnimation(col),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ClayChip(
                          label: '+${cur}10',
                          selected: false,
                          color: col,
                          onTap: () => los.topUpSavingsJar(jar.id, 10),
                        ),
                        ClayChip(
                          label: '+${cur}50',
                          selected: false,
                          color: col,
                          onTap: () => los.topUpSavingsJar(jar.id, 50),
                        ),
                        if (jar.saved > 0)
                          ClayChip(
                            label: '-${cur}10',
                            selected: false,
                            color: p.deadline,
                            onTap: () => los.topUpSavingsJar(jar.id, -10),
                          ),
                        ClayChip(
                          label: 'Custom',
                          selected: false,
                          color: p.textSecondary,
                          onTap: () => _customJarAmountDialog(context, jar, cur),
                        ),
                        Text(
                          '${(jar.progress * 100).round()}%',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 16),

        // 6. Subscription Radar
        Row(
          children: [
            Expanded(
              child: Text(
                'Subscription Radar ($cur${monthlySubTotal.toStringAsFixed(0)}/mo)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ClayChip(
              label: 'Add Sub',
              icon: LucideIcons.plus,
              selected: false,
              color: p.deadline,
              onTap: () => _addSubDialog(context),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (sortedSubs.isEmpty)
          ClayCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(16),
            child: Text(
              'Track recurring subscriptions so renewal dates never surprise you.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          ...sortedSubs.map((sub) {
            final days = sub.daysUntilRenewal();
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ClayCard(
                borderRadius: 20,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sub.name,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            days == 0
                                ? 'Renews today'
                                : 'Renews in $days days (day ${sub.billingDay})',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: days <= 3 ? p.deadline : p.textMuted,
                                ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '$cur${sub.amount.toStringAsFixed(2)}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Delete subscription',
                      onPressed: () async {
                        if (await confirmDotaroDelete(
                          context,
                          title: 'Delete "${sub.name}"?',
                          message: 'Remove this recurring subscription?',
                        )) {
                          await los.deleteSubscription(sub.id);
                        }
                      },
                      icon: Icon(LucideIcons.x, size: 15, color: p.textMuted),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  void _budgetConfigDialog(BuildContext context) {
    final los = controller.lifeOs;
    final budgetCtrl =
        TextEditingController(text: los.prefs.dailyBudget.toStringAsFixed(0));
    var symbol = los.prefs.currencySymbol;
    String? errorMsg;
    const symbols = ['\$', 'Rp', '€', '£', '¥', 'S\$', 'RM'];
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Budget & Currency'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: budgetCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Daily spend limit'),
              ),
              if (errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  errorMsg!,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.error,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text('Currency', style: Theme.of(ctx).textTheme.labelMedium),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: symbols
                    .map(
                      (s) => ChoiceChip(
                        label: Text(s),
                        selected: symbol == s,
                        onSelected: (_) => setS(() => symbol = s),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final nextBudget = double.tryParse(budgetCtrl.text.trim());
                if (nextBudget == null || nextBudget <= 0) {
                  setS(() => errorMsg = 'Enter a daily budget > 0.');
                  return;
                }
                los.updatePrefs(
                  los.prefs.copyWith(
                    dailyBudget: nextBudget,
                    currencySymbol: symbol,
                  ),
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), budgetCtrl.dispose);
    });
  }

  void _customJarAmountDialog(BuildContext context, SavingsJar jar, String cur) {
    final amtCtrl = TextEditingController();
    String? errorMsg;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Update "${jar.title}"'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: amtCtrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Amount ($cur · negative to withdraw)',
                  hintText: 'e.g. 120 or -25',
                ),
              ),
              if (errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  errorMsg!,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.error,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final delta = double.tryParse(amtCtrl.text.trim());
                if (delta == null || delta == 0) {
                  setS(() => errorMsg = 'Enter a non-zero amount.');
                  return;
                }
                controller.lifeOs.topUpSavingsJar(jar.id, delta);
                Navigator.of(ctx).pop();
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), amtCtrl.dispose);
    });
  }

  void _addBillDialog(BuildContext context) {
    final titleCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    var category = 'Bills';
    var dueDate = DateTime.now().add(const Duration(days: 5));
    var recurringMonthly = true;
    var syncToDeadlines = true;
    String? errorMsg;
    const cats = ['Bills', 'Rent', 'Utilities', 'Internet', 'Card', 'Insurance'];

    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Bill Deadline'),
          content: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Bill name',
                    hintText: 'Electricity / Rent / Wi-Fi / Credit Card',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amtCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Amount due'),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    errorMsg!,
                    style: TextStyle(
                      color: Theme.of(ctx).colorScheme.error,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      useRootNavigator: false,
                      initialDate: dueDate,
                      firstDate: DateTime.now().subtract(const Duration(days: 30)),
                      lastDate: DateTime.now().add(const Duration(days: 1095)),
                    );
                    if (picked != null && ctx.mounted) {
                      setS(() => dueDate = DateTime(
                            picked.year,
                            picked.month,
                            picked.day,
                            18,
                            0,
                          ));
                    }
                  },
                  icon: const Icon(LucideIcons.calendar, size: 15),
                  label: Text(
                    'Due: ${DateFormat('EEE, d MMM yyyy').format(dueDate)}',
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: cats
                      .map(
                        (c) => ChoiceChip(
                          label: Text(c),
                          selected: category == c,
                          onSelected: (_) => setS(() => category = c),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Repeats monthly',
                        style: Theme.of(ctx).textTheme.bodyMedium,
                      ),
                    ),
                    Switch.adaptive(
                      value: recurringMonthly,
                      onChanged: (v) => setS(() => recurringMonthly = v),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sync to Deadlines & Alerts',
                            style: Theme.of(ctx).textTheme.bodyMedium,
                          ),
                          Text(
                            'Adds Dynamic Island & Countdown alerts',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: syncToDeadlines,
                      onChanged: (v) => setS(() => syncToDeadlines = v),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final title = titleCtrl.text.trim();
                final amt = double.tryParse(amtCtrl.text.trim()) ?? 0;
                if (title.isEmpty || amt <= 0) {
                  setS(() => errorMsg = 'Enter both a bill name and amount > 0.');
                  return;
                }

                String? linkedId;
                if (syncToDeadlines) {
                  final cur = controller.lifeOs.prefs.currencySymbol;
                  final now = DateTime.now();
                  linkedId = _uuid.v4();
                  await controller.saveItem(
                    TempoItemModel(
                      id: linkedId,
                      type: ItemType.deadline,
                      title: 'Pay $title ($cur${amt.toStringAsFixed(0)})',
                      dueAt: DateTime(
                        dueDate.year,
                        dueDate.month,
                        dueDate.day,
                        18,
                        0,
                      ),
                      priority: ItemPriority.high,
                      tag: 'personal',
                      repeatRule: recurringMonthly
                          ? const RepeatRule(frequency: RepeatFrequency.monthly)
                          : const RepeatRule(),
                      updatedAt: now,
                    ),
                  );
                }

                await controller.lifeOs.addBillDeadline(
                  title: title,
                  amount: amt,
                  dueDate: dueDate,
                  category: category,
                  recurringMonthly: recurringMonthly,
                  linkedDeadlineId: linkedId,
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save Bill'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        titleCtrl.dispose();
        amtCtrl.dispose();
      });
    });
  }

  void _logExpenseDialog(BuildContext context) {
    final titleCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    var category = 'Food';
    String? errorMsg;
    const cats = ['Food', 'Coffee', 'Bills', 'Transit', 'Shopping', 'Health', 'Fun'];
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Log Expense'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Item',
                  hintText: 'Matcha & croissant',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amtCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount'),
              ),
              if (errorMsg != null) ...[
                const SizedBox(height: 6),
                Text(
                  errorMsg!,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.error,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: cats
                    .map(
                      (c) => ChoiceChip(
                        label: Text(c),
                        selected: category == c,
                        onSelected: (_) => setS(() => category = c),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final val = double.tryParse(amtCtrl.text.trim()) ?? 0;
                if (val <= 0) {
                  setS(() => errorMsg = 'Enter an expense amount > 0.');
                  return;
                }
                controller.lifeOs.logExpense(
                  title: titleCtrl.text,
                  amount: val,
                  category: category,
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Log'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        titleCtrl.dispose();
        amtCtrl.dispose();
      });
    });
  }

  void _addJarDialog(BuildContext context) {
    final titleCtrl = TextEditingController();
    final targetCtrl = TextEditingController(text: '500');
    String? errorMsg;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New Savings Jar'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Goal',
                  hintText: 'Kyoto Autumn Trip',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: targetCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Target amount'),
              ),
              if (errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  errorMsg!,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.error,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final target = double.tryParse(targetCtrl.text.trim()) ?? 0;
                if (titleCtrl.text.trim().isEmpty || target <= 0) {
                  setS(() => errorMsg = 'Enter a jar name and target amount > 0.');
                  return;
                }
                controller.lifeOs.addSavingsJar(titleCtrl.text, target);
                Navigator.of(ctx).pop();
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        titleCtrl.dispose();
        targetCtrl.dispose();
      });
    });
  }

  void _addSubDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    final dayCtrl = TextEditingController(text: '1');
    String? errorMsg;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Subscription'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Service name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amtCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Monthly amount'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dayCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Billing day (1-31)'),
              ),
              if (errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  errorMsg!,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.error,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final amt = double.tryParse(amtCtrl.text.trim()) ?? 0;
                final day = int.tryParse(dayCtrl.text.trim()) ?? 0;
                if (nameCtrl.text.trim().isEmpty || amt <= 0) {
                  setS(() => errorMsg = 'Enter a service name and amount > 0.');
                  return;
                }
                if (day < 1 || day > 31) {
                  setS(() => errorMsg = 'Billing day must be between 1 and 31.');
                  return;
                }
                controller.lifeOs.addSubscription(
                  name: nameCtrl.text,
                  amount: amt,
                  billingDay: day,
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        nameCtrl.dispose();
        amtCtrl.dispose();
        dayCtrl.dispose();
      });
    });
  }
}

// =============================================================================
// 3. MEDIA SHELF (BOOKS + LIVE READING TIMER + WATCHLIST + PLACES + GAMES)
// =============================================================================
class _MediaShelfTab extends StatefulWidget {
  const _MediaShelfTab({required this.controller});
  final TempoController controller;

  @override
  State<_MediaShelfTab> createState() => _MediaShelfTabState();
}

class _MediaShelfTabState extends State<_MediaShelfTab> {
  ShelfCategory? _filter;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = widget.controller.lifeOs;
    final items = _filter == null
        ? los.shelfItems
        : los.shelfItems.where((s) => s.category == _filter).toList();
    final readingItem = los.readingShelfItemId == null
        ? null
        : los.shelfItems
            .where((s) => s.id == los.readingShelfItemId)
            .firstOrNull;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 136),
      children: [
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const ClaySculpture(
                assetName: 'vault_shelf.png',
                fallbackIcon: LucideIcons.bookOpen,
                fallbackColor: Color(0xFF6661E8),
                size: 54,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Personal Media Shelf',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      'Books with live reading timer, movies, places & games',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              ClayIconButton(
                icon: LucideIcons.plus,
                tooltip: 'Add to Shelf',
                filled: true,
                color: p.schedule,
                onPressed: () => _addShelfDialog(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Live Book Reading Session Card
        if (readingItem != null) ...[
          ClayCard(
            borderRadius: 24,
            surfaceColor: p.scheduleCard,
            accentColor: p.schedule,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(LucideIcons.bookOpen, color: p.schedule),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Reading · ${readingItem.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      ValueListenableBuilder<int>(
                        valueListenable: los.liveTickNotifier,
                        builder: (context, _, _) => Text(
                          RunRouteService.formatDuration(los.readingSessionSec),
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                color: p.schedule,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
                ClayButton(
                  label: 'Finish',
                  color: p.routine,
                  compact: true,
                  onPressed: () => _finishReadingDialog(context, readingItem),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Filter Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ClayChip(
                label: 'All',
                selected: _filter == null,
                color: p.schedule,
                onTap: () => setState(() => _filter = null),
              ),
              const SizedBox(width: 8),
              ...ShelfCategory.values.map(
                (cat) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ClayChip(
                    label: cat.label,
                    selected: _filter == cat,
                    color: p.schedule,
                    onTap: () => setState(() => _filter = cat),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (items.isEmpty)
          ClayCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(18),
            child: Text(
              'Tap + to save a book you are reading, a film to watch, a cafe to visit, or a game in progress.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          ...items.map((item) {
            final isBook = item.category == ShelfCategory.book;
            final unit = isBook ? 'p' : '%';
            final readMins = (item.readingSeconds / 60).round();
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ClayCard(
                borderRadius: 22,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: p.clayWell,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            item.category.label,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        Text(
                          '${item.progress}/${item.total}$unit',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Edit item',
                          onPressed: () =>
                              _addShelfDialog(context, existing: item),
                          icon: Icon(
                            LucideIcons.pencil,
                            size: 13,
                            color: p.textMuted,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Delete item',
                          onPressed: () async {
                            if (await confirmDotaroDelete(
                              context,
                              title: 'Delete "${item.title}"?',
                              message: 'Remove this item from your Media Shelf?',
                            )) {
                              await los.deleteShelfItem(item.id);
                            }
                          },
                          icon: Icon(
                            LucideIcons.trash2,
                            size: 14,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: item.ratio,
                        minHeight: 6,
                        backgroundColor: p.clayWell,
                        valueColor: AlwaysStoppedAnimation(p.schedule),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        // 1-5 Star Rating
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var star = 1; star <= 5; star++)
                              GestureDetector(
                                onTap: () => los.updateShelfItem(
                                  item.copyWith(rating: star),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 3),
                                  child: Icon(
                                    LucideIcons.star,
                                    size: 15,
                                    color: star <= item.rating
                                        ? p.sunshine
                                        : p.textMuted.withValues(alpha: 0.35),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isBook && los.readingShelfItemId != item.id)
                              ClayChip(
                                label: readMins > 0
                                    ? 'Read (${readMins}m)'
                                    : 'Read Timer',
                                icon: LucideIcons.play,
                                selected: false,
                                color: p.schedule,
                                onTap: () => los.startReadingSession(item.id),
                              ),
                            if (item.progress > 0) ...[
                              const SizedBox(width: 6),
                              ClayIconButton(
                                icon: LucideIcons.minus,
                                tooltip: 'Step back progress',
                                size: 32,
                                onPressed: () => los.updateShelfItem(
                                  item.copyWith(
                                    progress: (item.progress - (isBook ? 10 : 20))
                                        .clamp(0, item.total),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(width: 6),
                            ClayIconButton(
                              icon: LucideIcons.plus,
                              tooltip: 'Advance progress',
                              size: 32,
                              onPressed: () => los.updateShelfItem(
                                item.copyWith(
                                  progress: (item.progress + (isBook ? 10 : 20))
                                      .clamp(0, item.total),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  void _finishReadingDialog(BuildContext context, ShelfItem item) {
    final pagesCtrl = TextEditingController(text: '12');
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: Text('Finished reading "${item.title}"?'),
        content: TextField(
          controller: pagesCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Pages read this session'),
        ),
        actions: [
          TextButton(
            onPressed: () {
              widget.controller.lifeOs.stopReadingSession(pagesReadDelta: 0);
              Navigator.of(ctx).pop();
            },
            child: const Text('Save Time Only'),
          ),
          FilledButton(
            onPressed: () {
              final pages = int.tryParse(pagesCtrl.text.trim()) ?? 0;
              widget.controller.lifeOs.stopReadingSession(pagesReadDelta: pages);
              Navigator.of(ctx).pop();
            },
            child: const Text('Save (+10 Clay)'),
          ),
        ],
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), pagesCtrl.dispose);
    });
  }

  void _addShelfDialog(BuildContext context, {ShelfItem? existing}) {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final totalCtrl = TextEditingController(
      text: existing != null ? '${existing.total}' : '240',
    );
    var cat = existing?.category ?? ShelfCategory.book;
    String? errorMsg;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(existing == null ? 'Add to Shelf' : 'Edit Shelf Item'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: ShelfCategory.values
                    .map(
                      (c) => ChoiceChip(
                        label: Text(c.label),
                        selected: cat == c,
                        onSelected: (_) => setS(() {
                          cat = c;
                          if (existing == null) {
                            totalCtrl.text =
                                c == ShelfCategory.book ? '240' : '100';
                          }
                        }),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: totalCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: cat == ShelfCategory.book
                      ? 'Total pages'
                      : 'Total progress units',
                ),
              ),
              if (errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  errorMsg!,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.error,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final total = int.tryParse(totalCtrl.text.trim()) ?? 0;
                if (titleCtrl.text.trim().isEmpty || total <= 0) {
                  setS(() => errorMsg = 'Enter a title and total > 0.');
                  return;
                }
                if (existing == null) {
                  widget.controller.lifeOs.addShelfItem(
                    title: titleCtrl.text,
                    category: cat,
                    total: total,
                  );
                } else {
                  widget.controller.lifeOs.updateShelfItem(
                    existing.copyWith(
                      title: titleCtrl.text.trim(),
                      category: cat,
                      total: total,
                      progress: existing.progress.clamp(0, total),
                    ),
                  );
                }
                Navigator.of(ctx).pop();
              },
              child: Text(existing == null ? 'Add' : 'Save'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        titleCtrl.dispose();
        totalCtrl.dispose();
      });
    });
  }
}

// =============================================================================
// 4. CIRCLE (FRIENDS & FAMILY BIRTHDAYS, GIFT IDEAS & CATCH-UPS)
// =============================================================================
class _CirclePeopleTab extends StatelessWidget {
  const _CirclePeopleTab({required this.controller});
  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = controller.lifeOs;
    final people = List<CirclePerson>.from(los.circlePeople)
      ..sort((a, b) => a.daysUntilBirthday().compareTo(b.daysUntilBirthday()));

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 136),
      children: [
        ClayButton(
          label: 'Add Someone to Your Circle',
          icon: LucideIcons.heart,
          color: p.deadline,
          expanded: true,
          onPressed: () => _addPersonDialog(context),
        ),
        const SizedBox(height: 14),
        if (people.isEmpty)
          ClayCard(
            borderRadius: 24,
            padding: const EdgeInsets.all(20),
            child: Text(
              'Remember birthdays, gift ideas, and stay close to the people who matter most.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          ...people.map((person) {
            final days = person.daysUntilBirthday();
            final m = person.birthdayMonth.clamp(1, 12);
            final maxDayLeap = DateTime(2024, m + 1, 0).day;
            final bdayLabel = DateFormat('d MMM').format(
              DateTime(2024, m, person.birthdayDay.clamp(1, maxDayLeap)),
            );
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ClayCard(
                borderRadius: 22,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: p.deadline.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            person.name.isNotEmpty
                                ? person.name.characters.first.toUpperCase()
                                : '?',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(color: p.deadline),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                person.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                days == 0
                                    ? 'Birthday today ($bdayLabel)!'
                                    : 'Birthday $bdayLabel · in $days days',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: days <= 14
                                          ? p.deadline
                                          : p.textMuted,
                                    ),
                              ),
                              if (person.giftIdeas.isNotEmpty)
                                Text(
                                  'Gift idea: ${person.giftIdeas}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Edit person',
                          onPressed: () =>
                              _addPersonDialog(context, existing: person),
                          icon: Icon(
                            LucideIcons.pencil,
                            size: 14,
                            color: p.textMuted,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Remove from Circle',
                          onPressed: () async {
                            if (await confirmDotaroDelete(
                              context,
                              title: 'Remove "${person.name}"?',
                              message:
                                  'Removes this person, birthday reminder, and gift notes from Circle.',
                            )) {
                              await los.deleteCirclePerson(person.id);
                            }
                          },
                          icon: Icon(
                            LucideIcons.trash2,
                            size: 14,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: ClayChip(
                        label: 'Caught Up',
                        icon: LucideIcons.check,
                        selected: person.lastCaughtUp != null &&
                            DateTime.now()
                                    .difference(person.lastCaughtUp!)
                                    .inDays <=
                                7,
                        color: p.routine,
                        onTap: () => los.markCaughtUp(person.id),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  void _addPersonDialog(BuildContext context, {CirclePerson? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final monthCtrl = TextEditingController(
      text: existing != null ? '${existing.birthdayMonth}' : '6',
    );
    final dayCtrl = TextEditingController(
      text: existing != null ? '${existing.birthdayDay}' : '15',
    );
    final giftCtrl = TextEditingController(text: existing?.giftIdeas ?? '');
    String? errorMsg;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(existing == null ? 'Add to Circle' : 'Edit Circle Person'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: monthCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Month (1-12)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: dayCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Day (1-31)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: giftCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Gift ideas (optional)',
                    hintText: 'Ceramic pour-over dripper',
                  ),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMsg!,
                    style: TextStyle(
                      color: Theme.of(ctx).colorScheme.error,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                final month = int.tryParse(monthCtrl.text.trim()) ?? 0;
                final day = int.tryParse(dayCtrl.text.trim()) ?? 0;
                if (name.isEmpty) {
                  setS(() => errorMsg = 'Enter a name.');
                  return;
                }
                if (month < 1 || month > 12) {
                  setS(() => errorMsg = 'Month must be between 1 and 12.');
                  return;
                }
                final maxDayInMonth = DateTime(2024, month + 1, 0).day;
                if (day < 1 || day > maxDayInMonth) {
                  setS(
                    () => errorMsg =
                        'Day must be between 1 and $maxDayInMonth for month $month.',
                  );
                  return;
                }
                if (existing == null) {
                  controller.lifeOs.addCirclePerson(
                    name: name,
                    month: month,
                    day: day,
                    giftIdeas: giftCtrl.text,
                  );
                } else {
                  controller.lifeOs.updateCirclePerson(
                    existing.copyWith(
                      name: name,
                      birthdayMonth: month,
                      birthdayDay: day,
                      giftIdeas: giftCtrl.text.trim(),
                    ),
                  );
                }
                Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        nameCtrl.dispose();
        monthCtrl.dispose();
        dayCtrl.dispose();
        giftCtrl.dispose();
      });
    });
  }
}

// =============================================================================
// 5. EVERYDAY CERAMIC TOOLBOX (DECISION SPINNER + BILL SPLIT + WORLD CLOCKS + UNITS)
// =============================================================================
class _CeramicToolboxTab extends StatefulWidget {
  const _CeramicToolboxTab();

  @override
  State<_CeramicToolboxTab> createState() => _CeramicToolboxTabState();
}

class _CeramicToolboxTabState extends State<_CeramicToolboxTab> {
  // Decision Spinner
  final TextEditingController _optionsCtrl = TextEditingController(
    text: 'Ramen, Sushi, Pasta, Salad',
  );
  String _decisionResult = 'Tap Spin or Flip Coin';
  bool _spinning = false;

  // Bill & Tip Splitter
  final TextEditingController _billCtrl = TextEditingController(text: '64');
  int _tipPct = 15;
  int _splitPeople = 2;

  // Unit Converter
  final TextEditingController _unitCtrl = TextEditingController(text: '5');
  int _unitMode = 0; // 0=km->mi, 1=kg->lb, 2=C->F, 3=ml->oz

  // Live Clock Tick
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _optionsCtrl.dispose();
    _billCtrl.dispose();
    _unitCtrl.dispose();
    super.dispose();
  }

  Future<void> _spinOptions() async {
    final opts = _optionsCtrl.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (opts.isEmpty) return;
    SoundHaptics.tap();
    setState(() => _spinning = true);
    final rng = math.Random();
    for (var i = 0; i < 6; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 55));
      if (!mounted) return;
      setState(() => _decisionResult = opts[rng.nextInt(opts.length)]);
    }
    SoundHaptics.checkDone();
    setState(() => _spinning = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final bill = double.tryParse(_billCtrl.text.trim()) ?? 0;
    final totalBill = bill * (1 + _tipPct / 100.0);
    final perPerson = _splitPeople <= 0 ? totalBill : totalBill / _splitPeople;

    final rawUnit = double.tryParse(_unitCtrl.text.trim()) ?? 0;
    final (unitIn, unitOut, converted) = switch (_unitMode) {
      1 => ('kg', 'lb', rawUnit * 2.20462),
      2 => ('°C', '°F', rawUnit * 9 / 5 + 32),
      3 => ('ml', 'fl oz', rawUnit * 0.033814),
      _ => ('km', 'mi', rawUnit * 0.621371),
    };

    final utc = DateTime.now().toUtc();
    const cities = [
      ('Tokyo', 'Asia/Tokyo', 9),
      ('Jakarta', 'Asia/Jakarta', 7),
      ('London', 'Europe/London', 0),
      ('New York', 'America/New_York', -5),
      ('Sydney', 'Australia/Sydney', 10),
    ];

    (String timeStr, String offsetLabel) resolveCityClock(
      String ianaZone,
      int fallbackHrs,
    ) {
      try {
        final loc = tz.getLocation(ianaZone);
        final local = tz.TZDateTime.from(utc, loc);
        final offMins = local.timeZoneOffset.inMinutes;
        final sign = offMins >= 0 ? '+' : '-';
        final absHrs = offMins.abs() ~/ 60;
        final remMins = offMins.abs() % 60;
        final offStr = remMins == 0
            ? 'UTC$sign$absHrs'
            : 'UTC$sign$absHrs:${remMins.toString().padLeft(2, '0')}';
        return (
          '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}',
          offStr,
        );
      } catch (_) {
        final t = utc.add(Duration(hours: fallbackHrs));
        final sign = fallbackHrs >= 0 ? '+' : '';
        return (DateFormat('HH:mm').format(t), 'UTC$sign$fallbackHrs');
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 136),
      children: [
        // 1. Decision Spinner & Coin Flip
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Decision Spinner & Coin Flip',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _optionsCtrl,
                decoration: const InputDecoration(
                  hintText: 'Comma-separated choices...',
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                decoration: BoxDecoration(
                  color: p.clayWell,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  _decisionResult,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: _spinning ? p.textMuted : p.schedule,
                      ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ClayButton(
                      label: 'Spin',
                      icon: LucideIcons.sparkles,
                      color: p.schedule,
                      compact: true,
                      onPressed: _spinOptions,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ClayButton(
                      label: 'Flip Coin',
                      icon: LucideIcons.circleDot,
                      color: p.sunshine,
                      compact: true,
                      onPressed: () {
                        SoundHaptics.tap();
                        final heads = math.Random().nextBool();
                        setState(
                          () => _decisionResult = heads ? 'Heads' : 'Tails',
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Bill & Tip Splitter
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bill & Tip Splitter',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _billCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Subtotal amount'),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [0, 10, 15, 18, 20].map((pct) {
                  return ClayChip(
                    label: '$pct%',
                    selected: _tipPct == pct,
                    color: p.routine,
                    onTap: () => setState(() => _tipPct = pct),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Split',
                          style: Theme.of(context).textTheme.labelLarge),
                      const SizedBox(width: 10),
                      ClayIconButton(
                        icon: LucideIcons.minus,
                        tooltip: 'Fewer people',
                        size: 32,
                        onPressed: _splitPeople > 1
                            ? () => setState(() => _splitPeople--)
                            : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          '$_splitPeople',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      ClayIconButton(
                        icon: LucideIcons.plus,
                        tooltip: 'More people',
                        size: 32,
                        onPressed: () => setState(() => _splitPeople++),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${perPerson.toStringAsFixed(2)} / person',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(color: p.routine),
                      ),
                      Text(
                        'Total ${totalBill.toStringAsFixed(2)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. World Clocks
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'World Clocks',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              ...cities.map((c) {
                final (timeStr, offStr) = resolveCityClock(c.$2, c.$3);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${c.$1} ($offStr)',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      Text(
                        timeStr,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Unit Converter
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Quick Unit Converter',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: const [
                  (0, 'km → mi'),
                  (1, 'kg → lb'),
                  (2, '°C → °F'),
                  (3, 'ml → oz'),
                ]
                    .map(
                      (pair) => ClayChip(
                        label: pair.$2,
                        selected: _unitMode == pair.$1,
                        color: p.accent,
                        onTap: () => setState(() => _unitMode = pair.$1),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _unitCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(labelText: 'Value ($unitIn)'),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    '${converted.toStringAsFixed(2)} $unitOut',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(color: p.accent),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
