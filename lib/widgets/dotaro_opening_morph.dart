import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tempo_theme.dart';

/// Silky 60/120fps first-opening brand morph for Dotaro:
/// 1. Seamless zero-flash handoff from native Warm Alabaster / Espresso launch screen
/// 2. Soft ceramic halo bloom + 3-dot rhythm illumination + "Dotaro" wordmark glide
/// 3. Physical container morph: the porcelain emblem expands & melts cleanly
///    into Today's Hero card while the live dashboard settles underneath.
/// Respects Reduce Motion automatically and supports tap-to-skip.
class DotaroOpeningMorph extends StatefulWidget {
  const DotaroOpeningMorph({
    super.key,
    required this.child,
    this.replayListenable,
  });

  final Widget child;
  final ValueNotifier<int>? replayListenable;

  @override
  State<DotaroOpeningMorph> createState() => _DotaroOpeningMorphState();
}

class _DotaroOpeningMorphState extends State<DotaroOpeningMorph>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _dismissed = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1650),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _dismissed = true);
        }
      });
    widget.replayListenable?.addListener(_replay);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (MediaQuery.disableAnimationsOf(context)) {
        _dismissed = true;
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_dismissed) {
            _ctrl.forward(from: 0.0);
          }
        });
      }
    }
  }

  void _replay() {
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    setState(() => _dismissed = false);
    _ctrl.forward(from: 0.0);
  }

  void _skip() {
    if (_dismissed) return;
    _ctrl.stop();
    setState(() => _dismissed = true);
  }

  @override
  void dispose() {
    widget.replayListenable?.removeListener(_replay);
    _ctrl.dispose();
    super.dispose();
  }

  double _interval(double t, double begin, double end, Curve curve) {
    if (t <= begin) return 0.0;
    if (t >= end) return 1.0;
    return curve.transform((t - begin) / (end - begin));
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return widget.child;

    final p = TempoPalette.of(context);

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final t = _ctrl.value;

        // Subtle rise-in of the real dashboard underneath during the morph out
        final morphT = _interval(
          t,
          0.62,
          0.98,
          Curves.easeInOutCubicEmphasized,
        );
        final dashboardScale = 0.972 + 0.028 * morphT;

        // Veil fades away gracefully as the porcelain tile expands into Today
        final veilOpacity =
            1.0 - _interval(t, 0.66, 0.96, Curves.easeOutCubic);

        // Icon bloom-in during Beat 1
        final introScale =
            0.90 + 0.10 * _interval(t, 0.0, 0.28, Curves.easeOutCubic);

        // Wordmark + tagline glide in (Beat 2) and softly dissolve before morph
        final textIn = _interval(t, 0.18, 0.44, Curves.easeOutCubic);
        final textOut = _interval(t, 0.56, 0.72, Curves.easeInCubic);
        final textOpacity = (textIn * (1.0 - textOut)).clamp(0.0, 1.0);
        final textDy = (1.0 - textIn) * 14.0 - textOut * 8.0;

        // Emblem image softens inside the expanding ceramic tile during Beat 3
        final logoFadeOut =
            1.0 - _interval(t, 0.66, 0.84, Curves.easeOutCubic);

        // Ceramic shell fades cleanly once it aligns with Today's Hero card
        final shellFadeOut =
            1.0 - _interval(t, 0.82, 1.0, Curves.easeOut);

        return Stack(
          children: [
            Transform.scale(
              scale: dashboardScale,
              child: child,
            ),
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _skip,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final h = constraints.maxHeight;
                    final topInset = MediaQuery.paddingOf(context).top;

                    // Start rect: centered 110×110 sculpted porcelain emblem
                    const startSize = 110.0;
                    final startRect = Rect.fromCenter(
                      center: Offset(w / 2, h * 0.43),
                      width: startSize * introScale,
                      height: startSize * introScale,
                    );

                    // Target rect: aligns directly with Today's Hero "Next Up" stage
                    // (centered horizontally on wide tablets too!)
                    final targetW = (w - 40).clamp(240.0, 680.0);
                    final targetRect = Rect.fromLTWH(
                      (w - targetW) / 2.0,
                      topInset + 132,
                      targetW,
                      182,
                    );

                    final currentRect =
                        Rect.lerp(startRect, targetRect, morphT)!;
                    final currentRadius = 28.0 + (30.0 - 28.0) * morphT;

                    final tileColor = Color.lerp(
                      const Color(0xFFF6F7FA),
                      p.claySurface,
                      morphT,
                    )!;

                    // Ambient ceramic glow behind the centered tile
                    final haloOpacity =
                        (_interval(t, 0.06, 0.35, Curves.easeOut) *
                                (1.0 - _interval(t, 0.58, 0.82, Curves.easeIn)))
                            .clamp(0.0, 1.0);

                    return Stack(
                      children: [
                        // 1. Seamless Warm Alabaster / Espresso backdrop veil
                        if (veilOpacity > 0.005)
                          Positioned.fill(
                            child: Opacity(
                              opacity: veilOpacity,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [p.canvasBg, p.canvasBgBottom],
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // 2. Soft sculptural ceramic halo behind the emblem
                        if (haloOpacity > 0.005)
                          Positioned(
                            left: w / 2 - 110,
                            top: h * 0.43 - 110,
                            child: Opacity(
                              opacity: haloOpacity * (p.isDark ? 0.38 : 0.42),
                              child: Container(
                                width: 220,
                                height: 220,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      p.deadline.withValues(alpha: 0.34),
                                      p.accent.withValues(alpha: 0.16),
                                      Colors.transparent,
                                    ],
                                    stops: const [0.0, 0.52, 1.0],
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // 3. Morphing Sculpted Porcelain Emblem -> Today Hero Stage
                        if (shellFadeOut > 0.005)
                          Positioned.fromRect(
                            rect: currentRect,
                            child: Opacity(
                              opacity: shellFadeOut,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: tileColor,
                                  borderRadius:
                                      BorderRadius.circular(currentRadius),
                                  border: Border.all(
                                    color: p.isDark
                                        ? Colors.white.withValues(alpha: 0.12)
                                        : Colors.white.withValues(alpha: 0.88),
                                    width: 1.4,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: p.clayShadow.withValues(
                                        alpha: (p.isDark ? 0.50 : 0.24) *
                                            (1.0 - morphT * 0.35),
                                      ),
                                      blurRadius: 28 - morphT * 8,
                                      offset: Offset(0, 14 - morphT * 4),
                                      spreadRadius: -4,
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    currentRadius - 1,
                                  ),
                                  child: logoFadeOut > 0.005
                                      ? Opacity(
                                          opacity: logoFadeOut,
                                          child: Center(
                                            child: Image.asset(
                                              'assets/clay/app_icon.png',
                                              width: startSize,
                                              height: startSize,
                                              cacheWidth: (startSize *
                                                      MediaQuery
                                                          .devicePixelRatioOf(
                                                        context,
                                                      ))
                                                  .round()
                                                  .clamp(128, 512),
                                              fit: BoxFit.cover,
                                              filterQuality: FilterQuality.high,
                                            ),
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ),
                            ),
                          ),

                        // 4. Three Connecting Ceramic Beads + "Dotaro" Wordmark
                        if (textOpacity > 0.005)
                          Positioned(
                            left: 24,
                            right: 24,
                            top: h * 0.43 + startSize * 0.5 + 26 + textDy,
                            child: Opacity(
                              opacity: textOpacity,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _RhythmBeadsRow(progress: t),
                                  const SizedBox(height: 14),
                                  Text(
                                    'Dotaro',
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .displayLarge
                                        ?.copyWith(
                                          fontSize: 30,
                                          letterSpacing: -0.6,
                                          color: p.textPrimary,
                                        ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Every dot in sight',
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: p.textMuted,
                                          letterSpacing: 0.2,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
      child: widget.child,
    );
  }
}

/// Delicate sequential 3-bead glow mirroring the lavender, cream & coral dots
/// inside the Dotaro ceramic logo.
class _RhythmBeadsRow extends StatelessWidget {
  const _RhythmBeadsRow({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    const colors = [
      Color(0xFF7D74DF), // Periwinkle lavender bead
      Color(0xFFE9DBBF), // Warm porcelain cream bead
      Color(0xFFE66B5A), // Terracotta coral focal bead
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(3, (idx) {
        final peak = 0.28 + idx * 0.11;
        final dist = (progress - peak).abs();
        final pulse = math.max(0.0, 1.0 - dist * 5.5);
        final size = 7.0 + pulse * 3.0;
        return Container(
          width: size,
          height: size,
          margin: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: colors[idx],
            shape: BoxShape.circle,
            boxShadow: [
              if (pulse > 0.1)
                BoxShadow(
                  color: colors[idx].withValues(alpha: 0.45 * pulse),
                  blurRadius: 8 * pulse,
                ),
            ],
          ),
        );
      }),
    );
  }
}
