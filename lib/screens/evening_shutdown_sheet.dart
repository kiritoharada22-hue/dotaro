import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import '../domain/repeat_engine.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';

/// Sunsama-inspired 3-Step Calm Evening Shutdown Ritual:
/// 1. Celebrate today's completed items & focus minutes (zero guilt)
/// 2. Optionally tuck unfinished today items neatly into tomorrow
/// 3. Ease into Espresso Night & close the day peacefully
class EveningShutdownScreen extends StatefulWidget {
  const EveningShutdownScreen({super.key, required this.controller});

  final TempoController controller;

  static Future<void> open(
    BuildContext originCtx, {
    required TempoController controller,
  }) {
    final p = TempoPalette.of(originCtx);
    return ClayMorphRoute.pushFromContext<void>(
      originContext: originCtx,
      sourceColor: p.claySurface,
      sourceRadius: 22,
      builder: (_) => EveningShutdownScreen(controller: controller),
    );
  }

  @override
  State<EveningShutdownScreen> createState() => _EveningShutdownScreenState();
}

class _EveningShutdownScreenState extends State<EveningShutdownScreen> {
  int _step = 0;
  bool _moveUnfinished = true;
  bool _switchToEspresso = true;
  bool _finished = false;
  int _movedCount = 0;
  bool _showAllLeftovers = false;

  Future<void> _completeShutdown() async {
    final moved = await widget.controller.completeEveningShutdown(
      moveUnfinishedToTomorrow: _moveUnfinished,
      switchToEspresso: _switchToEspresso,
    );
    SoundHaptics.celebrate();
    if (!mounted) return;
    setState(() {
      _movedCount = moved;
      _finished = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final ctrl = widget.controller;
    final now = DateTime.now();
    final today = RepeatEngine.dateOnly(now);
    final snap = ctrl.widgetSnapshot;

    final todayFocusMins = ctrl.focusSessions
        .where((s) => RepeatEngine.dateOnly(s.startedAt) == today)
        .fold<int>(0, (sum, s) => sum + s.durationMinutes);

    final unfinishedToday = ctrl.items.where((i) {
      if (i.isDeleted || i.status != ItemStatus.active) return false;
      if (i.type == ItemType.deadline &&
          i.dueAt != null &&
          !RepeatEngine.dateOnly(i.dueAt!).isAfter(today)) {
        return true;
      }
      if (i.type == ItemType.schedule &&
          !i.repeatRule.isRepeating &&
          i.startAt != null &&
          RepeatEngine.dateOnly(i.startAt!) == today) {
        return true;
      }
      return false;
    }).toList();

    return Scaffold(
      body: AmbientMeshBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClayIconButton(
                      icon: LucideIcons.x,
                      tooltip: 'Close',
                      size: 42,
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Evening Shutdown',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ),
                    if (!_finished)
                      Text(
                        'Step ${_step + 1} of 3',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                if (!_finished)
                  ClayProgressBar(
                    value: (_step + 1) / 3.0,
                    color: p.accent,
                    height: 7,
                  ),
                const SizedBox(height: 22),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 320),
                    switchInCurve: Curves.easeInOutCubicEmphasized,
                    child: _finished
                        ? _buildClosedView(context, p)
                        : _step == 0
                            ? _buildWinsStep(context, p, snap.doneCount,
                                snap.totalCount, todayFocusMins)
                            : _step == 1
                                ? _buildLeftoversStep(
                                    context, p, unfinishedToday)
                                : _buildCloseStep(context, p),
                  ),
                ),
                const SizedBox(height: 14),
                if (_finished)
                  ClayButton(
                    label: 'Rest Easy',
                    icon: LucideIcons.moon,
                    color: p.accent,
                    expanded: true,
                    onPressed: () => Navigator.pop(context),
                  )
                else
                  Row(
                    children: [
                      if (_step > 0) ...[
                        ClayButton(
                          label: 'Back',
                          color: p.claySurfaceElevated,
                          textColor: p.textPrimary,
                          compact: true,
                          onPressed: () => setState(() => _step--),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: ClayButton(
                          label: _step < 2 ? 'Continue' : 'Close Today',
                          icon: _step < 2
                              ? LucideIcons.arrowRight
                              : LucideIcons.moon,
                          color: _step == 2 ? p.accent : p.schedule,
                          expanded: true,
                          onPressed: () {
                            if (_step < 2) {
                              setState(() => _step++);
                            } else {
                              _completeShutdown();
                            }
                          },
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWinsStep(
    BuildContext context,
    TempoPalette p,
    int doneCount,
    int totalCount,
    int focusMins,
  ) {
    return ListView(
      key: const ValueKey('shutdown-step-0'),
      children: [
        GlassSurface(
          strong: true,
          tint: p.routineCard,
          borderRadius: 30,
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              const ClaySculpture(
                assetName: 'clay_routine.png',
                fallbackIcon: LucideIcons.sparkles,
                fallbackColor: Color(0xFF47A67D),
                size: 76,
              ),
              const SizedBox(height: 14),
              Text(
                'Pause & honor your effort',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                doneCount > 0 || focusMins > 0
                    ? 'You finished $doneCount of $totalCount items and logged $focusMins minutes of calm focus today.'
                    : 'Even quiet or low-energy days count. Let’s close the loop gently.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  _WinPill(
                    value: '$doneCount',
                    label: 'Completed',
                    color: p.routine,
                  ),
                  _WinPill(
                    value: '${focusMins}m',
                    label: 'Focused',
                    color: p.deadline,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLeftoversStep(
    BuildContext context,
    TempoPalette p,
    List<TempoItemModel> unfinished,
  ) {
    return ListView(
      key: const ValueKey('shutdown-step-1'),
      children: [
        ClayCard(
          borderRadius: 28,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tuck away leftovers',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 6),
              Text(
                unfinished.isEmpty
                    ? 'Zero unfinished items left for today — your slate is spotless.'
                    : 'Your brain rests better when open loops have a safe landing spot for tomorrow.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (unfinished.isNotEmpty) ...[
                const SizedBox(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Move ${unfinished.length} leftover${unfinished.length > 1 ? 's' : ''} to tomorrow',
                  ),
                  subtitle: const Text(
                    'Keeps their original times, clears overdue badges',
                  ),
                  value: _moveUnfinished,
                  onChanged: (v) => setState(() => _moveUnfinished = v),
                ),
                const SizedBox(height: 8),
                ...(_showAllLeftovers ? unfinished : unfinished.take(5)).map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: p.clayWell,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: p.colorForType(item.type.key),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                if (unfinished.length > 5)
                  TextButton(
                    onPressed: () => setState(
                      () => _showAllLeftovers = !_showAllLeftovers,
                    ),
                    child: Text(
                      _showAllLeftovers
                          ? 'Show fewer'
                          : 'Show +${unfinished.length - 5} more',
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCloseStep(BuildContext context, TempoPalette p) {
    return ListView(
      key: const ValueKey('shutdown-step-2'),
      children: [
        GlassSurface(
          strong: true,
          tint: p.accentSoft,
          borderRadius: 30,
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              const ClaySculpture(
                assetName: 'empty_today.png',
                fallbackIcon: LucideIcons.moon,
                fallbackColor: Color(0xFF8B6A9E),
                size: 108,
              ),
              const SizedBox(height: 12),
              Text(
                'Ready to step away?',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Closing the day lets work end cleanly so tomorrow starts fresh.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ease into Espresso Dark'),
                subtitle: const Text('Soften the studio palette for evening'),
                value: _switchToEspresso,
                onChanged: (v) => setState(() => _switchToEspresso = v),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildClosedView(BuildContext context, TempoPalette p) {
    return Center(
      key: const ValueKey('shutdown-done'),
      child: GlassSurface(
        strong: true,
        tint: p.claySurface,
        borderRadius: 32,
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ClaySculpture(
              assetName: 'holiday_island.png',
              fallbackIcon: LucideIcons.moon,
              fallbackColor: Color(0xFFDFAB42),
              size: 112,
            ),
            const SizedBox(height: 16),
            Text(
              'Day closed. Rest easy.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.displaySmall,
            ),
            const SizedBox(height: 8),
            Text(
              _movedCount > 0
                  ? 'Safely tucked $_movedCount item${_movedCount > 1 ? 's' : ''} into tomorrow.'
                  : 'Everything is safely wrapped up for tonight.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _WinPill extends StatelessWidget {
  const _WinPill({
    required this.value,
    required this.label,
    required this.color,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: p.claySurface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context)
                .textTheme
                .headlineMedium
                ?.copyWith(color: color),
          ),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}
