import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/sound_haptics.dart';
import '../theme/tempo_theme.dart';

/// ---------------------------------------------------------------------------
/// 1. SEAMLESS CLAY CONTAINER MORPH ROUTE
/// Morphs a card, hub tile, or '+' button directly from its exact screen Rect
/// and BorderRadius into the destination page, and smoothly folds back!
/// ---------------------------------------------------------------------------
class ClayMorphRoute<T> extends PageRouteBuilder<T> {
  ClayMorphRoute({
    required this.sourceRect,
    required this.sourceColor,
    required this.sourceRadius,
    required this.destinationBuilder,
  }) : super(
          opaque: false,
          barrierDismissible: false,
          transitionDuration: const Duration(milliseconds: 460),
          reverseTransitionDuration: const Duration(milliseconds: 380),
          pageBuilder: (context, animation, secondaryAnimation) =>
              destinationBuilder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            // Once settled, bypass Stack/ClipRRect/OverflowBox so direct hit-testing
            // and painting stay 100% crisp with zero coordinate or clipping overhead.
            if (animation.status == AnimationStatus.completed) {
              return child;
            }
            final size = MediaQuery.sizeOf(context);
            final fullRect = Offset.zero & size;
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeInOutCubicEmphasized,
              reverseCurve: Curves.easeInOutCubic,
            );

            final rect = Rect.lerp(sourceRect, fullRect, curved.value)!;
            final radius =
                BorderRadius.lerp(
                  BorderRadius.circular(sourceRadius),
                  BorderRadius.zero,
                  curved.value,
                )!;
            final bgColor = Color.lerp(
              sourceColor,
              TempoPalette.of(context).canvasBg,
              curved.value,
            )!;
            final contentFade = CurvedAnimation(
              parent: animation,
              curve: const Interval(0.28, 0.92, curve: Curves.easeOut),
              reverseCurve: const Interval(0.0, 0.55, curve: Curves.easeIn),
            );
            final scrimOpacity = (curved.value * 0.24).clamp(0.0, 0.24);

            return Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: scrimOpacity),
                    ),
                  ),
                ),
                Positioned.fromRect(
                  rect: rect,
                  child: ClipRRect(
                    borderRadius: radius,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: bgColor,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: 0.16 * (1 - curved.value * 0.6),
                            ),
                            blurRadius: 28,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: FadeTransition(
                        opacity: contentFade,
                        child: OverflowBox(
                          alignment: Alignment.topCenter,
                          minWidth: size.width,
                          maxWidth: size.width,
                          minHeight: size.height,
                          maxHeight: size.height,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );

  final Rect sourceRect;
  final Color sourceColor;
  final double sourceRadius;
  final WidgetBuilder destinationBuilder;

  /// Measures [originContext]'s RenderBox in its nearest Navigator coordinate
  /// space and pushes a seamless morph route!
  static Future<T?> pushFromContext<T>({
    required BuildContext originContext,
    required Color sourceColor,
    double sourceRadius = 24,
    required WidgetBuilder builder,
  }) {
    final nav = Navigator.of(originContext);
    final navBox = nav.context.findRenderObject() as RenderBox?;
    final originBox = originContext.findRenderObject() as RenderBox?;

    Rect rect;
    if (navBox != null && originBox != null && originBox.hasSize) {
      final topLeft = originBox.localToGlobal(Offset.zero, ancestor: navBox);
      rect = topLeft & originBox.size;
    } else {
      final s = MediaQuery.sizeOf(originContext);
      rect = Rect.fromCenter(
        center: Offset(s.width / 2, s.height * 0.55),
        width: s.width * 0.75,
        height: 84,
      );
    }

    return nav.push<T>(
      ClayMorphRoute<T>(
        sourceRect: rect,
        sourceColor: sourceColor,
        sourceRadius: sourceRadius,
        destinationBuilder: builder,
      ),
    );
  }
}

/// ---------------------------------------------------------------------------
/// 2. FLUID CLAY-TAFFY MORPHING SEGMENT BAR
/// One smooth warm clay lozenge glides and gently stretches toward the active
/// segment — zero harsh jumps!
/// ---------------------------------------------------------------------------
class ClayMorphSegmentBar extends StatefulWidget {
  const ClayMorphSegmentBar({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    this.activeColor,
    this.height = 42,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Color? activeColor;
  final double height;

  @override
  State<ClayMorphSegmentBar> createState() => _ClayMorphSegmentBarState();
}

class _ClayMorphSegmentBarState extends State<ClayMorphSegmentBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _stretchCtrl;
  late double _fromIndex;
  late double _toIndex;

  @override
  void initState() {
    super.initState();
    _fromIndex = widget.selectedIndex.toDouble();
    _toIndex = widget.selectedIndex.toDouble();
    _stretchCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant ClayMorphSegmentBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _fromIndex = _currentPos;
      _toIndex = widget.selectedIndex.toDouble();
      _stretchCtrl.forward(from: 0.0);
    }
  }

  double get _currentPos {
    final t = Curves.easeInOutCubicEmphasized.transform(_stretchCtrl.value);
    return _fromIndex + (_toIndex - _fromIndex) * t;
  }

  @override
  void dispose() {
    _stretchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final activeColor = widget.activeColor ?? p.claySurfaceElevated;
    final darkActive = activeColor.computeLuminance() < 0.45;
    final count = widget.labels.length;

    return Container(
      height: widget.height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.clayWell,
        borderRadius: BorderRadius.circular(widget.height * 0.48),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final segW = c.maxWidth / count;
          return Stack(
            children: [
              // Gliding clay lozenge with subtle organic taffy elongation mid-flight
              AnimatedBuilder(
                animation: _stretchCtrl,
                builder: (context, _) {
                  final raw = _stretchCtrl.value;
                  final pos = _currentPos;
                  // Elongate smoothly mid-glide (sin curve), settle cleanly at 1.0
                  final stretch = math.sin(raw * math.pi) * 0.14;
                  final pillW = math.min(c.maxWidth, segW * (1.0 + stretch));
                  final maxLeft = math.max(0.0, c.maxWidth - pillW);
                  final left = (pos * segW - (pillW - segW) * 0.5)
                      .clamp(0.0, maxLeft);

                  return Positioned(
                    left: left,
                    top: 0,
                    bottom: 0,
                    width: pillW,
                    child: Container(
                      decoration: BoxDecoration(
                        color: activeColor,
                        borderRadius: BorderRadius.circular(
                          (widget.height - 8) * 0.46,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (darkActive ? activeColor : p.clayShadow)
                                .withValues(alpha: p.isDark ? 0.42 : 0.22),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                            spreadRadius: -2,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              Row(
                children: List.generate(count, (idx) {
                  final selected = idx == widget.selectedIndex;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (!selected) {
                          SoundHaptics.tap();
                          widget.onSelected(idx);
                        }
                      },
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 220),
                          style: Theme.of(context)
                              .textTheme
                              .labelLarge!
                              .copyWith(
                                fontSize: 13,
                                color: selected
                                    ? (darkActive
                                        ? Colors.white
                                        : p.textPrimary)
                                    : p.textMuted,
                              ),
                          child: Text(widget.labels[idx]),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// ---------------------------------------------------------------------------
/// 3. GROUNDED 3D POLYMER-CLAY SCULPTURE
/// Sits calmly on the clay surface with a warm studio contact shadow (no idle
/// jitter!). Only responds subtly when interacted with or changing state.
/// ---------------------------------------------------------------------------
class ClaySculpture extends StatelessWidget {
  const ClaySculpture({
    super.key,
    required this.assetName,
    required this.fallbackIcon,
    required this.fallbackColor,
    this.size = 56,
    this.showContactShadow = true,
  });

  final String assetName;
  final IconData fallbackIcon;
  final Color fallbackColor;
  final double size;
  final bool showContactShadow;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return SizedBox(
      width: size,
      height: size + (showContactShadow ? 6 : 0),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (showContactShadow)
            Positioned(
              bottom: 1,
              child: Container(
                width: size * 0.62,
                height: size * 0.14,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(size),
                  boxShadow: [
                    BoxShadow(
                      color: p.clayShadow.withValues(
                        alpha: p.isDark ? 0.55 : 0.34,
                      ),
                      blurRadius: size * 0.16,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
            ),
          Image.asset(
            'assets/clay/$assetName',
            width: size,
            height: size,
            cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                .round()
                .clamp(64, 512),
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            errorBuilder: (_, _, _) => Container(
              width: size * 0.85,
              height: size * 0.85,
              decoration: BoxDecoration(
                color: fallbackColor,
                borderRadius: BorderRadius.circular(size * 0.28),
              ),
              child: Icon(
                fallbackIcon,
                color: Colors.white,
                size: size * 0.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// ---------------------------------------------------------------------------
/// 4. SILKY ORGANIC MORPHING CLAY SILHOUETTE
/// A slow, calming, barely-perceptible organic clay shape that gently breathes
/// and smoothly morphs its contour & tint (Hero stage & Pomodoro Focus Room).
/// ---------------------------------------------------------------------------
class OrganicClayContour extends StatefulWidget {
  const OrganicClayContour({
    super.key,
    required this.color,
    this.size = 220,
    this.progress = 1.0,
    this.active = true,
    this.child,
  });

  final Color color;
  final double size;
  final double progress;
  final bool active;
  final Widget? child;

  @override
  State<OrganicClayContour> createState() => _OrganicClayContourState();
}

class _OrganicClayContourState extends State<OrganicClayContour>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    if ((disableAnim || !widget.active) && _ctrl.isAnimating) {
      _ctrl.stop();
    } else if (!disableAnim && widget.active && !_ctrl.isAnimating) {
      _ctrl.repeat();
    }

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, child) {
            return CustomPaint(
              painter: _OrganicClayBlobPainter(
                phase: disableAnim ? 0.0 : _ctrl.value * math.pi * 2,
                color: widget.color,
                progress: widget.progress,
                isDark: TempoPalette.of(context).isDark,
              ),
              child: child,
            );
          },
          child: Center(child: widget.child),
        ),
      ),
    );
  }
}

class _OrganicClayBlobPainter extends CustomPainter {
  _OrganicClayBlobPainter({
    required this.phase,
    required this.color,
    required this.progress,
    required this.isDark,
  });

  final double phase;
  final Color color;
  final double progress;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final baseR = size.width * 0.43;

    // Smooth 36-point organic scalloped clay contour (slow calm breathing morph)
    const steps = 48;
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final a = (i / steps) * math.pi * 2;
      final wave = math.sin(a * 3 + phase) * 0.036 +
          math.cos(a * 4 - phase * 0.7) * 0.022;
      final r = baseR * (1.0 + wave);
      final x = cx + math.cos(a) * r;
      final y = cy + math.sin(a) * r;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    // Soft warm ground shadow
    canvas.drawPath(
      path.shift(const Offset(0, 10)),
      Paint()
        ..color = color.withValues(alpha: isDark ? 0.30 : 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );

    // Sculpted ceramic clay dome fill
    final bounds = Rect.fromCircle(center: Offset(cx, cy), radius: baseR * 1.1);
    canvas.drawPath(
      path,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.38),
          radius: 0.95,
          colors: [
            Color.lerp(color, Colors.white, isDark ? 0.14 : 0.38)!,
            color,
            Color.lerp(color, Colors.black, isDark ? 0.32 : 0.12)!,
          ],
        ).createShader(bounds),
    );

    // Subtle remaining-progress ring carved softly into the clay rim
    if (progress < 0.999) {
      final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: baseR * 0.80),
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OrganicClayBlobPainter old) =>
      old.phase != phase || old.color != color || old.progress != progress;
}

/// ---------------------------------------------------------------------------
/// 5. CALM ROLLING NUMBER TRANSITION
/// Smooth vertical slide-fade when a count changes (e.g. 0/6 -> 1/6).
/// ---------------------------------------------------------------------------
class RollingClayCounter extends StatelessWidget {
  const RollingClayCounter({
    super.key,
    required this.value,
    this.style,
    this.suffix = '',
  });

  final int value;
  final TextStyle? style;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) {
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.45),
          end: Offset.zero,
        ).animate(anim);
        return ClipRect(
          child: SlideTransition(
            position: slide,
            child: FadeTransition(opacity: anim, child: child),
          ),
        );
      },
      child: Text(
        '$value$suffix',
        key: ValueKey<String>('$value$suffix'),
        style: style,
      ),
    );
  }
}

/// Kept as lightweight compatibility alias for screens still referencing it.
class ClayFloatingIcon extends ClaySculpture {
  const ClayFloatingIcon({
    super.key,
    required super.assetName,
    required super.fallbackIcon,
    required super.fallbackColor,
    super.size = 44,
    double bobAmplitude = 0,
    double phaseOffset = 0,
  });
}
