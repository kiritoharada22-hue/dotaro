import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';

/// Guided 3-Step Morning Planning Ritual:
/// 1. Check in with today's energy (`High Focus · Steady · Gentle Day`)
/// 2. Inspect today's **Daily Calm Capacity Bar** (`Scheduled Xh / Yh`)
/// 3. Optionally pull undated Inbox or overdue dots into Today
class MorningPlanScreen extends StatefulWidget {
  const MorningPlanScreen({super.key, required this.controller});

  final TempoController controller;

  static Future<void> open(
    BuildContext context, {
    required TempoController controller,
  }) {
    final p = TempoPalette.of(context);
    return ClayMorphRoute.pushFromContext<void>(
      originContext: context,
      sourceColor: p.sunshineCard,
      sourceRadius: 24,
      builder: (_) => MorningPlanScreen(controller: controller),
    );
  }

  @override
  State<MorningPlanScreen> createState() => _MorningPlanScreenState();
}

class _MorningPlanScreenState extends State<MorningPlanScreen> {
  late DailyEnergyLevel _energy;
  late int _capacityMinutes;
  final Set<String> _selectedPullIds = <String>{};
  bool _showAllCandidates = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _energy = widget.controller.energyFor(now) ?? DailyEnergyLevel.steady;
    _capacityMinutes = widget.controller.settings.dailyCapacityMinutes;
  }

  Color _energyColor(TempoPalette p, DailyEnergyLevel lvl) => switch (lvl) {
        DailyEnergyLevel.high => p.schedule,
        DailyEnergyLevel.steady => p.sunshine,
        DailyEnergyLevel.gentle => p.routine,
      };

  IconData _energyIcon(DailyEnergyLevel lvl) => switch (lvl) {
        DailyEnergyLevel.high => LucideIcons.zap,
        DailyEnergyLevel.steady => LucideIcons.sun,
        DailyEnergyLevel.gentle => LucideIcons.leaf,
      };

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final ctrl = widget.controller;
    final now = DateTime.now();
    final scheduledMins = ctrl.scheduledMinutesForDay(now);
    final ratio =
        _capacityMinutes == 0 ? 0.0 : (scheduledMins / _capacityMinutes);
    final capColor = ratio > 1.0
        ? p.danger
        : (ratio >= 0.85 ? p.warning : p.routine);

    final inbox = ctrl.inboxItems;
    final overdue = ctrl.items
        .where(
          (i) =>
              !i.isDeleted &&
              i.type == ItemType.deadline &&
              i.status == ItemStatus.active &&
              i.dueAt != null &&
              i.dueAt!.isBefore(now),
        )
        .toList();
    final pullCandidates = [...overdue, ...inbox];

    String fmtHours(int mins) {
      final h = mins / 60.0;
      return h == h.roundToDouble()
          ? '${h.round()}h'
          : '${h.toStringAsFixed(1)}h';
    }

    return Scaffold(
      body: AmbientMeshBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Row(
                children: [
                  ClayIconButton(
                    icon: LucideIcons.x,
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Morning Plan',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        Text(
                          DateFormat('EEEE, d MMMM').format(now),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const ClaySculpture(
                    assetName: 'empty_today.png',
                    fallbackIcon: LucideIcons.sunrise,
                    fallbackColor: Color(0xFFE6B04A),
                    size: 50,
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Step 1: Daily Energy Check-In
              GlassSurface(
                strong: true,
                tint: p.sunshineCard,
                borderRadius: 28,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '1 · HOW IS YOUR PACE TODAY?',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: p.warning,
                            letterSpacing: 1.0,
                          ),
                    ),
                    const SizedBox(height: 12),
                    ...DailyEnergyLevel.values.map((lvl) {
                      final selected = _energy == lvl;
                      final c = _energyColor(p, lvl);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ClayCard(
                          borderRadius: 20,
                          elevation: selected ? 0.9 : 0.4,
                          surfaceColor: selected
                              ? c.withValues(alpha: p.isDark ? 0.25 : 0.14)
                              : p.claySurface,
                          accentColor: selected ? c : null,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          onTap: () {
                            SoundHaptics.tap();
                            setState(() => _energy = lvl);
                          },
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: selected ? c : p.clayWell,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  _energyIcon(lvl),
                                  size: 16,
                                  color: selected ? Colors.white : c,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      lvl.label,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    Text(
                                      lvl.subtitle,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (selected)
                                Icon(LucideIcons.check, size: 18, color: c),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Step 2: Daily Calm Capacity Bar
              ClayCard(
                borderRadius: 26,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(LucideIcons.gauge, size: 18, color: capColor),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '2 · Daily Calm Capacity',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Text(
                          '${fmtHours(scheduledMins)} / ${fmtHours(_capacityMinutes)}',
                          style: Theme.of(context)
                              .textTheme
                              .labelLarge
                              ?.copyWith(color: capColor),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClayProgressBar(
                      value: ratio.clamp(0.0, 1.0),
                      color: capColor,
                      height: 10,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      ratio > 1.0
                          ? 'Your timeline is heavier than your calm limit — consider moving one non-essential block.'
                          : (ratio >= 0.85
                              ? 'Almost at calm capacity — leave breathing room between blocks.'
                              : 'Generous breathing room today for deep focus.'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: const [240, 360, 480, 600].map((m) {
                        return ClayChip(
                          label: '${m ~/ 60}h limit',
                          selected: _capacityMinutes == m,
                          color: capColor,
                          onTap: () => setState(() => _capacityMinutes = m),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Step 3: Pull Inbox & Overdue Dots into Today
              ClayCard(
                borderRadius: 26,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(LucideIcons.inbox, size: 18, color: p.accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '3 · Pull Into Today (${pullCandidates.length})',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (pullCandidates.isEmpty)
                      Text(
                        'Zero overdue deadlines or waiting Inbox thoughts — clean morning slate.',
                        style: Theme.of(context).textTheme.bodySmall,
                      )
                    else ...[
                      ...(_showAllCandidates
                              ? pullCandidates
                              : pullCandidates.take(6))
                          .map((item) {
                        final picked = _selectedPullIds.contains(item.id);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () {
                              SoundHaptics.tap();
                              setState(() {
                                if (picked) {
                                  _selectedPullIds.remove(item.id);
                                } else {
                                  _selectedPullIds.add(item.id);
                                }
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: picked
                                    ? p.scheduleSoft
                                    : p.clayWell,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: picked
                                      ? p.schedule.withValues(alpha: 0.45)
                                      : p.clayBorder,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    picked
                                        ? LucideIcons.circleCheck
                                        : LucideIcons.circle,
                                    size: 18,
                                    color: picked ? p.schedule : p.textMuted,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall,
                                        ),
                                        Text(
                                          item.isInbox
                                              ? 'Brain Dump Inbox'
                                              : 'Overdue · ${DateFormat('d MMM').format(item.dueAt!)}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                      if (pullCandidates.length > 6)
                        TextButton(
                          onPressed: () => setState(
                            () => _showAllCandidates = !_showAllCandidates,
                          ),
                          child: Text(
                            _showAllCandidates
                                ? 'Show fewer'
                                : 'Show +${pullCandidates.length - 6} more',
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 22),

              ClayButton(
                label: _selectedPullIds.isEmpty
                    ? 'Start My Calm Day'
                    : 'Pull ${_selectedPullIds.length} & Start Day',
                icon: LucideIcons.sparkles,
                color: _energyColor(p, _energy),
                expanded: true,
                onPressed: () async {
                  SoundHaptics.celebrate();
                  final moved = await ctrl.completeMorningPlan(
                    energy: _energy,
                    pullToTodayIds: _selectedPullIds.toList(),
                    capacityMinutes: _capacityMinutes,
                    now: now,
                  );
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        moved > 0
                            ? 'Morning plan set (${_energy.label}) · pulled $moved dot${moved == 1 ? '' : 's'} into Today.'
                            : 'Morning plan set — wishing you a ${_energy.label.toLowerCase()} day.',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
