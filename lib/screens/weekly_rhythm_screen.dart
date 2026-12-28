import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/models.dart';
import '../domain/repeat_engine.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';

/// "Dotaro Wrapped" — Shareable Weekly Ceramic Rhythm Story Card.
/// Draws a flowing 7-day ceramic dot constellation echoing Dotaro's 3-bead
/// porcelain brand logo, colored by daily energy and sized by completion rhythm,
/// with 1-tap crisp 3x PNG share/export!
class WeeklyRhythmScreen extends StatefulWidget {
  const WeeklyRhythmScreen({super.key, required this.controller});

  final TempoController controller;

  static Future<void> open(
    BuildContext context, {
    required TempoController controller,
  }) {
    final p = TempoPalette.of(context);
    return ClayMorphRoute.pushFromContext<void>(
      originContext: context,
      sourceColor: p.claySurface,
      sourceRadius: 24,
      builder: (_) => WeeklyRhythmScreen(controller: controller),
    );
  }

  @override
  State<WeeklyRhythmScreen> createState() => _WeeklyRhythmScreenState();
}

class _WeeklyRhythmScreenState extends State<WeeklyRhythmScreen> {
  final GlobalKey _posterKey = GlobalKey();
  bool _darkPoster = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _darkPoster = widget.controller.settings.themeMode == ThemeMode.dark;
  }

  Future<void> _sharePosterPng() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    ui.Image? image;
    try {
      final boundary = _posterKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final box = context.findRenderObject() as RenderBox?;
      final origin = (box != null && box.hasSize)
          ? box.localToGlobal(Offset.zero) & box.size
          : const Rect.fromLTWH(0, 0, 120, 120);
      image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final bytes = byteData.buffer.asUint8List();
      SoundHaptics.celebrate();
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              mimeType: 'image/png',
              name: 'dotaro-weekly-rhythm.png',
            ),
          ],
          text: 'My weekly ceramic rhythm on Dotaro — Every dot in sight.',
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              kIsWeb
                  ? 'Weekly Ceramic Rhythm rendered crisp! Take a screenshot or export on mobile.'
                  : 'Could not open share sheet right now.',
            ),
          ),
        );
      }
    } finally {
      image?.dispose();
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final ctrl = widget.controller;
    final now = DateTime.now();
    final today = RepeatEngine.dateOnly(now);
    final weekStart =
        today.subtract(Duration(days: today.weekday - DateTime.monday));
    final weekEnd = weekStart.add(const Duration(days: 6));

    // Build 7-day dot data (Mon .. Sun)
    final daysData = <_DayDotNode>[];
    var totalDotsDone = 0;
    var activeDaysCount = 0;
    var peakDayIdx = 0;
    var peakCount = -1;

    for (var i = 0; i < 7; i++) {
      final d = weekStart.add(Duration(days: i));
      final key = RepeatEngine.dateKey(d);
      final doneCount = ctrl.completions
          .where((c) => c.dateKey == key && c.state == CompletionState.done)
          .length;
      final energy = ctrl.settings.energyForDateKey(key);
      totalDotsDone += doneCount;
      if (doneCount > 0) activeDaysCount++;
      if (doneCount > peakCount) {
        peakCount = doneCount;
        peakDayIdx = i;
      }
      daysData.add(
        _DayDotNode(
          label: DateFormat('E').format(d).substring(0, 1),
          count: doneCount,
          energy: energy,
          isToday: d == today,
        ),
      );
    }

    // Weekly focus minutes
    final weekFocusMins = ctrl.focusSessions
        .where(
          (s) =>
              !RepeatEngine.dateOnly(s.startedAt).isBefore(weekStart) &&
              !RepeatEngine.dateOnly(s.startedAt).isAfter(weekEnd),
        )
        .fold<int>(0, (sum, s) => sum + s.durationMinutes);
    final weekVessels = ctrl.focusSessions
        .where(
          (s) =>
              s.completed &&
              !RepeatEngine.dateOnly(s.startedAt).isBefore(weekStart) &&
              !RepeatEngine.dateOnly(s.startedAt).isAfter(weekEnd),
        )
        .length;

    // Best routine this week
    final routines = ctrl.items
        .where((i) => !i.isDeleted && i.type == ItemType.routine)
        .toList();
    String bestRoutineName = 'Building rhythm';
    var bestStreak = -1;
    for (final r in routines) {
      final st = ctrl.streakFor(r, today: now);
      if (st.currentStreak > bestStreak) {
        bestStreak = st.currentStreak;
        bestRoutineName = r.title;
      }
    }

    final poeticLine = activeDaysCount >= 6
        ? 'A luminous, unbroken rhythm.'
        : (activeDaysCount >= 3
            ? 'Steady hands, calm momentum.'
            : 'Quietly laying warm foundations.');

    final posterPalette = TempoPalette.forPreset(
      TempoThemePreset.fromKey(ctrl.settings.themePreset),
      _darkPoster ? Brightness.dark : Brightness.light,
    );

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
                      'Weekly Rhythm',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  ClayChip(
                    label: _darkPoster ? 'Obsidian' : 'Porcelain',
                    icon: _darkPoster ? LucideIcons.moon : LucideIcons.sun,
                    selected: true,
                    color: _darkPoster ? p.accent : p.textPrimary,
                    onTap: () => setState(() => _darkPoster = !_darkPoster),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Shareable Sculpted Ceramic Poster Card
              RepaintBoundary(
                key: _posterKey,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: _darkPoster
                          ? [
                              const Color(0xFF1A1A24),
                              const Color(0xFF101016),
                            ]
                          : [
                              const Color(0xFFFFFFFF),
                              const Color(0xFFF3F2F8),
                            ],
                    ),
                    borderRadius: BorderRadius.circular(34),
                    border: Border.all(
                      color: posterPalette.clayBorder,
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: p.clayShadow
                            .withValues(alpha: p.isDark ? 0.55 : 0.28),
                        blurRadius: 28,
                        offset: const Offset(0, 14),
                        spreadRadius: -4,
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: posterPalette.schedule.withValues(
                                alpha: _darkPoster ? 0.24 : 0.14,
                              ),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Text(
                              'WEEKLY RHYTHM',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: posterPalette.schedule,
                                    letterSpacing: 0.9,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              weekStart.month == weekEnd.month
                                  ? '${weekStart.day}–${DateFormat('d MMM').format(weekEnd)}'
                                  : '${DateFormat('d MMM').format(weekStart)}–${DateFormat('d MMM').format(weekEnd)}',
                              textAlign: TextAlign.right,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: posterPalette.textMuted,
                                  ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        poeticLine,
                        style: Theme.of(context)
                            .textTheme
                            .displaySmall
                            ?.copyWith(
                              color: posterPalette.textPrimary,
                              height: 1.15,
                            ),
                      ),
                      const SizedBox(height: 18),

                      // 7-Day Dotaro Logo Constellation Trail
                      Container(
                        height: 174,
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                        decoration: BoxDecoration(
                          color: _darkPoster
                              ? const Color(0xFF13131B)
                              : const Color(0xFFF7F6FB),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: posterPalette.clayBorder.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                        child: CustomPaint(
                          painter: _ConstellationTrailPainter(
                            nodes: daysData,
                            peakIndex: peakCount > 0 ? peakDayIdx : -1,
                            palette: posterPalette,
                            isDark: _darkPoster,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 2x2 Bento Stat Tiles
                      Row(
                        children: [
                          Expanded(
                            child: _PosterStatTile(
                              label: 'Dots Done',
                              value: '$totalDotsDone',
                              accent: posterPalette.routine,
                              palette: posterPalette,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _PosterStatTile(
                              label: 'Focus Time',
                              value: weekFocusMins >= 60
                                  ? '${(weekFocusMins / 60).toStringAsFixed(1)}h'
                                  : '${weekFocusMins}m',
                              accent: posterPalette.deadline,
                              palette: posterPalette,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _PosterStatTile(
                              label: 'Top Habit',
                              value: bestRoutineName,
                              accent: posterPalette.schedule,
                              palette: posterPalette,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _PosterStatTile(
                              label: 'Vessels',
                              value: '$weekVessels fired',
                              accent: posterPalette.sunshine,
                              palette: posterPalette,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Brand Signature Footer
                      Row(
                        children: [
                          _MiniDotaroBeads(palette: posterPalette),
                          const SizedBox(width: 8),
                          Text(
                            'Dotaro',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(color: posterPalette.textPrimary),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Every dot in sight',
                              textAlign: TextAlign.end,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: posterPalette.textMuted,
                                    letterSpacing: 0.4,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              ClayButton(
                label: 'Share / Save Rhythm Card',
                icon: LucideIcons.share2,
                color: p.deadline,
                expanded: true,
                loading: _exporting,
                onPressed: _sharePosterPng,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayDotNode {
  const _DayDotNode({
    required this.label,
    required this.count,
    required this.energy,
    required this.isToday,
  });

  final String label;
  final int count;
  final DailyEnergyLevel? energy;
  final bool isToday;
}

class _ConstellationTrailPainter extends CustomPainter {
  _ConstellationTrailPainter({
    required this.nodes,
    required this.peakIndex,
    required this.palette,
    required this.isDark,
  });

  final List<_DayDotNode> nodes;
  final int peakIndex;
  final TempoPalette palette;
  final bool isDark;

  Color _nodeColor(_DayDotNode n) {
    if (n.energy == DailyEnergyLevel.high) return palette.schedule;
    if (n.energy == DailyEnergyLevel.steady) return palette.sunshine;
    if (n.energy == DailyEnergyLevel.gentle) return palette.routine;
    if (n.count > 0) return palette.deadline;
    return isDark ? const Color(0xFF423833) : const Color(0xFFD9CEC1);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (nodes.isEmpty) return;
    final maxCount =
        nodes.fold<int>(1, (m, n) => math.max(m, n.count)).toDouble();
    final padX = 24.0;
    final usableW = size.width - padX * 2;
    final stepX = usableW / (nodes.length - 1);

    // Organic gentle wave offsets echoing the flowing S-curve of Dotaro's logo
    final points = <Offset>[];
    for (var i = 0; i < nodes.length; i++) {
      final n = nodes[i];
      final x = padX + i * stepX;
      final normalized = (n.count / maxCount).clamp(0.0, 1.0);
      final wave = math.sin(i * 0.95) * 14.0;
      final y = (size.height * 0.62 - normalized * 46.0 + wave)
          .clamp(28.0, size.height - 44.0);
      points.add(Offset(x, y));
    }

    // Translucent sculpted ribbon weaving smoothly through all 7 dots
    final ribbon = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      ribbon.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    canvas.drawPath(
      ribbon,
      Paint()
        ..color = palette.schedule.withValues(alpha: isDark ? 0.30 : 0.20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      ribbon,
      Paint()
        ..color = Colors.white.withValues(alpha: isDark ? 0.16 : 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    // Draw each 3D sculpted ceramic bead + weekday label
    for (var i = 0; i < nodes.length; i++) {
      final n = nodes[i];
      final pt = points[i];
      final color = _nodeColor(n);
      final r = n.count == 0
          ? 7.5
          : (10.0 + (n.count / maxCount) * 8.5).clamp(10.0, 19.0);

      // Halo on peak day or today
      if (i == peakIndex || n.isToday) {
        canvas.drawCircle(
          pt,
          r + 5.5,
          Paint()
            ..color = color.withValues(alpha: isDark ? 0.28 : 0.18)
            ..style = PaintingStyle.fill,
        );
      }

      // Soft warm drop shadow
      canvas.drawCircle(
        pt.translate(0, 4),
        r,
        Paint()
          ..color = color.withValues(alpha: isDark ? 0.36 : 0.24)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );

      // 3D polymer-clay radial dome shading
      canvas.drawCircle(
        pt,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.4),
            radius: 0.95,
            colors: [
              Color.lerp(color, Colors.white, isDark ? 0.22 : 0.42)!,
              color,
              Color.lerp(color, Colors.black, isDark ? 0.32 : 0.16)!,
            ],
          ).createShader(Rect.fromCircle(center: pt, radius: r)),
      );

      // Weekday initial at bottom
      final tp = TextPainter(
        text: TextSpan(
          text: n.label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: n.isToday ? FontWeight.w800 : FontWeight.w600,
            color: n.isToday ? palette.textPrimary : palette.textMuted,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(pt.dx - tp.width / 2, size.height - 20));
    }
  }

  @override
  bool shouldRepaint(covariant _ConstellationTrailPainter old) {
    if (old.isDark != isDark ||
        old.peakIndex != peakIndex ||
        old.palette.schedule != palette.schedule ||
        old.nodes.length != nodes.length) {
      return true;
    }
    for (var i = 0; i < nodes.length; i++) {
      if (old.nodes[i].count != nodes[i].count ||
          old.nodes[i].energy != nodes[i].energy ||
          old.nodes[i].isToday != nodes[i].isToday) {
        return true;
      }
    }
    return false;
  }
}

class _PosterStatTile extends StatelessWidget {
  const _PosterStatTile({
    required this.label,
    required this.value,
    required this.accent,
    required this.palette,
  });

  final String label;
  final String value;
  final Color accent;
  final TempoPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.clayWell.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.clayBorder.withValues(alpha: 0.65)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: palette.textMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontSize: 14,
                  height: 1.18,
                  color: palette.textPrimary,
                ),
          ),
        ],
      ),
    );
  }
}

class _MiniDotaroBeads extends StatelessWidget {
  const _MiniDotaroBeads({required this.palette});
  final TempoPalette palette;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Bead(color: palette.schedule, size: 7),
        const SizedBox(width: 3),
        _Bead(color: palette.sunshine, size: 8),
        const SizedBox(width: 3),
        _Bead(color: palette.deadline, size: 9),
      ],
    );
  }
}

class _Bead extends StatelessWidget {
  const _Bead({required this.color, required this.size});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
