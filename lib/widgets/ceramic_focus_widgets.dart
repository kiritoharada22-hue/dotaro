import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../services/sound_haptics.dart';
import '../theme/tempo_theme.dart';
import 'clay_motion.dart';

/// ---------------------------------------------------------------------------
/// 1. MINIMALIST CERAMIC KILN VESSEL PROGRESS INDICATOR
/// Subtle stoneware pottery silhouette that glazes smoothly from raw warm clay
/// to glazed terracotta as your focus sprint progresses (0% -> 100%).
/// ---------------------------------------------------------------------------
class CeramicKilnVessel extends StatelessWidget {
  const CeramicKilnVessel({
    super.key,
    required this.progress,
    required this.glazeColor,
    this.size = 44,
  });

  final double progress;
  final Color glazeColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CeramicVesselPainter(
          progress: progress.clamp(0.0, 1.0),
          glazeColor: glazeColor,
          rawClayColor: p.isDark ? const Color(0xFF3E3530) : const Color(0xFFE6DCCE),
          rimColor: p.isDark ? const Color(0xFF5A4E47) : const Color(0xFFCBBBA8),
        ),
      ),
    );
  }
}

class _CeramicVesselPainter extends CustomPainter {
  _CeramicVesselPainter({
    required this.progress,
    required this.glazeColor,
    required this.rawClayColor,
    required this.rimColor,
  });

  final double progress;
  final Color glazeColor;
  final Color rawClayColor;
  final Color rimColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Hand-thrown ceramic bud-vase silhouette
    final path = Path()
      ..moveTo(w * 0.34, h * 0.14)
      ..lineTo(w * 0.66, h * 0.14)
      ..cubicTo(w * 0.64, h * 0.28, w * 0.86, h * 0.44, w * 0.82, h * 0.72)
      ..cubicTo(w * 0.79, h * 0.88, w * 0.68, h * 0.92, w * 0.50, h * 0.92)
      ..cubicTo(w * 0.32, h * 0.92, w * 0.21, h * 0.88, w * 0.18, h * 0.72)
      ..cubicTo(w * 0.14, h * 0.44, w * 0.36, h * 0.28, w * 0.34, h * 0.14)
      ..close();

    // Base bisque clay body
    canvas.drawPath(path, Paint()..color = rawClayColor);

    // Rising kiln glaze fill clipped cleanly to vessel silhouette
    if (progress > 0.01) {
      canvas.save();
      canvas.clipPath(path);
      final fillTop = h * (0.92 - 0.78 * progress);
      final glazeRect = Rect.fromLTWH(0, fillTop, w, h - fillTop);
      canvas.drawRect(
        glazeRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(glazeColor, Colors.white, 0.24)!,
              glazeColor,
              Color.lerp(glazeColor, Colors.black, 0.16)!,
            ],
          ).createShader(glazeRect),
      );
      canvas.restore();
    }

    // Subtle sculpted highlight & rim outline
    canvas.drawPath(
      path,
      Paint()
        ..color = rimColor.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.14),
        width: w * 0.32,
        height: h * 0.07,
      ),
      Paint()..color = rimColor,
    );
  }

  @override
  bool shouldRepaint(covariant _CeramicVesselPainter old) =>
      old.progress != progress ||
      old.glazeColor != glazeColor ||
      old.rawClayColor != rawClayColor;
}

/// ---------------------------------------------------------------------------
/// 2. TACTILE THUMB-DRAGGABLE CLAY DIAL
/// Inspired by mechanical kitchen timers & Opal/Endel circular dials:
/// - Wraps Dotaro's breathing `OrganicClayContour`
/// - Recessed circular stoneware groove with 15-min detent ticks
/// - Drag the sculpted ceramic thumb bead around the ring when paused to dial
///   5m–90m in tactile 5-minute steps!
/// ---------------------------------------------------------------------------
class DraggableClayDial extends StatefulWidget {
  const DraggableClayDial({
    super.key,
    required this.accent,
    required this.progress,
    required this.active,
    required this.dialEnabled,
    required this.minutes,
    required this.onMinutesChanged,
    required this.child,
    this.breathScale = 1.0,
    this.size = 248,
  });

  final Color accent;
  final double progress;
  final bool active;
  final bool dialEnabled;
  final int minutes;
  final ValueChanged<int> onMinutesChanged;
  final Widget child;
  final double breathScale;
  final double size;

  @override
  State<DraggableClayDial> createState() => _DraggableClayDialState();
}

class _DraggableClayDialState extends State<DraggableClayDial> {
  int _lastReportedMins = 25;

  void _handleDragOffset(Offset localPos, double effectiveSize) {
    if (!widget.dialEnabled) return;
    final center = Offset(effectiveSize / 2, effectiveSize / 2);
    final dx = localPos.dx - center.dx;
    final dy = localPos.dy - center.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist < 42) return; // Ignore accidental center taps

    // Angle starting from 12 o'clock (-pi/2), sweeping clockwise 0..2pi
    var angle = math.atan2(dy, dx) + math.pi / 2;
    if (angle < 0) angle += math.pi * 2;
    final rawMins = (angle / (math.pi * 2)) * 90.0;
    final snapped = ((rawMins / 5.0).round() * 5).clamp(5, 90);
    if (snapped != _lastReportedMins) {
      _lastReportedMins = snapped;
      SoundHaptics.tap();
      widget.onMinutesChanged(snapped);
    }
  }

  @override
  void didUpdateWidget(covariant DraggableClayDial oldWidget) {
    super.didUpdateWidget(oldWidget);
    _lastReportedMins = widget.minutes;
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveSize = math.min(
          widget.size,
          (constraints.maxWidth - 4).clamp(176.0, widget.size),
        );
        final dialFraction = (widget.minutes / 90.0).clamp(0.05, 1.0);
        // Leave generous outer margin so the 28px thumb bead never clips!
        final ringRadius = effectiveSize * 0.415;
        final thumbAngle = -math.pi / 2 + dialFraction * math.pi * 2;
        final thumbX = effectiveSize / 2 + math.cos(thumbAngle) * ringRadius;
        final thumbY = effectiveSize / 2 + math.sin(thumbAngle) * ringRadius;

        return GestureDetector(
          onPanStart: widget.dialEnabled
              ? (d) => _handleDragOffset(d.localPosition, effectiveSize)
              : null,
          onPanUpdate: widget.dialEnabled
              ? (d) => _handleDragOffset(d.localPosition, effectiveSize)
              : null,
          child: SizedBox(
            width: effectiveSize,
            height: effectiveSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: Size.square(effectiveSize),
                  painter: _DialRingPainter(
                    accent: widget.accent,
                    trackColor: p.clayWell,
                    tickColor: p.textMuted.withValues(alpha: 0.35),
                    fraction:
                        widget.dialEnabled ? dialFraction : widget.progress,
                    ringRadius: ringRadius,
                  ),
                ),
                AnimatedScale(
                  scale: widget.breathScale,
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeInOutSine,
                  child: OrganicClayContour(
                    color: widget.accent,
                    size: effectiveSize * 0.72,
                    progress: widget.progress,
                    active: widget.active,
                    child: widget.child,
                  ),
                ),
                if (widget.dialEnabled)
                  Positioned(
                    left: thumbX - 13,
                    top: thumbY - 13,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.claySurfaceElevated,
                        border: Border.all(color: widget.accent, width: 2.8),
                        boxShadow: [
                          BoxShadow(
                            color: widget.accent.withValues(alpha: 0.34),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: widget.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DialRingPainter extends CustomPainter {
  _DialRingPainter({
    required this.accent,
    required this.trackColor,
    required this.tickColor,
    required this.fraction,
    required this.ringRadius,
  });

  final Color accent;
  final Color trackColor;
  final Color tickColor;
  final double fraction;
  final double ringRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: ringRadius);

    // Recessed clay track
    canvas.drawCircle(
      center,
      ringRadius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7,
    );

    // 18 subtle stoneware 5-minute tick marks (major every 15m)
    for (var i = 0; i < 18; i++) {
      final a = -math.pi / 2 + (i / 18.0) * math.pi * 2;
      final isMajor = i % 3 == 0;
      final r1 = ringRadius - (isMajor ? 6 : 3);
      final r2 = ringRadius + (isMajor ? 6 : 3);
      canvas.drawLine(
        Offset(center.dx + math.cos(a) * r1, center.dy + math.sin(a) * r1),
        Offset(center.dx + math.cos(a) * r2, center.dy + math.sin(a) * r2),
        Paint()
          ..color = tickColor
          ..strokeWidth = isMajor ? 2.0 : 1.1
          ..strokeCap = StrokeCap.round,
      );
    }

    // Active warm clay arc
    final sweep = 2 * math.pi * fraction.clamp(0.02, 1.0);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = accent.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _DialRingPainter old) =>
      old.fraction != fraction ||
      old.accent != accent ||
      old.trackColor != trackColor;
}

/// ---------------------------------------------------------------------------
/// 3. TACTILE CERAMIC VINYL TURNTABLE DISC (24/7 Radio Centerpiece)
/// Minimalist matte ceramic platter + concentric vinyl grooves + animated
/// pivoting tonearm that smoothly parks when paused (and respects Reduce Motion).
/// ---------------------------------------------------------------------------
class CeramicVinylDisc extends StatefulWidget {
  const CeramicVinylDisc({
    super.key,
    required this.playing,
    required this.labelColor,
    this.size = 76,
  });

  final bool playing;
  final Color labelColor;
  final double size;

  @override
  State<CeramicVinylDisc> createState() => _CeramicVinylDiscState();
}

class _CeramicVinylDiscState extends State<CeramicVinylDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinCtrl;

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    );
  }

  @override
  void dispose() {
    _spinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    if (widget.playing && !disableAnim) {
      if (!_spinCtrl.isAnimating) _spinCtrl.repeat();
    } else if (_spinCtrl.isAnimating) {
      _spinCtrl.stop();
    }

    return SizedBox(
      width: widget.size + 14,
      height: widget.size,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          AnimatedBuilder(
            animation: _spinCtrl,
            builder: (context, child) {
              return Transform.rotate(
                angle: _spinCtrl.value * math.pi * 2,
                child: child,
              );
            },
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.isDark
                    ? const Color(0xFF171311)
                    : const Color(0xFF2D2521),
                boxShadow: [
                  BoxShadow(
                    color: p.clayShadow.withValues(alpha: p.isDark ? 0.55 : 0.30),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: CustomPaint(
                painter: _VinylGroovesPainter(labelColor: widget.labelColor),
                child: Center(
                  child: Container(
                    width: widget.size * 0.34,
                    height: widget.size * 0.34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.labelColor,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.45),
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.claySurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Minimalist ceramic tonearm pivoting gracefully onto the vinyl
          Positioned(
            right: 2,
            top: 8,
            child: AnimatedRotation(
              turns: widget.playing ? 0.065 : 0.0,
              alignment: Alignment.topCenter,
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeInOutCubicEmphasized,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.claySurfaceElevated,
                      border: Border.all(color: p.clayBorder, width: 1.5),
                    ),
                  ),
                  Container(
                    width: 2.5,
                    height: widget.size * 0.48,
                    decoration: BoxDecoration(
                      color: p.textMuted.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Icon(
                    LucideIcons.circleDot,
                    size: 9,
                    color: widget.labelColor,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VinylGroovesPainter extends CustomPainter {
  _VinylGroovesPainter({required this.labelColor});
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final groovePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (final factor in const [0.46, 0.39, 0.32, 0.25]) {
      canvas.drawCircle(center, size.width * factor, groovePaint);
    }

    // Subtle sheen arc so rotation is pleasantly legible
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: size.width * 0.37),
      -math.pi * 0.35,
      math.pi * 0.22,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _VinylGroovesPainter old) =>
      old.labelColor != labelColor;
}
