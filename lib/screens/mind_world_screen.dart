import 'dart:async';
import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/life_os_models.dart';
import '../domain/repeat_engine.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import '../widgets/life_os_shared.dart';

/// World 5 — MIND (`Journal` · `Calm` · `Kiln`)
/// - Mood Journal with 5 sculptural 3D mood beads, emotion chips, guided daily
///   prompts, 365-day Year in Beads ceramic mosaic, Gym/Run × Mood insights,
///   and optional 4-digit Ceramic PIN Lock.
/// - Calm Room with animated Breathwork Sphere (Box 4-4-4-4 / 4-7-8 Sleep /
///   Physiological Sigh), 5-4-3-2-1 Grounding checklist, "Let It Go" Worry
///   Dissolver, and Frosted Gratitude Jar with Random Memory pull.
/// - Interactive Kiln Sanctuary featuring all 6 real 3D ceramic collectibles
///   earned with Clay Drops + custom Guilt-Free Personal Rewards.
class MindWorldScreen extends StatelessWidget {
  const MindWorldScreen({super.key, required this.controller});

  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final los = controller.lifeOs;
    // Scoped strictly to LifeOsController so unrelated TempoController updates
    // never rebuild MindWorldScreen or the 364-day Year in Beads mosaic!
    return ListenableBuilder(
      listenable: los,
      builder: (context, _) {
        const tabs = ['Journal', 'Calm', 'Kiln'];
        final rawSub = los.activeSubtabFor(DotaroWorld.mind);
        final active = tabs.contains(rawSub) ? rawSub : 'Journal';

        return Column(
          children: [
            WorldStudioHeader(
              controller: controller,
              world: DotaroWorld.mind,
              headline: 'Mind Sanctuary',
              subtabs: tabs,
              activeSubtab: active,
              onSelectSubtab: (s) => los.setSubtab(DotaroWorld.mind, s),
            ),
            Expanded(
              child: switch (active) {
                'Calm' => _CalmRoomTab(controller: controller),
                'Kiln' => _KilnSanctuaryTab(controller: controller),
                _ => los.isJournalLocked
                    ? CeramicPinGate(
                        title: 'Mood Journal',
                        onUnlock: (pin) => los.verifyPin(pin, forJournal: true),
                      )
                    : _MoodJournalTab(controller: controller),
              },
            ),
          ],
        );
      },
    );
  }
}

// =============================================================================
// 1. MOOD JOURNAL + 365-DAY YEAR IN BEADS + MOOD INSIGHTS
// =============================================================================
class _MoodJournalTab extends StatefulWidget {
  const _MoodJournalTab({required this.controller});
  final TempoController controller;

  @override
  State<_MoodJournalTab> createState() => _MoodJournalTabState();
}

class _MoodJournalTabState extends State<_MoodJournalTab> {
  static const _prompts = [
    'What felt unexpectedly calm or grounding today?',
    'What small win deserves a quiet nod right now?',
    'What drained your energy — and what restored it?',
    'Who or what made today gentler than yesterday?',
    'If tomorrow had one peaceful intention, what would it be?',
    'What are you ready to set down before tonight?',
  ];

  static const _emotionChoices = [
    'Grateful',
    'Focused',
    'Peaceful',
    'Energized',
    'Inspired',
    'Tired',
    'Stressed',
    'Anxious',
  ];

  late MoodLevel _selectedMood;
  late Set<String> _selectedEmotions;
  late TextEditingController _reflectionCtrl;
  late int _promptIndex;
  String? _syncedEntryStamp;

  String _stampFor(JournalEntry? e) =>
      e == null ? 'none' : '${e.dateKey}:${e.updatedAt.microsecondsSinceEpoch}';

  @override
  void initState() {
    super.initState();
    final existing = widget.controller.lifeOs.todayJournal;
    _selectedMood = existing?.mood ?? MoodLevel.calm;
    _selectedEmotions = Set<String>.from(existing?.emotionTags ?? const []);
    _reflectionCtrl = TextEditingController(text: existing?.reflection ?? '');
    _promptIndex = DateTime.now().day % _prompts.length;
    _syncedEntryStamp = _stampFor(existing);
  }

  void _syncIfExternalChange(JournalEntry? todayEntry) {
    final nextStamp = _stampFor(todayEntry);
    if (nextStamp == _syncedEntryStamp) return;
    _syncedEntryStamp = nextStamp;
    _selectedMood = todayEntry?.mood ?? MoodLevel.calm;
    _selectedEmotions = Set<String>.from(todayEntry?.emotionTags ?? const []);
    final nextText = todayEntry?.reflection ?? '';
    if (_reflectionCtrl.text != nextText) {
      _reflectionCtrl.text = nextText;
    }
  }

  @override
  void dispose() {
    _reflectionCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = widget.controller.lifeOs;
    final todayEntry = los.todayJournal;
    _syncIfExternalChange(todayEntry);
    final prompt = _prompts[_promptIndex];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 136),
      children: [
        // Hero Check-in Card with mind_journal.png sculpture
        ClayCard(
          borderRadius: 28,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const ClaySculpture(
                    assetName: 'mind_journal.png',
                    fallbackIcon: LucideIcons.bookHeart,
                    fallbackColor: Color(0xFF9B63E8),
                    size: 56,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          todayEntry != null
                              ? 'Today · ${todayEntry.mood.label}'
                              : 'How does today feel?',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          DateFormat('EEEE, d MMM').format(DateTime.now()),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (los.prefs.lockJournal && (los.prefs.pinCode?.length ?? 0) == 4)
                    ClayIconButton(
                      icon: LucideIcons.lock,
                      tooltip: 'Lock Journal',
                      size: 36,
                      onPressed: () => los.lockPrivateTabs(),
                    ),
                ],
              ),
              const SizedBox(height: 16),

              // 5 Sculptural 3D Ceramic Mood Beads
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: MoodLevel.values.map((m) {
                  final selected = _selectedMood == m;
                  final col = Color(m.colorHex);
                  return Expanded(
                    child: GestureDetector(
                      onTap: () {
                        SoundHaptics.tap();
                        setState(() => _selectedMood = m);
                      },
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutBack,
                            width: selected ? 48 : 38,
                            height: selected ? 48 : 38,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                center: const Alignment(-0.32, -0.35),
                                radius: 0.9,
                                colors: [
                                  Color.lerp(col, Colors.white, 0.45)!,
                                  col,
                                  Color.lerp(col, Colors.black, 0.25)!,
                                ],
                              ),
                              border: selected
                                  ? Border.all(
                                      color: p.isDark
                                          ? Colors.white.withValues(alpha: 0.7)
                                          : Colors.white,
                                      width: 2.5,
                                    )
                                  : null,
                              boxShadow: [
                                BoxShadow(
                                  color: col.withValues(
                                    alpha: selected ? 0.48 : 0.22,
                                  ),
                                  blurRadius: selected ? 14 : 6,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            m.label,
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  fontWeight: selected
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: selected ? col : p.textMuted,
                                ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // Emotion tag chips
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: _emotionChoices.map((tag) {
                  final active = _selectedEmotions.contains(tag);
                  return ClayChip(
                    label: tag,
                    selected: active,
                    color: Color(_selectedMood.colorHex),
                    onTap: () {
                      SoundHaptics.tap();
                      setState(() {
                        if (active) {
                          _selectedEmotions.remove(tag);
                        } else {
                          _selectedEmotions.add(tag);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // Guided Prompt
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: p.clayWell,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        prompt,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: p.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Next prompt',
                      onPressed: () {
                        SoundHaptics.tap();
                        setState(
                          () => _promptIndex = (_promptIndex + 1) % _prompts.length,
                        );
                      },
                      icon: Icon(LucideIcons.shuffle, size: 15, color: p.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _reflectionCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Write a few honest lines (saved offline only)...',
                ),
              ),
              const SizedBox(height: 12),
              ClayButton(
                label: todayEntry != null
                    ? 'Update Today\'s Entry'
                    : 'Save Mood & Reflection (+10 Clay)',
                icon: LucideIcons.sparkles,
                color: Color(_selectedMood.colorHex),
                expanded: true,
                onPressed: () async {
                  final wasFirst = todayEntry == null;
                  await los.logJournal(
                    mood: _selectedMood,
                    emotionTags: _selectedEmotions.toList(),
                    prompt: prompt,
                    reflection: _reflectionCtrl.text,
                  );
                  _syncedEntryStamp = _stampFor(los.todayJournal);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          wasFirst
                              ? 'Saved ${_selectedMood.label} bead (+10 Clay).'
                              : 'Updated today\'s ${_selectedMood.label} entry.',
                        ),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Habit / Gym × Mood Correlation Card
        ClayCard(
          borderRadius: 24,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFF9B63E8).withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  LucideIcons.sparkles,
                  size: 18,
                  color: Color(0xFF9B63E8),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'RHYTHM × MOOD INSIGHT',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: const Color(0xFF9B63E8),
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      los.moodCorrelationInsight,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 365-Day Year in Beads Ceramic Mosaic
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Year in Beads',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${los.journalEntries.length} logged',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _YearInBeadsGrid(entries: los.journalEntries),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                children: MoodLevel.values
                    .map(
                      (m) => Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: Color(m.colorHex),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            m.label,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),

        if (los.journalEntries.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Recent Reflections',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          ...los.journalEntries.take(8).map(
                (entry) => Padding(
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
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                color: Color(entry.mood.colorHex),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              entry.mood.label,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(color: Color(entry.mood.colorHex)),
                            ),
                            const Spacer(),
                            Text(
                              entry.dateKey,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                        if (entry.emotionTags.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            children: entry.emotionTags
                                .map(
                                  (t) => Text(
                                    '#$t',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(color: p.textMuted),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        if (entry.reflection.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            entry.reflection,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
        ],
      ],
    );
  }
}

/// GPU-accelerated 364-day ceramic mosaic (1 CustomPainter instead of 728+ widgets!)
class _YearInBeadsGrid extends StatelessWidget {
  const _YearInBeadsGrid({required this.entries});
  final List<JournalEntry> entries;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final byKey = {for (final e in entries) e.dateKey: e};
    final now = DateTime.now();
    const totalDays = 364;
    const totalCols = 52;
    final start = DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: totalDays - 1));

    final colors = List<Color>.generate(totalDays, (idx) {
      final day = start.add(Duration(days: idx));
      final entry = byKey[RepeatEngine.dateKey(day)];
      return entry != null ? Color(entry.mood.colorHex) : p.clayWell;
    });

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true,
      child: RepaintBoundary(
        child: CustomPaint(
          size: const Size(totalCols * 14.0, 7 * 14.0),
          painter: _YearInBeadsPainter(colors: colors),
        ),
      ),
    );
  }
}

class _YearInBeadsPainter extends CustomPainter {
  const _YearInBeadsPainter({required this.colors});
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (var col = 0; col < 52; col++) {
      for (var row = 0; row < 7; row++) {
        final idx = col * 7 + row;
        if (idx >= colors.length) continue;
        paint.color = colors[idx];
        canvas.drawCircle(
          Offset(col * 14.0 + 5.5, row * 14.0 + 5.5),
          5.2,
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _YearInBeadsPainter oldDelegate) {
    if (oldDelegate.colors.length != colors.length) return true;
    for (var i = 0; i < colors.length; i++) {
      if (oldDelegate.colors[i] != colors[i]) return true;
    }
    return false;
  }
}

// =============================================================================
// 2. CALM ROOM (BREATHWORK SPHERE + 5-4-3-2-1 GROUNDING + WORRY DISSOLVER + GRATITUDE JAR)
// =============================================================================
enum _BreathProtocol {
  box('Box 4-4-4-4', [
    ('Inhale gently', 4, 1.0),
    ('Hold soft', 4, 1.0),
    ('Exhale slow', 4, 0.56),
    ('Rest empty', 4, 0.56),
  ]),
  sleep478('4-7-8 Sleep', [
    ('Inhale nose', 4, 1.0),
    ('Hold calm', 7, 1.0),
    ('Exhale mouth', 8, 0.54),
  ]),
  sigh('Physiological Sigh', [
    ('Deep inhale', 3, 0.92),
    ('Top-up sip', 1, 1.06),
    ('Long exhale', 6, 0.54),
  ]);

  const _BreathProtocol(this.label, this.phases);
  final String label;
  final List<(String, int, double)> phases;
}

class _CalmRoomTab extends StatefulWidget {
  const _CalmRoomTab({required this.controller});
  final TempoController controller;

  @override
  State<_CalmRoomTab> createState() => _CalmRoomTabState();
}

class _CalmRoomTabState extends State<_CalmRoomTab> {
  // Breathwork
  _BreathProtocol _protocol = _BreathProtocol.box;
  bool _breathing = false;
  int _phaseIdx = 0;
  int _phaseElapsed = 0;
  Timer? _breathTimer;

  // 5-4-3-2-1 Grounding
  final Set<int> _grounded = {};

  // "Let It Go" Worry Dissolver
  final TextEditingController _worryCtrl = TextEditingController();
  double _dissolveProgress = 0.0;
  Timer? _dissolveTimer;
  bool _justDissolved = false;

  // Frosted Gratitude Jar
  final TextEditingController _gratitudeCtrl = TextEditingController();
  GratitudeEntry? _pulledMemory;

  @override
  void dispose() {
    _breathTimer?.cancel();
    _dissolveTimer?.cancel();
    _worryCtrl.dispose();
    _gratitudeCtrl.dispose();
    super.dispose();
  }

  void _toggleBreath() {
    if (_breathing) {
      _breathTimer?.cancel();
      setState(() {
        _breathing = false;
        _phaseIdx = 0;
        _phaseElapsed = 0;
      });
      return;
    }
    SoundHaptics.tap();
    setState(() {
      _breathing = true;
      _phaseIdx = 0;
      _phaseElapsed = 0;
    });
    _breathTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_breathing) return;
      final phases = _protocol.phases;
      final dur = phases[_phaseIdx].$2;
      if (_phaseElapsed + 1 >= dur) {
        SoundHaptics.tap();
        setState(() {
          _phaseIdx = (_phaseIdx + 1) % phases.length;
          _phaseElapsed = 0;
        });
      } else {
        setState(() => _phaseElapsed++);
      }
    });
  }

  void _startDissolve() {
    if (_worryCtrl.text.trim().isEmpty) return;
    _dissolveTimer?.cancel();
    setState(() => _justDissolved = false);
    _dissolveTimer = Timer.periodic(const Duration(milliseconds: 50), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        _dissolveProgress = (_dissolveProgress + 0.035).clamp(0.0, 1.0);
      });
      if (_dissolveProgress >= 1.0) {
        t.cancel();
        SoundHaptics.checkDone();
        widget.controller.lifeOs.awardClayAndPersist(6);
        setState(() {
          _worryCtrl.clear();
          _dissolveProgress = 0.0;
          _justDissolved = true;
        });
      }
    });
  }

  void _cancelDissolve() {
    _dissolveTimer?.cancel();
    if (_dissolveProgress < 1.0 && mounted) {
      setState(() => _dissolveProgress = 0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = widget.controller.lifeOs;
    final phase = _protocol.phases[_phaseIdx];
    final targetScale = _breathing ? phase.$3 : 0.72;
    final remaining = math.max(1, phase.$2 - _phaseElapsed);

    const groundingSteps = [
      (5, 'Things you can see around you'),
      (4, 'Textures you can physically feel'),
      (3, 'Quiet sounds you can hear'),
      (2, 'Scents in the air'),
      (1, 'Thing you appreciate right now'),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 136),
      children: [
        // 1. Breathwork Sphere
        ClayCard(
          borderRadius: 28,
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              Row(
                children: [
                  const ClaySculpture(
                    assetName: 'mind_calm.png',
                    fallbackIcon: LucideIcons.wind,
                    fallbackColor: Color(0xFF2DA87F),
                    size: 50,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Breathwork Sphere',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          'Slow nervous system reset with gentle haptics',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _BreathProtocol.values.map((proto) {
                  return ClayChip(
                    label: proto.label,
                    selected: _protocol == proto,
                    color: const Color(0xFF2DA87F),
                    onTap: () {
                      _breathTimer?.cancel();
                      setState(() {
                        _protocol = proto;
                        _breathing = false;
                        _phaseIdx = 0;
                        _phaseElapsed = 0;
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 174,
                child: Center(
                  child: AnimatedScale(
                    scale: targetScale,
                    duration: Duration(
                      milliseconds: _breathing ? phase.$2 * 900 : 450,
                    ),
                    curve: Curves.easeInOutSine,
                    child: Container(
                      width: 152,
                      height: 152,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          center: const Alignment(-0.3, -0.35),
                          colors: [
                            const Color(0xFFA7E8D0),
                            const Color(0xFF2DA87F).withValues(alpha: 0.85),
                            const Color(0xFF6661E8).withValues(alpha: 0.72),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF2DA87F)
                                .withValues(alpha: _breathing ? 0.36 : 0.18),
                            blurRadius: _breathing ? 32 : 16,
                            spreadRadius: _breathing ? 6 : 0,
                          ),
                        ],
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _breathing ? phase.$1 : 'Ready',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            if (_breathing)
                              Text(
                                '${remaining}s',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 22,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              ClayButton(
                label: _breathing ? 'Pause Breathwork' : 'Start Guided Breath',
                icon: _breathing ? LucideIcons.pause : LucideIcons.play,
                color: const Color(0xFF2DA87F),
                expanded: true,
                onPressed: _toggleBreath,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. 5-4-3-2-1 Sensory Grounding
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '5-4-3-2-1 Grounding',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (_grounded.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(() => _grounded.clear()),
                      child: const Text('Reset'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              ...groundingSteps.map((step) {
                final done = _grounded.contains(step.$1);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      SoundHaptics.tap();
                      setState(() {
                        if (done) {
                          _grounded.remove(step.$1);
                        } else {
                          _grounded.add(step.$1);
                        }
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: done
                            ? const Color(0xFF2DA87F).withValues(alpha: 0.14)
                            : p.clayWell,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: done
                                  ? const Color(0xFF2DA87F)
                                  : p.claySurface,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '${step.$1}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: done ? Colors.white : p.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              step.$2,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    decoration: done
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                            ),
                          ),
                          if (done)
                            const Icon(
                              LucideIcons.check,
                              size: 16,
                              color: Color(0xFF2DA87F),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. "Let It Go" Worry Dissolver (never saved!)
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '"Let It Go" Worry Dissolver',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 3),
              Text(
                'Type a heavy thought, then press & hold to let it vanish forever.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              AnimatedOpacity(
                opacity: (1.0 - _dissolveProgress).clamp(0.05, 1.0),
                duration: const Duration(milliseconds: 60),
                child: TextField(
                  controller: _worryCtrl,
                  onChanged: (_) {
                    if (_justDissolved) setState(() => _justDissolved = false);
                  },
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Write what is weighing on your mind...',
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (_justDissolved)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Released into the breeze. Not stored anywhere.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: const Color(0xFF2DA87F),
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              GestureDetector(
                onTapDown: (_) => _startDissolve(),
                onTapUp: (_) => _cancelDissolve(),
                onTapCancel: _cancelDissolve,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        color: p.deadline.withValues(alpha: 0.16),
                        alignment: Alignment.center,
                        child: Text(
                          _dissolveProgress > 0
                              ? 'Releasing... ${(_dissolveProgress * 100).round()}%'
                              : 'Press & Hold to Dissolve',
                          style: Theme.of(context)
                              .textTheme
                              .labelLarge
                              ?.copyWith(color: p.deadline),
                        ),
                      ),
                      Positioned.fill(
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: _dissolveProgress,
                          child: Container(
                            color: p.deadline.withValues(alpha: 0.28),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Frosted Gratitude Jar
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Frosted Gratitude Jar',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${los.gratitudeJar.length} notes',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _gratitudeCtrl,
                      onSubmitted: (_) async {
                        if (_gratitudeCtrl.text.trim().isEmpty) return;
                        await los.addGratitude(_gratitudeCtrl.text);
                        _gratitudeCtrl.clear();
                      },
                      decoration: const InputDecoration(
                        hintText: 'One small thing you are grateful for...',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ClayIconButton(
                    icon: LucideIcons.plus,
                    tooltip: 'Drop into jar',
                    filled: true,
                    color: p.sunshine,
                    onPressed: () async {
                      if (_gratitudeCtrl.text.trim().isEmpty) return;
                      await los.addGratitude(_gratitudeCtrl.text);
                      _gratitudeCtrl.clear();
                    },
                  ),
                ],
              ),
              if (los.gratitudeJar.isNotEmpty) ...[
                const SizedBox(height: 12),
                ClayButton(
                  label: 'Pull Random Memory',
                  icon: LucideIcons.sparkles,
                  color: p.accent,
                  compact: true,
                  onPressed: () {
                    SoundHaptics.tap();
                    final r = math.Random();
                    setState(() {
                      _pulledMemory =
                          los.gratitudeJar[r.nextInt(los.gratitudeJar.length)];
                    });
                  },
                ),
                if (_pulledMemory != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.sunshine.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: p.sunshine.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _pulledMemory!.text,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateFormat('EEE, d MMM').format(_pulledMemory!.createdAt),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                ...los.gratitudeJar.take(5).map(
                      (g) => Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                g.text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Delete memory',
                              onPressed: () async {
                                if (!await confirmDotaroDelete(
                                  context,
                                  title: 'Remove gratitude note?',
                                  message: 'Delete this memory from your Gratitude Jar?',
                                )) {
                                  return;
                                }
                                if (mounted && _pulledMemory?.id == g.id) {
                                  setState(() => _pulledMemory = null);
                                }
                                await los.deleteGratitude(g.id);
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
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// 3. INTERACTIVE KILN SANCTUARY (6 REAL 3D COLLECTIBLES + PERSONAL REWARDS)
// =============================================================================
class _KilnSanctuaryTab extends StatelessWidget {
  const _KilnSanctuaryTab({required this.controller});
  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = controller.lifeOs;
    const catalog = KilnVesselSpec.catalog;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 136),
      children: [
        // Clay Drops Balance Banner
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: p.sunshine.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(LucideIcons.flame, color: p.sunshine, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${los.clayDrops} Clay Drops',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Text(
                      '${los.unlockedKilnIds.length}/${catalog.length} ceramic vessels fired · earn Clay from focus, workouts, runs & check-ins',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Text(
          'Ceramic Display Shelf',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 10),

        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: catalog.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.78,
          ),
          itemBuilder: (context, idx) {
            final v = catalog[idx];
            final unlocked = los.unlockedKilnIds.contains(v.id);
            final canAfford = los.clayDrops >= v.cost;

            return ClayCard(
              borderRadius: 26,
              padding: const EdgeInsets.all(12),
              onTap: () => _inspectVessel(context, v, unlocked, canAfford),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Align(
                    alignment: Alignment.topRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: unlocked
                            ? const Color(0xFF2DA87F).withValues(alpha: 0.16)
                            : p.clayWell,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        unlocked ? 'Fired' : '${v.cost} Clay',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: unlocked
                                  ? const Color(0xFF2DA87F)
                                  : (canAfford ? p.sunshine : p.textMuted),
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Opacity(
                        opacity: unlocked ? 1.0 : 0.42,
                        child: ClaySculpture(
                          assetName: v.assetName,
                          fallbackIcon: LucideIcons.sparkles,
                          fallbackColor: p.sunshine,
                          size: 76,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    v.name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontSize: 12,
                          height: 1.18,
                        ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 20),

        // Guilt-Free Personal Rewards
        Row(
          children: [
            Expanded(
              child: Text(
                'Guilt-Free Personal Rewards',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ClayChip(
              label: 'Add Reward',
              icon: LucideIcons.plus,
              selected: false,
              color: p.accent,
              onTap: () => _addRewardDialog(context),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (los.personalRewards.isEmpty)
          ClayCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(18),
            child: Text(
              'Create custom treats you can redeem guilt-free with your Clay Drops (e.g. "Specialty Matcha", "2h Gaming Night", "Bookstore Visit").',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          ...los.personalRewards.map((r) {
            final affordable = los.clayDrops >= r.cost;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ClayCard(
                borderRadius: 22,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.title,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            '${r.cost} Clay · redeemed ${r.redeemedCount}×',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    ClayButton(
                      label: 'Redeem',
                      color: affordable ? p.routine : p.clayWell,
                      textColor: affordable ? Colors.white : p.textMuted,
                      compact: true,
                      onPressed: () async {
                        final ok = await los.redeemPersonalReward(r.id);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Enjoy "${r.title}" — you earned it!'
                                    : 'Need ${r.cost - los.clayDrops} more Clay Drops.',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Delete reward',
                      onPressed: () async {
                        if (await confirmDotaroDelete(
                          context,
                          title: 'Delete "${r.title}"?',
                          message: 'Remove this personal reward?',
                        )) {
                          await los.deletePersonalReward(r.id);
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
              ),
            );
          }),
      ],
    );
  }

  void _inspectVessel(
    BuildContext context,
    KilnVesselSpec v,
    bool unlocked,
    bool canAfford,
  ) {
    final p = TempoPalette.of(context);
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: false,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
        decoration: BoxDecoration(
          color: p.canvasBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          border: Border.all(color: p.clayBorder),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClaySculpture(
              assetName: v.assetName,
              fallbackIcon: LucideIcons.sparkles,
              fallbackColor: p.sunshine,
              size: 124,
            ),
            const SizedBox(height: 12),
            Text(v.name, style: Theme.of(ctx).textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(
              v.glazeStory,
              textAlign: TextAlign.center,
              style: Theme.of(ctx).textTheme.bodyMedium,
            ),
            const SizedBox(height: 18),
            if (unlocked)
              ClayButton(
                label: 'Displayed on Your Shelf',
                icon: LucideIcons.check,
                color: p.routine,
                expanded: true,
                onPressed: () => Navigator.of(ctx).pop(),
              )
            else
              ClayButton(
                label: canAfford
                    ? 'Fire in Kiln (${v.cost} Clay)'
                    : 'Need ${v.cost - controller.lifeOs.clayDrops} More Clay',
                icon: LucideIcons.flame,
                color: canAfford ? p.sunshine : p.clayWell,
                textColor: canAfford ? Colors.white : p.textMuted,
                expanded: true,
                onPressed: () async {
                  final ok = await controller.lifeOs.fireKilnVessel(v);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'Fired "${v.name}" on your Ceramic Shelf!'
                              : 'Keep completing dots & workouts to earn Clay Drops.',
                        ),
                      ),
                    );
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  void _addRewardDialog(BuildContext context) {
    final titleCtrl = TextEditingController();
    final costCtrl = TextEditingController(text: '40');
    String? errorMsg;
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New Personal Reward'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Treat name',
                  hintText: 'Specialty Matcha Latte',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: costCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Clay Drop cost'),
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
                final cost = int.tryParse(costCtrl.text.trim()) ?? 0;
                if (titleCtrl.text.trim().isEmpty || cost < 5) {
                  setS(() => errorMsg = 'Enter a treat name and cost (at least 5 Clay).');
                  return;
                }
                controller.lifeOs.addPersonalReward(titleCtrl.text, cost);
                Navigator.of(ctx).pop();
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        titleCtrl.dispose();
        costCtrl.dispose();
      });
    });
  }
}
