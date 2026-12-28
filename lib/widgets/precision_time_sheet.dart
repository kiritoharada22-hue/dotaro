import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../services/sound_haptics.dart';
import '../theme/tempo_theme.dart';
import 'clay_glass.dart';
import 'clay_motion.dart';

/// Result from [showPrecisionTimeSheet]: returns the chosen exact minute
/// [time] and an optional [overrideDate] when the user taps a quick jump chip
/// such as "Tomorrow 09:00".
class PrecisionTimeResult {
  const PrecisionTimeResult({required this.time, this.overrideDate});

  final TimeOfDay time;
  final DateTime? overrideDate;
}

/// Tactile Warm Ceramic 1-Minute Precision Time Picker:
/// - Mode 1 ("Wheel"): Dual sculptural iOS-style HH : MM wheels (every 1 minute!)
///   framed in a warm recessed ceramic selection band with detent haptics.
/// - Mode 2 ("Keypad"): Direct 24h HH:MM numeric input + `-5m / -1m / +1m / +5m`
///   micro-nudges for zero-friction exact scheduling (e.g. `14:17`).
/// - Quick-Jump ceramic chips (`In 15m`, `In 1h`, `Tonight 20:00`, `Tomorrow 09:00`).
Future<PrecisionTimeResult?> showPrecisionTimeSheet(
  BuildContext context, {
  required TimeOfDay initialTime,
  String title = 'Set Exact Time',
  Color? accentColor,
  bool showQuickJumps = true,
}) {
  return showModalBottomSheet<PrecisionTimeResult>(
    context: context,
    useRootNavigator: false,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _PrecisionTimeSheet(
      initialTime: initialTime,
      title: title,
      accentColor: accentColor,
      showQuickJumps: showQuickJumps,
    ),
  );
}

class _PrecisionTimeSheet extends StatefulWidget {
  const _PrecisionTimeSheet({
    required this.initialTime,
    required this.title,
    this.accentColor,
    required this.showQuickJumps,
  });

  final TimeOfDay initialTime;
  final String title;
  final Color? accentColor;
  final bool showQuickJumps;

  @override
  State<_PrecisionTimeSheet> createState() => _PrecisionTimeSheetState();
}

class _PrecisionTimeSheetState extends State<_PrecisionTimeSheet> {
  int _modeIndex = 0; // 0 = Wheel, 1 = Direct Keypad
  late int _hour;
  late int _minute;
  late FixedExtentScrollController _hourCtrl;
  late FixedExtentScrollController _minCtrl;
  late TextEditingController _hourTextCtrl;
  late TextEditingController _minTextCtrl;

  @override
  void initState() {
    super.initState();
    _hour = widget.initialTime.hour;
    _minute = widget.initialTime.minute;
    _hourCtrl = FixedExtentScrollController(initialItem: _hour);
    _minCtrl = FixedExtentScrollController(initialItem: _minute);
    _hourTextCtrl = TextEditingController(text: _pad(_hour));
    _minTextCtrl = TextEditingController(text: _pad(_minute));
  }

  @override
  void dispose() {
    _hourCtrl.dispose();
    _minCtrl.dispose();
    _hourTextCtrl.dispose();
    _minTextCtrl.dispose();
    super.dispose();
  }

  String _pad(int v) => v.toString().padLeft(2, '0');

  void _syncWheelAndText(int h, int m, {bool animateWheel = true}) {
    final nextH = h.clamp(0, 23);
    final nextM = m.clamp(0, 59);
    setState(() {
      _hour = nextH;
      _minute = nextM;
      _hourTextCtrl.text = _pad(nextH);
      _minTextCtrl.text = _pad(nextM);
    });
    if (_hourCtrl.hasClients) {
      if (animateWheel) {
        _hourCtrl.animateToItem(
          nextH,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      } else {
        _hourCtrl.jumpToItem(nextH);
      }
    }
    if (_minCtrl.hasClients) {
      if (animateWheel) {
        _minCtrl.animateToItem(
          nextM,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      } else {
        _minCtrl.jumpToItem(nextM);
      }
    }
  }

  void _nudgeMinutes(int delta) {
    SoundHaptics.tap();
    final total = (_hour * 60 + _minute + delta) % (24 * 60);
    final normalized = total < 0 ? total + 24 * 60 : total;
    _syncWheelAndText(normalized ~/ 60, normalized % 60);
  }

  void _commitTextInputs() {
    final h = int.tryParse(_hourTextCtrl.text.trim());
    final m = int.tryParse(_minTextCtrl.text.trim());
    if (h != null) _hour = h.clamp(0, 23);
    if (m != null) _minute = m.clamp(0, 59);
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final accent = widget.accentColor ?? p.schedule;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final now = DateTime.now();
    final in15 = now.add(const Duration(minutes: 15));
    final in1h = now.add(const Duration(hours: 1));
    final tonight = DateTime(now.year, now.month, now.day, 20, 0);
    final tomorrow9 = DateTime(now.year, now.month, now.day + 1, 9, 0);

    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, 14 + bottomInset),
      child: GlassSurface(
        strong: true,
        borderRadius: 32,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Handle pill
                Center(
                  child: Container(
                    width: 40,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: p.clayBorder,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Header + live tabular clock readout
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Exact 1-minute precision',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: p.isDark ? 0.24 : 0.14),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.32),
                        ),
                      ),
                      child: Text(
                        '${_pad(_hour)}:${_pad(_minute)}',
                        style: Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Gliding Wheel / Keypad selector
                ClayMorphSegmentBar(
                  labels: const ['Ceramic Wheel', 'Direct Keypad'],
                  selectedIndex: _modeIndex,
                  height: 40,
                  activeColor: accent,
                  onSelected: (idx) {
                    if (_modeIndex == 1 && idx == 0) {
                      _commitTextInputs();
                      final oldH = _hourCtrl;
                      final oldM = _minCtrl;
                      _hourCtrl = FixedExtentScrollController(initialItem: _hour);
                      _minCtrl = FixedExtentScrollController(initialItem: _minute);
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        oldH.dispose();
                        oldM.dispose();
                      });
                    } else if (idx == 1) {
                      _hourTextCtrl.text = _pad(_hour);
                      _minTextCtrl.text = _pad(_minute);
                    }
                    setState(() => _modeIndex = idx);
                  },
                ),
                const SizedBox(height: 16),

                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: Curves.easeOutCubic,
                  child: _modeIndex == 0
                      ? _buildWheelPicker(context, p, accent)
                      : _buildKeypadPicker(context, p, accent),
                ),

                if (widget.showQuickJumps) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Quick jump',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      ClayChip(
                        label: '+15m (${DateFormat('HH:mm').format(in15)})',
                        icon: LucideIcons.zap,
                        selected: false,
                        color: accent,
                        onTap: () => Navigator.pop(
                          context,
                          PrecisionTimeResult(
                            time: TimeOfDay(
                              hour: in15.hour,
                              minute: in15.minute,
                            ),
                            overrideDate:
                                DateTime(in15.year, in15.month, in15.day),
                          ),
                        ),
                      ),
                      ClayChip(
                        label: '+1h (${DateFormat('HH:mm').format(in1h)})',
                        icon: LucideIcons.clock,
                        selected: false,
                        color: accent,
                        onTap: () => Navigator.pop(
                          context,
                          PrecisionTimeResult(
                            time: TimeOfDay(
                              hour: in1h.hour,
                              minute: in1h.minute,
                            ),
                            overrideDate:
                                DateTime(in1h.year, in1h.month, in1h.day),
                          ),
                        ),
                      ),
                      if (tonight.isAfter(now))
                        ClayChip(
                          label: 'Tonight 20:00',
                          icon: LucideIcons.moon,
                          selected: false,
                          color: p.accent,
                          onTap: () => Navigator.pop(
                            context,
                            PrecisionTimeResult(
                              time: const TimeOfDay(hour: 20, minute: 0),
                              overrideDate: DateTime(
                                tonight.year,
                                tonight.month,
                                tonight.day,
                              ),
                            ),
                          ),
                        ),
                      ClayChip(
                        label: 'Tmr 09:00',
                        icon: LucideIcons.sunrise,
                        selected: false,
                        color: p.sunshine,
                        onTap: () => Navigator.pop(
                          context,
                          PrecisionTimeResult(
                            time: const TimeOfDay(hour: 9, minute: 0),
                            overrideDate: DateTime(
                              tomorrow9.year,
                              tomorrow9.month,
                              tomorrow9.day,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: ClayButton(
                        label: 'Cancel',
                        color: p.clayWell,
                        textColor: p.textSecondary,
                        compact: true,
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ClayButton(
                        label: 'Set ${_pad(_hour)}:${_pad(_minute)}',
                        icon: LucideIcons.check,
                        color: accent,
                        compact: true,
                        expanded: true,
                        onPressed: () {
                          if (_modeIndex == 1) _commitTextInputs();
                          Navigator.pop(
                            context,
                            PrecisionTimeResult(
                              time: TimeOfDay(hour: _hour, minute: _minute),
                            ),
                          );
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

  Widget _buildWheelPicker(
    BuildContext context,
    TempoPalette p,
    Color accent,
  ) {
    return Container(
      key: const ValueKey('wheel-picker'),
      height: 176,
      decoration: BoxDecoration(
        color: p.clayWell,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.clayBorder),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Tactile center selection band
          IgnorePointer(
            child: Container(
              height: 46,
              margin: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: p.claySurfaceElevated,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: accent.withValues(alpha: 0.35),
                  width: 1.4,
                ),
                boxShadow: [
                  BoxShadow(
                    color: p.clayShadow.withValues(alpha: p.isDark ? 0.35 : 0.14),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: ListWheelScrollView.useDelegate(
                  controller: _hourCtrl,
                  itemExtent: 44,
                  perspective: 0.003,
                  diameterRatio: 1.45,
                  physics: const FixedExtentScrollPhysics(),
                  onSelectedItemChanged: (idx) {
                    if (idx != _hour) {
                      SoundHaptics.tap();
                      setState(() => _hour = idx);
                    }
                  },
                  childDelegate: ListWheelChildBuilderDelegate(
                    childCount: 24,
                    builder: (context, idx) {
                      final active = idx == _hour;
                      return Center(
                        child: Text(
                          _pad(idx),
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                fontSize: active ? 26 : 19,
                                color: active
                                    ? p.textPrimary
                                    : p.textMuted.withValues(alpha: 0.65),
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              Text(
                ':',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontSize: 26,
                      color: accent,
                    ),
              ),
              Expanded(
                child: ListWheelScrollView.useDelegate(
                  controller: _minCtrl,
                  itemExtent: 44,
                  perspective: 0.003,
                  diameterRatio: 1.45,
                  physics: const FixedExtentScrollPhysics(),
                  onSelectedItemChanged: (idx) {
                    if (idx != _minute) {
                      SoundHaptics.tap();
                      setState(() => _minute = idx);
                    }
                  },
                  childDelegate: ListWheelChildBuilderDelegate(
                    childCount: 60,
                    builder: (context, idx) {
                      final active = idx == _minute;
                      return Center(
                        child: Text(
                          _pad(idx),
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                fontSize: active ? 26 : 19,
                                color: active
                                    ? p.textPrimary
                                    : p.textMuted.withValues(alpha: 0.65),
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKeypadPicker(
    BuildContext context,
    TempoPalette p,
    Color accent,
  ) {
    return Container(
      key: const ValueKey('keypad-picker'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.clayWell,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.clayBorder),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Text('HOUR (00–23)',
                        style: Theme.of(context).textTheme.labelSmall),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _hourTextCtrl,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(2),
                      ],
                      style: Theme.of(context)
                          .textTheme
                          .displaySmall
                          ?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                      decoration: InputDecoration(
                        fillColor: p.claySurfaceElevated,
                        hintText: '09',
                      ),
                      onChanged: (v) {
                        final parsed = int.tryParse(v);
                        if (parsed != null && parsed >= 0 && parsed <= 23) {
                          setState(() => _hour = parsed);
                        }
                      },
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 18, left: 10, right: 10),
                child: Text(
                  ':',
                  style: Theme.of(context)
                      .textTheme
                      .displaySmall
                      ?.copyWith(color: accent),
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text('MINUTE (00–59)',
                        style: Theme.of(context).textTheme.labelSmall),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _minTextCtrl,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(2),
                      ],
                      style: Theme.of(context)
                          .textTheme
                          .displaySmall
                          ?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                      decoration: InputDecoration(
                        fillColor: p.claySurfaceElevated,
                        hintText: '17',
                      ),
                      onChanged: (v) {
                        final parsed = int.tryParse(v);
                        if (parsed != null && parsed >= 0 && parsed <= 59) {
                          setState(() => _minute = parsed);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              ClayChip(
                label: '-5m',
                selected: false,
                color: accent,
                onTap: () => _nudgeMinutes(-5),
              ),
              ClayChip(
                label: '-1m',
                selected: false,
                color: accent,
                onTap: () => _nudgeMinutes(-1),
              ),
              ClayChip(
                label: '+1m',
                selected: false,
                color: accent,
                onTap: () => _nudgeMinutes(1),
              ),
              ClayChip(
                label: '+5m',
                selected: false,
                color: accent,
                onTap: () => _nudgeMinutes(5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
