import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/physics.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/life_os_models.dart';
import '../services/sound_haptics.dart';
import '../theme/tempo_theme.dart';

/// Maps each of the 6 Dotaro v3.0 worlds to its crisp vector icon.
IconData iconForDotaroWorld(DotaroWorld world) => switch (world) {
      DotaroWorld.today => LucideIcons.sun,
      DotaroWorld.plan => LucideIcons.calendarDays,
      DotaroWorld.focus => LucideIcons.target,
      DotaroWorld.life => LucideIcons.droplets,
      DotaroWorld.mind => LucideIcons.sparkles,
      DotaroWorld.vault => LucideIcons.layers,
    };

/// Dotaro v3.0 Signature Navigation:
/// **Liquid-Bend Zen Pill -> Concentric Frosted Liquid-Glass Crescent**
///
/// - Idle: Single serene horizontal frosted Liquid-Glass pill (`[icon] Today`).
///   Smoothly glides into a tiny whisper-quiet bottom-right orb on scroll-down.
/// - Tapped: Straight pill physically bends via real 60fps spring curvature math
///   into a concentric curved frosted-glass handle (keeping `[icon] Today` inside!),
///   while the outer 6-world Frosted Liquid-Glass Crescent blooms parallel 12px above
///   with real clipped BackdropFilter refraction — leaving ~80% of the app sharp!
/// - Hold & Flick: Press-hold the Zen pill, slide thumb onto any of the 6 worlds
///   along the crescent, and release to teleport in 1 fluid motion.
class LiquidBendCrescentNavbar extends StatefulWidget {
  const LiquidBendCrescentNavbar({
    super.key,
    required this.activeWorld,
    required this.minimized,
    required this.isOpen,
    required this.onToggleOpen,
    required this.onSelectWorld,
    required this.onTapQuickAdd,
  });

  final DotaroWorld activeWorld;
  final bool minimized;
  final bool isOpen;
  final ValueChanged<bool> onToggleOpen;
  final ValueChanged<DotaroWorld> onSelectWorld;
  final void Function(BuildContext originCtx) onTapQuickAdd;

  @override
  State<LiquidBendCrescentNavbar> createState() =>
      _LiquidBendCrescentNavbarState();
}

class _LiquidBendCrescentNavbarState extends State<LiquidBendCrescentNavbar>
    with TickerProviderStateMixin {
  late final AnimationController _bendCtrl;
  late final AnimationController _miniCtrl;
  DotaroWorld? _hoveredWorld;
  bool _dragging = false;

  static const double _stageH = 212.0;
  static const double _outerR = 162.0;
  static const double _innerR = 104.0;
  static const double _midR = 133.0;
  static const double _outerCap = (_outerR - _innerR) / 2.0; // 29px
  static const double _cyOpen = _stageH + 10.0;

  @override
  void initState() {
    super.initState();
    _bendCtrl = AnimationController.unbounded(
      vsync: this,
      value: widget.isOpen ? 1.0 : 0.0,
    );
    _miniCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      reverseDuration: const Duration(milliseconds: 360),
      value: widget.minimized ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant LiquidBendCrescentNavbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isOpen != widget.isOpen) {
      _animateBendTo(widget.isOpen ? 1.0 : 0.0);
    }
    if (oldWidget.minimized != widget.minimized) {
      if (widget.minimized && !widget.isOpen) {
        _miniCtrl.forward();
      } else {
        _miniCtrl.reverse();
      }
    }
  }

  void _animateBendTo(double target) {
    final spring = SpringDescription(
      mass: 1.0,
      stiffness: target > 0.5 ? 250.0 : 290.0,
      damping: target > 0.5 ? 22.0 : 26.0,
    );
    final sim = SpringSimulation(
      spring,
      _bendCtrl.value,
      target,
      _bendCtrl.velocity,
    );
    _bendCtrl.animateWith(sim);
  }

  @override
  void dispose() {
    _bendCtrl.dispose();
    _miniCtrl.dispose();
    super.dispose();
  }

  Offset _degPt(double cx, double cy, double deg, double r) {
    final rad = deg * math.pi / 180.0;
    return Offset(cx + math.cos(rad) * r, cy - math.sin(rad) * r);
  }

  List<(DotaroWorld, Offset)> _outerWorldPositions(double stageW) {
    final cx = stageW / 2.0;
    const startDeg = 148.0;
    const endDeg = 32.0;
    const worlds = DotaroWorld.values;
    final step = (startDeg - endDeg) / (worlds.length - 1);
    return [
      for (var i = 0; i < worlds.length; i++)
        (worlds[i], _degPt(cx, _cyOpen, startDeg - i * step, _midR)),
    ];
  }

  void _handleLongPressStart(LongPressStartDetails details) {
    _dragging = true;
    SoundHaptics.tap();
    if (!widget.isOpen) {
      widget.onToggleOpen(true);
    }
  }

  void _handleLongPressMove(
    LongPressMoveUpdateDetails details,
    double stageW,
  ) {
    if (!_dragging) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(details.globalPosition);
    final cx = stageW / 2.0;
    final scaleFit = (stageW / 374.0).clamp(0.84, 1.0);
    final positions = _outerWorldPositions(stageW);
    DotaroWorld? best;
    var bestDist = 42.0;
    for (final (world, rawPos) in positions) {
      final pos = Offset(
        cx + (rawPos.dx - cx) * scaleFit,
        _cyOpen - (_cyOpen - rawPos.dy) * scaleFit,
      );
      final d = (local - pos).distance;
      if (d < bestDist) {
        bestDist = d;
        best = world;
      }
    }
    if (best != _hoveredWorld) {
      if (best != null) SoundHaptics.tap();
      setState(() => _hoveredWorld = best);
    }
  }

  void _handleLongPressEnd(LongPressEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    final chosen = _hoveredWorld;
    setState(() => _hoveredWorld = null);
    if (chosen != null) {
      widget.onSelectWorld(chosen);
      widget.onToggleOpen(false);
    } else {
      widget.onToggleOpen(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final isDark = p.isDark;

    final glassFill = isDark
        ? const Color(0xFF1A1A28).withValues(alpha: 0.78)
        : Colors.white.withValues(alpha: 0.80);
    final glassFillStrong = isDark
        ? const Color(0xFF1D1D2C).withValues(alpha: 0.88)
        : Colors.white.withValues(alpha: 0.90);
    final glassBorder = isDark
        ? Colors.white.withValues(alpha: 0.11)
        : const Color(0xFF14131C).withValues(alpha: 0.085);
    final glassRim = isDark
        ? Colors.white.withValues(alpha: 0.20)
        : Colors.white.withValues(alpha: 0.96);
    final shadowColor = isDark
        ? Colors.black.withValues(alpha: 0.56)
        : const Color(0xFF181538).withValues(alpha: 0.16);

    return LayoutBuilder(
      builder: (context, constraints) {
        final stageW = constraints.maxWidth.clamp(310.0, 420.0);
        final cx = stageW / 2.0;
        final worldPositions = _outerWorldPositions(stageW);

        // Scale outer crescent slightly on narrow <360px phones so tips never clip
        final scaleFit = (stageW / 374.0).clamp(0.84, 1.0);
        final outerR = _outerR * scaleFit;
        final innerR = _innerR * scaleFit;
        final outerCap = _outerCap * scaleFit;

        final outerPath = _buildCrescentPath(
          cx: cx,
          cy: _cyOpen,
          outerR: outerR,
          innerR: innerR,
          capR: outerCap,
          startDeg: 156,
          endDeg: 24,
        );
        final outerRimPath = _buildArcRimPath(
          cx: cx,
          cy: _cyOpen,
          r: outerR,
          startDeg: 156,
          endDeg: 24,
        );

        return RepaintBoundary(
          child: Padding(
            padding: EdgeInsets.only(bottom: math.max(0.0, bottomInset - 4)),
            child: SizedBox(
              width: stageW,
              height: _stageH,
              child: AnimatedBuilder(
              animation: Listenable.merge([_bendCtrl, _miniCtrl]),
              builder: (context, _) {
                final t = _bendCtrl.value.clamp(-0.04, 1.12);
                final tClamped = t.clamp(0.0, 1.0);
                final miniT =
                    Curves.easeInOutCubicEmphasized.transform(_miniCtrl.value) *
                        (1.0 - tClamped);

                // Inner Zen Pill parametric bending geometry
                const halfThick = 21.0;
                final arcLen = _lerp(88.0, 0.4, miniT);
                final pillCx = _lerp(cx, stageW - 38.0, miniT);

                const maxTheta = 1.15;
                final theta = math.max(0.002, math.max(0.0, t) * maxTheta);
                final midR = arcLen / theta;
                final outR = midR + halfThick;
                final inR = math.max(1.0, midR - halfThick);

                const idleMidY = _stageH - 36.0;
                final openMidY = _cyOpen - 73.0 * scaleFit;
                final crownMidY = idleMidY + (openMidY - idleMidY) * t;
                final cy = crownMidY + midR;

                final innerPath = miniT > 0.92
                    ? (Path()
                      ..addOval(
                        Rect.fromCircle(
                          center: Offset(pillCx, idleMidY),
                          radius: 22,
                        ),
                      ))
                    : (t.abs() < 0.01 && miniT < 0.01
                        ? (Path()
                          ..addRRect(
                            RRect.fromRectAndRadius(
                              Rect.fromCenter(
                                center: Offset(pillCx, idleMidY),
                                width: 130,
                                height: 42,
                              ),
                              const Radius.circular(21),
                            ),
                          ))
                        : _buildCrescentPath(
                            cx: pillCx,
                            cy: cy,
                            outerR: outR,
                            innerR: inR,
                            capR: halfThick,
                            startDeg: 90.0 + (theta * 180.0 / math.pi) / 2.0,
                            endDeg: 90.0 - (theta * 180.0 / math.pi) / 2.0,
                          ));

                final innerRimPath = miniT > 0.92
                    ? _buildArcRimPath(
                        cx: pillCx,
                        cy: idleMidY,
                        r: 22,
                        startDeg: 145,
                        endDeg: 35,
                      )
                    : (t.abs() < 0.01 && miniT < 0.01
                        ? (Path()
                          ..moveTo(pillCx - 44, idleMidY - 21)
                          ..lineTo(pillCx + 44, idleMidY - 21))
                        : _buildArcRimPath(
                            cx: pillCx,
                            cy: cy,
                            r: outR,
                            startDeg: 90.0 + (theta * 180.0 / math.pi) / 2.0,
                            endDeg: 90.0 - (theta * 180.0 / math.pi) / 2.0,
                          ));

                final outerOpacity = ((t - 0.06) / 0.72).clamp(0.0, 1.0);
                final outerScale = 0.82 + 0.18 * tClamped;
                final outerShiftY = (1.0 - tClamped) * 18.0;

                final coveOpacity = ((t - 0.35) / 0.55).clamp(0.0, 1.0);
                final worldColor = Color(widget.activeWorld.accentHex);

                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Local whisper-soft bottom fade ONLY (leaves ~80% of app crystal sharp!)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 76.0 + tClamped * 78.0,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                p.canvasBgBottom.withValues(alpha: 0.0),
                                p.canvasBgBottom.withValues(
                                  alpha: 0.76 + tClamped * 0.12,
                                ),
                              ],
                              stops: const [0.0, 0.74],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // OUTER FROSTED LIQUID-GLASS CRESCENT (6 Worlds)
                    if (outerOpacity > 0.01)
                      Positioned.fill(
                        child: IgnorePointer(
                          ignoring: t < 0.45,
                          child: Opacity(
                            opacity: outerOpacity,
                            child: Transform.translate(
                              offset: Offset(0, outerShiftY),
                              child: Transform.scale(
                                scale: outerScale,
                                alignment: const Alignment(0, 0.85),
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    // Drop shadow + specular glass rim + clipped BackdropFilter!
                                    CustomPaint(
                                      size: Size(stageW, _stageH),
                                      painter: _GlassPathShadowPainter(
                                        path: outerPath,
                                        shadowColor: shadowColor,
                                        elevation: 18,
                                        signature: 'o_$stageW',
                                      ),
                                    ),
                                    ClipPath(
                                      clipper: _FixedPathClipper(
                                        outerPath,
                                        'o_$stageW',
                                      ),
                                      child: _frostedLayer(
                                        sigma: 24,
                                        child: Container(color: glassFill),
                                      ),
                                    ),
                                    CustomPaint(
                                      size: Size(stageW, _stageH),
                                      painter: _GlassPathBorderPainter(
                                        path: outerPath,
                                        rimPath: outerRimPath,
                                        borderColor: glassBorder,
                                        rimColor: glassRim,
                                        signature: 'o_${stageW}_$isDark',
                                      ),
                                    ),
                                    // 6 World Interactive Nodes along the Crescent
                                    for (final (world, rawPos) in worldPositions)
                                      _buildCrescentWorldNode(
                                        context: context,
                                        p: p,
                                        world: world,
                                        pos: Offset(
                                          cx + (rawPos.dx - cx) * scaleFit,
                                          _cyOpen -
                                              (_cyOpen - rawPos.dy) * scaleFit,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                    // INNER LIQUID-BEND ZEN PILL (Straight Pill -> Concentric Bent Glass Handle)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Stack(
                          children: [
                            CustomPaint(
                              size: Size(stageW, _stageH),
                              painter: _GlassPathShadowPainter(
                                path: innerPath,
                                shadowColor: shadowColor,
                                elevation: 14,
                                signature:
                                    'i_${t.toStringAsFixed(3)}_${miniT.toStringAsFixed(3)}_$stageW',
                              ),
                            ),
                            ClipPath(
                              clipper: _FixedPathClipper(
                                innerPath,
                                'i_${t.toStringAsFixed(3)}_${miniT.toStringAsFixed(3)}_$stageW',
                              ),
                              child: _frostedLayer(
                                sigma: 24,
                                child: Container(color: glassFillStrong),
                              ),
                            ),
                            CustomPaint(
                              size: Size(stageW, _stageH),
                              painter: _GlassPathBorderPainter(
                                path: innerPath,
                                rimPath: innerRimPath,
                                borderColor: glassBorder,
                                rimColor: glassRim,
                                signature:
                                    'i_${t.toStringAsFixed(3)}_${miniT.toStringAsFixed(3)}_${stageW}_$isDark',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Interactive Hit-Target + World Icon/Name INSIDE the Bending Pill!
                    Positioned(
                      left: pillCx - _lerp(68.0, 24.0, miniT),
                      top: crownMidY - 22.0,
                      width: _lerp(136.0, 48.0, miniT),
                      height: 44.0,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          SoundHaptics.tap();
                          widget.onToggleOpen(!widget.isOpen);
                        },
                        onLongPressStart: _handleLongPressStart,
                        onLongPressMoveUpdate: (d) =>
                            _handleLongPressMove(d, stageW),
                        onLongPressEnd: _handleLongPressEnd,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              iconForDotaroWorld(widget.activeWorld),
                              size: 16,
                              color: worldColor,
                            ),
                            if (miniT < 0.45) ...[
                              SizedBox(width: 7 * (1.0 - miniT * 2).clamp(0, 1)),
                              Opacity(
                                opacity: (1.0 - miniT * 2.2).clamp(0.0, 1.0),
                                child: Text(
                                  widget.activeWorld.label,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: p.textPrimary,
                                        letterSpacing: -0.2,
                                      ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    // SUBTLE FROSTED (+) DROPLET IN THE ARCHED COVE WHEN BENT OPEN
                    if (coveOpacity > 0.02)
                      Positioned(
                        left: cx - 18,
                        bottom: 8,
                        child: IgnorePointer(
                          ignoring: coveOpacity < 0.5,
                          child: Opacity(
                            opacity: coveOpacity,
                            child: Transform.scale(
                              scale: 0.76 + 0.24 * coveOpacity,
                              child: Builder(
                                builder: (addCtx) => GestureDetector(
                                  onTap: () {
                                    SoundHaptics.tap();
                                    widget.onToggleOpen(false);
                                    widget.onTapQuickAdd(addCtx);
                                  },
                                  child: ClipOval(
                                    child: _frostedLayer(
                                      sigma: 20,
                                      child: Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: glassFillStrong,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: glassBorder,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: shadowColor,
                                              blurRadius: 14,
                                              offset: const Offset(0, 6),
                                            ),
                                          ],
                                        ),
                                        child: Icon(
                                          LucideIcons.plus,
                                          size: 16,
                                          color: p.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      );
      },
    );
  }

  /// Applies real native BackdropFilter glass refraction on iOS & Android,
  /// while skipping CanvasKit's BackdropFilter-over-HtmlElementView glitch on Web.
  Widget _frostedLayer({required double sigma, required Widget child}) {
    if (kIsWeb) return child;
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: child,
    );
  }

  Widget _buildCrescentWorldNode({
    required BuildContext context,
    required TempoPalette p,
    required DotaroWorld world,
    required Offset pos,
  }) {
    final active = world == widget.activeWorld;
    final hovered = world == _hoveredWorld;
    final accent = Color(world.accentHex);

    return Positioned(
      left: pos.dx - 24,
      top: pos.dy - 24,
      width: 48,
      height: 48,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          SoundHaptics.tap();
          widget.onSelectWorld(world);
          widget.onToggleOpen(false);
        },
        child: AnimatedScale(
          scale: hovered ? 1.18 : 1.0,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              color: active
                  ? accent
                  : (hovered
                      ? accent.withValues(alpha: 0.22)
                      : Colors.transparent),
              shape: BoxShape.circle,
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.44),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  iconForDotaroWorld(world),
                  size: 16,
                  color: active ? Colors.white : (hovered ? accent : p.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  world.label,
                  style: TextStyle(
                    fontSize: 8.5,
                    height: 1.0,
                    fontWeight: FontWeight.w700,
                    color: active
                        ? Colors.white
                        : p.textPrimary.withValues(alpha: hovered ? 1.0 : 0.74),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double _lerp(double a, double b, double t) => a + (b - a) * t;

  /// Precision annular crescent path with smooth tangent semicircular endcaps.
  Path _buildCrescentPath({
    required double cx,
    required double cy,
    required double outerR,
    required double innerR,
    required double capR,
    required double startDeg,
    required double endDeg,
  }) {
    final o1 = _degPt(cx, cy, startDeg, outerR);
    final o2 = _degPt(cx, cy, endDeg, outerR);
    final i2 = _degPt(cx, cy, endDeg, innerR);
    final i1 = _degPt(cx, cy, startDeg, innerR);

    return Path()
      ..moveTo(o1.dx, o1.dy)
      ..arcToPoint(o2, radius: Radius.circular(outerR), clockwise: true)
      ..arcToPoint(i2, radius: Radius.circular(capR), clockwise: true)
      ..arcToPoint(i1, radius: Radius.circular(innerR), clockwise: false)
      ..arcToPoint(o1, radius: Radius.circular(capR), clockwise: true)
      ..close();
  }

  Path _buildArcRimPath({
    required double cx,
    required double cy,
    required double r,
    required double startDeg,
    required double endDeg,
  }) {
    final o1 = _degPt(cx, cy, startDeg, r);
    final o2 = _degPt(cx, cy, endDeg, r);
    return Path()
      ..moveTo(o1.dx, o1.dy)
      ..arcToPoint(o2, radius: Radius.circular(r), clockwise: true);
  }
}

class _FixedPathClipper extends CustomClipper<Path> {
  const _FixedPathClipper(this.path, this.signature);
  final Path path;
  final String signature;

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(covariant _FixedPathClipper oldClipper) =>
      oldClipper.signature != signature;
}

class _GlassPathShadowPainter extends CustomPainter {
  const _GlassPathShadowPainter({
    required this.path,
    required this.shadowColor,
    required this.elevation,
    required this.signature,
  });

  final Path path;
  final Color shadowColor;
  final double elevation;
  final String signature;

  @override
  void paint(Canvas canvas, Size size) {
    // Use BlurStyle.outer so the soft elevation halo NEVER darkens/muddies
    // the translucent frosted glass interior on Web CanvasKit or Skia!
    canvas.save();
    canvas.translate(0, 5);
    canvas.drawPath(
      path,
      Paint()
        ..color = shadowColor
        ..maskFilter = MaskFilter.blur(BlurStyle.outer, elevation * 0.85),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassPathShadowPainter old) =>
      old.signature != signature || old.shadowColor != shadowColor;
}

class _GlassPathBorderPainter extends CustomPainter {
  const _GlassPathBorderPainter({
    required this.path,
    required this.rimPath,
    required this.borderColor,
    required this.rimColor,
    required this.signature,
  });

  final Path path;
  final Path rimPath;
  final Color borderColor;
  final Color rimColor;
  final String signature;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      path,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15,
    );
    canvas.drawPath(
      rimPath,
      Paint()
        ..color = rimColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _GlassPathBorderPainter old) =>
      old.signature != signature ||
      old.borderColor != borderColor ||
      old.rimColor != rimColor;
}
