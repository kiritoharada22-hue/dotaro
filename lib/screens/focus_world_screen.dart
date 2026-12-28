import 'dart:async';

import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/life_os_models.dart';
import '../services/ambient_sound_service.dart';
import '../services/focus_audio_service.dart';
import '../services/run_route_service.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import '../widgets/life_os_shared.dart';
import 'focus_screen.dart';

/// World 3 — FOCUS (`Timer` · `Audio` · `Rituals` · `Study` · `Desk`)
class FocusWorldScreen extends StatelessWidget {
  const FocusWorldScreen({super.key, required this.controller});

  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final los = controller.lifeOs;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, los]),
      builder: (context, _) {
        const tabs = ['Timer', 'Audio', 'Rituals', 'Study', 'Desk'];
        final rawSub = los.activeSubtabFor(DotaroWorld.focus);
        final active = tabs.contains(rawSub) ? rawSub : 'Timer';

        return Column(
          children: [
            WorldStudioHeader(
              controller: controller,
              world: DotaroWorld.focus,
              headline: 'Focus Studio',
              subtabs: tabs,
              activeSubtab: active,
              onSelectSubtab: (s) => los.setSubtab(DotaroWorld.focus, s),
            ),
            Expanded(
              child: switch (active) {
                'Audio' => _FocusAudioStudioTab(controller: controller),
                'Rituals' => _ChainedRitualsTab(controller: controller),
                'Study' => _StudyFlashcardsTab(controller: controller),
                'Desk' => _ObsidianDeskClockTab(controller: controller),
                _ => _FocusTimerTab(controller: controller),
              },
            ),
          ],
        );
      },
    );
  }
}

class _FocusTimerTab extends StatelessWidget {
  const _FocusTimerTab({required this.controller});
  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final audio = FocusAudioService.instance;
    return Column(
      children: [
        // Compact 1-tap Song Player & 24/7 Radio shortcut pill (zero conflicting mixer!)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: ListenableBuilder(
            listenable: audio,
            builder: (context, _) {
              final activeAudioTitle = audio.hasActiveSession
                  ? (audio.activeStation?.name ??
                      (audio.activeTitle.isNotEmpty
                          ? audio.activeTitle
                          : null))
                  : null;
              final ambient = controller.focusSoundscape;
              final statusLabel = activeAudioTitle != null
                  ? 'Playing · $activeAudioTitle'
                  : (ambient != FocusSoundscape.off
                      ? 'Ambient · ${ambient.label}'
                      : 'Songs · 24/7 Radio · Links');
              return ClayCard(
                borderRadius: 20,
                elevation: 0.45,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                onTap: () {
                  SoundHaptics.tap();
                  controller.lifeOs.setSubtab(DotaroWorld.focus, 'Audio');
                },
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.music,
                      size: 15,
                      color: activeAudioTitle != null ||
                              ambient != FocusSoundscape.off
                          ? p.routine
                          : p.schedule,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        statusLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontSize: 12.5,
                            ),
                      ),
                    ),
                    Text(
                      'Audio',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: p.schedule,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(width: 3),
                    Icon(LucideIcons.chevronRight,
                        size: 14, color: p.schedule),
                  ],
                ),
              );
            },
          ),
        ),
        Expanded(
          child: FocusScreen(
            controller: controller,
            embeddedInShell: true,
          ),
        ),
      ],
    );
  }
}

/// Dedicated Top-Level Focus Song Player & Sound Studio (`Ambient` · `24/7 Radio` · `My Links`)
/// Opens straight into the unified Soundtrack Deck with zero duplicate/conflicting sliders.
class _FocusAudioStudioTab extends StatelessWidget {
  const _FocusAudioStudioTab({required this.controller});
  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    return FocusScreen(
      controller: controller,
      embeddedInShell: true,
      audioOnly: true,
    );
  }
}

class _ChainedRitualsTab extends StatelessWidget {
  const _ChainedRitualsTab({required this.controller});
  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = controller.lifeOs;
    return ValueListenableBuilder<int>(
      valueListenable: los.liveTickNotifier,
      builder: (context, _, _) {
        final active = los.activeRitual;
        final step = los.currentRitualStep;

        return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 128),
      children: [
        if (active != null && step != null) ...[
          ClayCard(
            borderRadius: 28,
            surfaceColor: p.routineCard,
            accentColor: p.routine,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'LIVE RITUAL · STEP ${los.ritualStepIndex + 1}/${active.steps.length}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: p.routine,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const Spacer(),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: los.stopRitual,
                      icon: Icon(LucideIcons.x, size: 16, color: p.textMuted),
                    ),
                  ],
                ),
                Text(step.title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    RunRouteService.formatDuration(los.ritualStepRemainingSec),
                    style: Theme.of(context).textTheme.displayMedium?.copyWith(
                          color: p.routine,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: los.addTwoMinutesToRitualStep,
                        child: const Text('+2 min'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: los.toggleRitualPause,
                        child: Text(los.ritualRunning ? 'Pause' : 'Resume'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: los.advanceRitualStep,
                        child: const Text('Next'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        Row(
          children: [
            Expanded(
              child: Text(
                'Chained Routine Stacks',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              onPressed: () => _showCreateRitualDialog(context),
              icon: const Icon(LucideIcons.plus, size: 15),
              label: const Text('New Stack'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (final r in los.rituals)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ClayCard(
              borderRadius: 24,
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              '${r.steps.length} steps · ${(r.totalSeconds / 60).round()} min · ${r.completions}x done',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () {
                          SoundHaptics.tap();
                          los.startRitual(r);
                        },
                        icon: const Icon(LucideIcons.play, size: 14),
                        label: const Text('Start'),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Delete stack',
                        onPressed: () async {
                          if (await confirmDotaroDelete(
                            context,
                            title: 'Delete "${r.name}" stack?',
                            message: 'Remove this chained routine stack?',
                          )) {
                            await los.deleteRitual(r.id);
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
                  const SizedBox(height: 10),
                  for (var i = 0; i < r.steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: Color(r.accentHex).withValues(alpha: 0.16),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Color(r.accentHex),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              r.steps[i].title,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                          Text(
                            '${(r.steps[i].durationSeconds / 60).round()}m',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
      },
    );
  }

  void _showCreateRitualDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final stepsCtrl = TextEditingController(
      text: 'Drink Water (2), Deep Breath (3), Open Notes (5)',
    );
    String? errorMsg;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New Chained Ritual'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Ritual name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: stepsCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Comma-separated steps: Title (mins)',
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
                final raw = stepsCtrl.text.split(',');
                final parsed = <RitualStepModel>[];
                for (var i = 0; i < raw.length; i++) {
                  final part = raw[i].trim();
                  if (part.isEmpty) continue;
                  final m = RegExp(r'\((\d+)\)').firstMatch(part);
                  final mins = int.tryParse(m?.group(1) ?? '') ?? 5;
                  final title = part.replaceAll(RegExp(r'\(\d+\)'), '').trim();
                  parsed.add(
                    RitualStepModel(
                      id: 'rs_${DateTime.now().millisecondsSinceEpoch}_$i',
                      title: title.isEmpty ? 'Step ${i + 1}' : title,
                      durationSeconds: mins.clamp(1, 60) * 60,
                    ),
                  );
                }
                if (parsed.isEmpty) {
                  setS(() => errorMsg = 'Add at least one step (e.g. Stretch (3)).');
                  return;
                }
                controller.lifeOs.addRitual(
                  nameCtrl.text.trim().isEmpty ? 'Focus Warm-Up' : nameCtrl.text,
                  parsed,
                );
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
        stepsCtrl.dispose();
      });
    });
  }
}

class _StudyFlashcardsTab extends StatefulWidget {
  const _StudyFlashcardsTab({required this.controller});
  final TempoController controller;

  @override
  State<_StudyFlashcardsTab> createState() => _StudyFlashcardsTabState();
}

class _StudyFlashcardsTabState extends State<_StudyFlashcardsTab> {
  bool _flipped = false;
  String? _selectedDeck;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = widget.controller.lifeOs;
    final decks = los.flashcards.map((c) => c.deck).toSet().toList();
    final effectiveDeck =
        (_selectedDeck != null && decks.contains(_selectedDeck))
            ? _selectedDeck
            : null;
    final filtered = los.flashcards
        .where((c) => effectiveDeck == null || c.deck == effectiveDeck)
        .toList();
    final due = filtered.where((c) => c.isDue()).toList();
    final current = due.isNotEmpty
        ? due.first
        : (filtered.isNotEmpty ? filtered.first : null);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 128),
      children: [
        Row(
          children: [
            const ClaySculpture(
              assetName: 'focus_study.png',
              fallbackIcon: LucideIcons.bookOpen,
              fallbackColor: Color(0xFFD99B2E),
              size: 48,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Spaced-Repetition Studio',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    '${due.length} due now · ${filtered.length} total cards',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed: () => _showAddCardDialog(context),
              icon: const Icon(LucideIcons.plus, size: 14),
              label: const Text('Card'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (decks.length > 1) ...[
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                ChoiceChip(
                  label: const Text('All Decks'),
                  selected: _selectedDeck == null,
                  onSelected: (_) => setState(() {
                    _selectedDeck = null;
                    _flipped = false;
                  }),
                ),
                for (final d in decks) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(d),
                    selected: _selectedDeck == d,
                    onSelected: (_) => setState(() {
                      _selectedDeck = d;
                      _flipped = false;
                    }),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (current == null)
          ClayCard(
            borderRadius: 26,
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                'Add your first porcelain flashcard to start spaced review.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          )
        else ...[
          GestureDetector(
            onTap: () {
              SoundHaptics.tap();
              setState(() => _flipped = !_flipped);
            },
            child: ClayCard(
              borderRadius: 28,
              padding: const EdgeInsets.all(26),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${current.deck.toUpperCase()} · BOX ${current.box}/5',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: p.warning,
                                    fontWeight: FontWeight.w800,
                                  ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _flipped ? 'ANSWER' : 'TAP',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Delete card',
                        onPressed: () async {
                          if (!await confirmDotaroDelete(
                            context,
                            title: 'Delete flashcard?',
                            message: 'Permanently remove this study card from ${current.deck}?',
                          )) {
                            return;
                          }
                          await los.deleteFlashcard(current.id);
                          if (mounted) setState(() => _flipped = false);
                        },
                        icon: Icon(
                          LucideIcons.trash2,
                          size: 15,
                          color: p.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Text(
                    _flipped ? current.back : current.front,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 28),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    los.reviewFlashcard(current.id, remembered: false);
                    setState(() => _flipped = false);
                  },
                  icon: Icon(LucideIcons.rotateCcw, size: 15, color: p.deadline),
                  label: const Text('Review Soon'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    los.reviewFlashcard(current.id, remembered: true);
                    setState(() => _flipped = false);
                  },
                  icon: const Icon(LucideIcons.check, size: 15),
                  label: const Text('Got It (+5 Clay)'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  void _showAddCardDialog(BuildContext context) {
    final deckCtrl = TextEditingController(text: _selectedDeck ?? 'Study');
    final frontCtrl = TextEditingController();
    final backCtrl = TextEditingController();
    String? errorMsg;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New Flashcard'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: deckCtrl,
                decoration: const InputDecoration(hintText: 'Deck name'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: frontCtrl,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Front / Question'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: backCtrl,
                decoration: const InputDecoration(hintText: 'Back / Answer'),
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
                if (frontCtrl.text.trim().isEmpty ||
                    backCtrl.text.trim().isEmpty) {
                  setS(() => errorMsg = 'Enter both a front question and back answer.');
                  return;
                }
                widget.controller.lifeOs.addFlashcard(
                  deck: deckCtrl.text,
                  front: frontCtrl.text,
                  back: backCtrl.text,
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Add Card'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        deckCtrl.dispose();
        frontCtrl.dispose();
        backCtrl.dispose();
      });
    });
  }
}

class _ObsidianDeskClockTab extends StatefulWidget {
  const _ObsidianDeskClockTab({required this.controller});
  final TempoController controller;

  @override
  State<_ObsidianDeskClockTab> createState() => _ObsidianDeskClockTabState();
}

class _ObsidianDeskClockTabState extends State<_ObsidianDeskClockTab> {
  late Timer _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nextTitle = widget.controller.widgetSnapshot.nextUpTitle;
    final focusOn = widget.controller.focusHasActiveSession;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 128),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 38),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(34),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF101018), Color(0xFF1D1C2B)],
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 28,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            children: [
              Text(
                DateFormat('EEEE · d MMMM').format(_now).toUpperCase(),
                style: const TextStyle(
                  color: Color(0xFF9E9CB5),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.6,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                DateFormat('HH:mm').format(_now),
                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                      fontSize: 72,
                      color: const Color(0xFFF6F5FA),
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
              Text(
                ':${_now.second.toString().padLeft(2, '0')}',
                style: const TextStyle(
                  color: Color(0xFF8480FF),
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 22),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: focusOn
                            ? const Color(0xFFEC6454)
                            : const Color(0xFF45C69A),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        focusOn
                            ? 'Focus · ${RunRouteService.formatDuration(widget.controller.focusRemainingSeconds)}'
                            : 'Next: $nextTitle',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
