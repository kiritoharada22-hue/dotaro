import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../services/clay_shader_loader.dart';
import '../services/sound_haptics.dart';
import '../theme/tempo_theme.dart';

/// Luminous Satin-Porcelain / Velvet-Obsidian studio backdrop echoing the
/// delicate iridescent pearl studio wash behind the Dotaro 3-bead icon,
/// with optional Living Sky time-of-day color shift (Dawn · Noon · Sunset · Night).
class AmbientMeshBackground extends StatelessWidget {
  const AmbientMeshBackground({
    super.key,
    required this.child,
    this.livingSky = true,
  });

  final Widget child;
  final bool livingSky;

  (Color, Color) _skyTint(TempoPalette p) {
    if (!livingSky) return (p.schedule, p.deadline);
    final hr = DateTime.now().hour;
    if (hr >= 5 && hr < 10) {
      // Soft apricot & warm buttercream sunrise
      return (const Color(0xFFF3B07A), const Color(0xFFE6C265));
    }
    if (hr >= 10 && hr < 16) {
      // Crisp satin lavender & soft sky noon
      return (p.schedule, const Color(0xFF56B8D6));
    }
    if (hr >= 16 && hr < 20) {
      // Golden terracotta & rose sunset
      return (p.deadline, const Color(0xFFE6A756));
    }
    // Serene deep indigo & plum twilight
    return (const Color(0xFF5D57D6), const Color(0xFF8C5FD6));
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final (topLeftTint, topRightTint) = _skyTint(p);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.canvasBg, p.canvasBgBottom],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.85, -0.92),
                  radius: 1.15,
                  colors: [
                    topLeftTint.withValues(alpha: p.isDark ? 0.12 : 0.095),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.95, -0.55),
                  radius: 1.05,
                  colors: [
                    topRightTint.withValues(alpha: p.isDark ? 0.09 : 0.072),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Velvety matte polymer-clay surface painter:
/// Exact local dome lighting + ultra-subtle GPU matte ceramic grain + soft inner
/// top-left highlight & warm bottom-right depth cushion.
class _ClayMaterialPainter extends CustomPainter {
  _ClayMaterialPainter({
    required this.radius,
    required this.baseColor,
    required this.gloss,
    required this.grain,
    required this.pressAmount,
    required this.isDark,
  });

  final double radius;
  final Color baseColor;
  final double gloss;
  final double grain;
  final double pressAmount;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final rect = Offset.zero & size;
    final r = math.min(radius, math.min(size.width, size.height) * 0.5);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(r));
    final lum = baseColor.computeLuminance();
    final isSaturated = lum < 0.52 && !isDark;

    canvas.save();
    canvas.clipRRect(rrect);

    // 1. Soft matte ceramic dome gradient
    final topColor = Color.lerp(
      baseColor,
      Colors.white,
      isSaturated ? 0.14 : (isDark ? 0.06 : 0.24),
    )!;
    final botColor = Color.lerp(
      baseColor,
      Colors.black,
      isSaturated ? 0.09 : (isDark ? 0.14 : 0.03),
    )!;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(-0.8 + pressAmount * 0.2, -0.95 + pressAmount * 0.2),
          end: const Alignment(0.85, 0.95),
          colors: [topColor, baseColor, botColor],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    // 2. Whisper-subtle velvety ceramic matte micro-grain (pre-baked seamless tile)
    final grainShader = ClayShaderLoader.grainShader(isDark: isDark);
    if (grainShader != null && grain > 0.001) {
      canvas.drawRect(rect, Paint()..shader = grainShader);
    }

    // 3. Soft inner bottom-right molded cushion shadow
    final innerShade = Color.lerp(
      baseColor,
      Colors.black,
      isSaturated ? 0.30 : (isDark ? 0.45 : 0.14),
    )!
        .withValues(alpha: isSaturated ? 0.26 : (isDark ? 0.42 : 0.14));
    canvas.drawRRect(
      rrect.shift(const Offset(-2.4, -3.4)),
      Paint()
        ..color = innerShade
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.5
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.5),
    );

    // 4. Soft inner top-left warm studio highlight rim
    final hiAlpha = (isSaturated
            ? 0.34
            : (isDark ? 0.11 : 0.88)) *
        (1.0 - pressAmount * 0.22);
    canvas.drawRRect(
      rrect.shift(const Offset(2.2, 2.8)),
      Paint()
        ..color = const Color(0xFFFFFBF5).withValues(alpha: hiAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.0
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.2),
    );

    // 5. Restrained specular gleam ONLY on primary tactile surfaces
    if (gloss >= 0.42 && size.width > 40 && size.height > 30) {
      final gleamW = math.min(size.width * 0.28, 52.0);
      final gleamH = math.min(size.height * 0.14, 7.0);
      canvas.drawOval(
        Rect.fromLTWH(r * 0.45 + 4, 5.0 + pressAmount, gleamW, gleamH),
        Paint()
          ..color = Colors.white.withValues(
            alpha: (0.18 + gloss * 0.18) * (isDark ? 0.45 : 1.0),
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ClayMaterialPainter old) =>
      old.radius != radius ||
      old.baseColor != baseColor ||
      old.gloss != gloss ||
      old.grain != grain ||
      old.pressAmount != pressAmount ||
      old.isDark != isDark;
}

/// Sculpted matte ceramic clay surface slab (Hero stages, modals, dock).
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 28,
    this.padding = const EdgeInsets.all(18),
    this.enableBlur = false,
    this.strong = false,
    this.tint,
    this.borderColor,
    this.showGloss = false,
    this.brickDepth = 0.0,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final bool enableBlur;
  final bool strong;
  final Color? tint;
  final Color? borderColor;
  final bool showGloss;
  final double brickDepth;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final fill = tint ?? (strong ? p.claySurfaceElevated : p.claySurface);
    final shadowBase = tint != null
        ? Color.lerp(tint!, p.clayShadow, p.isDark ? 0.55 : 0.45)!
        : p.clayShadow;

    return Container(
      padding: brickDepth > 0 ? EdgeInsets.only(bottom: brickDepth) : null,
      decoration: BoxDecoration(
        color: brickDepth > 0
            ? Color.lerp(fill, Colors.black, p.isDark ? 0.35 : 0.12)
            : null,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: shadowBase.withValues(alpha: p.isDark ? 0.48 : 0.24),
            blurRadius: strong ? 26 : 18,
            offset: Offset(0, strong ? 12 : 8),
            spreadRadius: -4,
          ),
          BoxShadow(
            color: p.clayHighlight.withValues(alpha: p.isDark ? 0.05 : 0.72),
            blurRadius: 10,
            offset: const Offset(-4, -4),
          ),
        ],
      ),
      child: CustomPaint(
        painter: _ClayMaterialPainter(
          radius: borderRadius,
          baseColor: fill,
          gloss: showGloss ? 0.46 : 0.16,
          grain: 0.015, // Velvety fine ceramic grain
          pressAmount: 0.0,
          isDark: p.isDark,
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Calm, warm molded ceramic clay card — silky micro-compression on press,
/// generous breathing room, zero heavy cartoon bottom-lips on list rows.
class ClayCard extends StatefulWidget {
  const ClayCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.accentColor,
    this.surfaceColor,
    this.borderRadius = 24,
    this.padding = const EdgeInsets.all(16),
    this.elevation = 1.0,
    this.showGloss = false,
    this.brickDepth = 0.0,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? accentColor;
  final Color? surfaceColor;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final double elevation;
  final bool showGloss;
  final double brickDepth;
  final String? semanticLabel;

  @override
  State<ClayCard> createState() => _ClayCardState();
}

class _ClayCardState extends State<ClayCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final base = widget.surfaceColor ?? p.claySurface;
    final shadowTint = widget.accentColor != null
        ? Color.lerp(p.clayShadow, widget.accentColor!, p.isDark ? 0.20 : 0.26)!
        : p.clayShadow;

    final interactive = widget.onTap != null || widget.onLongPress != null;
    final pressT = (_pressed && interactive) ? 1.0 : 0.0;
    final elev = (_pressed && interactive)
        ? widget.elevation * 0.55
        : widget.elevation;

    final content = AnimatedScale(
      scale: (_pressed && interactive) ? 0.982 : 1.0,
      duration: Duration(milliseconds: _pressed ? 110 : 240),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          boxShadow: [
            BoxShadow(
              color: shadowTint.withValues(
                alpha: (p.isDark ? 0.42 : 0.19) * elev,
              ),
              blurRadius: 18 * elev,
              offset: Offset(0, 8 * elev),
              spreadRadius: -4,
            ),
            BoxShadow(
              color: p.clayHighlight.withValues(alpha: p.isDark ? 0.04 : 0.72),
              blurRadius: 7,
              offset: const Offset(-2, -2),
            ),
          ],
        ),
        child: CustomPaint(
          painter: _ClayMaterialPainter(
            radius: widget.borderRadius,
            baseColor: base,
            gloss: widget.showGloss ? 0.36 : 0.12,
            grain: 0.014,
            pressAmount: pressT,
            isDark: p.isDark,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(widget.borderRadius),
            child: InkWell(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              splashColor: (widget.accentColor ?? p.schedule)
                  .withValues(alpha: 0.08),
              highlightColor: Colors.transparent,
              onTap: widget.onTap == null
                  ? null
                  : () {
                      SoundHaptics.squish();
                      widget.onTap!();
                    },
              onLongPress: widget.onLongPress,
              onHighlightChanged:
                  interactive ? (v) => setState(() => _pressed = v) : null,
              child: Padding(
                padding: widget.padding,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.semanticLabel != null) {
      return Semantics(
        label: widget.semanticLabel,
        button: widget.onTap != null,
        child: content,
      );
    }
    return content;
  }
}

/// Recessed warm clay well (segmented trays, recessed grooves).
class ClayWell extends StatelessWidget {
  const ClayWell({
    super.key,
    required this.child,
    this.borderRadius = 20,
    this.padding = const EdgeInsets.all(5),
    this.color,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final bg = color ?? p.clayWell;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: p.isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.white.withValues(alpha: 0.72),
          width: 1.2,
        ),
      ),
      child: child,
    );
  }
}

/// Tactile primary 3D Clay Button — reserved subtle extruded clay depth +
/// silky downward press and calm spring return.
class ClayButton extends StatefulWidget {
  const ClayButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
    this.textColor = Colors.white,
    this.compact = false,
    this.expanded = false,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;
  final Color textColor;
  final bool compact;
  final bool expanded;
  final bool loading;

  @override
  State<ClayButton> createState() => _ClayButtonState();
}

class _ClayButtonState extends State<ClayButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final enabled = widget.onPressed != null && !widget.loading;
    final rawBg = widget.color ?? p.schedule;
    final bg = (p.isDark &&
            widget.textColor == Colors.white &&
            rawBg.computeLuminance() > 0.26)
        ? Color.lerp(rawBg, Colors.black, 0.28)!
        : rawBg;
    final lipColor = Color.lerp(bg, Colors.black, 0.20)!;
    final rad = widget.compact ? 17.0 : 20.0;
    final lipH = widget.compact ? 3.5 : 4.5;
    final activePress = _pressed && enabled;

    return AnimatedContainer(
      duration: Duration(milliseconds: activePress ? 90 : 220),
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(0, activePress ? lipH * 0.6 : 0, 0),
      child: Opacity(
        opacity: enabled ? 1.0 : 0.48,
        child: Container(
          padding: EdgeInsets.only(bottom: activePress ? 1.0 : lipH),
          decoration: BoxDecoration(
            color: lipColor,
            borderRadius: BorderRadius.circular(rad),
            boxShadow: [
              BoxShadow(
                color: bg.withValues(
                  alpha: activePress ? 0.16 : (p.isDark ? 0.36 : 0.28),
                ),
                blurRadius: activePress ? 6 : 16,
                offset: Offset(0, activePress ? 2 : 7),
                spreadRadius: -3,
              ),
            ],
          ),
          child: CustomPaint(
            painter: _ClayMaterialPainter(
              radius: rad,
              baseColor: bg,
              gloss: 0.24,
              grain: 0.014,
              pressAmount: activePress ? 1.0 : 0.0,
              isDark: p.isDark,
            ),
            child: Container(
              constraints: BoxConstraints(
                minHeight: widget.compact ? 42 : 48,
                minWidth: widget.expanded ? double.infinity : 48,
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(rad),
                child: InkWell(
                  borderRadius: BorderRadius.circular(rad),
                  splashColor: Colors.white.withValues(alpha: 0.16),
                  highlightColor: Colors.transparent,
                  onTap: enabled
                      ? () {
                          SoundHaptics.tap();
                          widget.onPressed!();
                        }
                      : null,
                  onHighlightChanged: enabled
                      ? (v) => setState(() => _pressed = v)
                      : null,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.compact ? 16 : 22,
                      vertical: widget.compact ? 9 : 12,
                    ),
                    child: Row(
                      mainAxisSize:
                          widget.expanded ? MainAxisSize.max : MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (widget.loading) ...[
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: widget.textColor,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ] else if (widget.icon != null) ...[
                          Icon(widget.icon, size: 17, color: widget.textColor),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  color: widget.textColor,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Calm tactile ceramic icon button.
class ClayIconButton extends StatefulWidget {
  const ClayIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
    this.iconColor,
    this.size = 44,
    this.filled = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;
  final Color? iconColor;
  final double size;
  final bool filled;

  @override
  State<ClayIconButton> createState() => _ClayIconButtonState();
}

class _ClayIconButtonState extends State<ClayIconButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final bg = widget.filled
        ? (widget.color ?? p.schedule)
        : (widget.color ?? p.claySurfaceElevated);
    final fg = widget.iconColor ??
        (widget.filled ? Colors.white : p.textPrimary);
    final rad = widget.size * 0.36;

    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        label: widget.tooltip,
        button: true,
        child: AnimatedScale(
          scale: _pressed ? 0.93 : 1.0,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(rad),
              boxShadow: [
                BoxShadow(
                  color: (widget.filled ? bg : p.clayShadow)
                      .withValues(alpha: p.isDark ? 0.36 : 0.20),
                  blurRadius: _pressed ? 5 : 12,
                  offset: Offset(0, _pressed ? 2 : 5),
                  spreadRadius: -2,
                ),
              ],
            ),
            child: CustomPaint(
              painter: _ClayMaterialPainter(
                radius: rad,
                baseColor: bg,
                gloss: widget.filled ? 0.42 : 0.16,
                grain: 0.014,
                pressAmount: _pressed ? 1.0 : 0.0,
                isDark: p.isDark,
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(rad),
                child: InkWell(
                  borderRadius: BorderRadius.circular(rad),
                  onTap: widget.onPressed == null
                      ? null
                      : () {
                          SoundHaptics.tap();
                          widget.onPressed!();
                        },
                  onHighlightChanged: widget.onPressed != null
                      ? (v) => setState(() => _pressed = v)
                      : null,
                  child: Icon(widget.icon, size: 19, color: fg),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Smooth ceramic selectable chip (no heavy cartoon lips).
class ClayChip extends StatefulWidget {
  const ClayChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.color,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? color;

  @override
  State<ClayChip> createState() => _ClayChipState();
}

class _ClayChipState extends State<ClayChip> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final activeColor = widget.color ?? p.schedule;
    final bg = widget.selected ? activeColor : p.claySurface;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: (widget.selected ? activeColor : p.clayShadow).withValues(
                  alpha: widget.selected ? 0.28 : (p.isDark ? 0.25 : 0.14),
                ),
                blurRadius: widget.selected ? 12 : 7,
                offset: Offset(0, widget.selected ? 5 : 3),
                spreadRadius: -2,
              ),
            ],
          ),
          child: CustomPaint(
            painter: _ClayMaterialPainter(
              radius: 18,
              baseColor: bg,
              gloss: widget.selected ? 0.36 : 0.12,
              grain: 0.012,
              pressAmount: _pressed ? 1.0 : 0.0,
              isDark: p.isDark,
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  SoundHaptics.tap();
                  widget.onTap();
                },
                onHighlightChanged: (v) => setState(() => _pressed = v),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 38),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.icon != null) ...[
                        Icon(
                          widget.icon,
                          size: 15,
                          color: widget.selected ? Colors.white : activeColor,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.labelLarge?.copyWith(
                                    fontSize: 13,
                                    color: widget.selected
                                        ? Colors.white
                                        : p.textPrimary,
                                  ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Signature Clay-Morphing Checkbox:
/// Soft rounded square smoothly morphs into a tactile ceramic circle when done!
class ClayCheckbox extends StatelessWidget {
  const ClayCheckbox({
    super.key,
    required this.checked,
    required this.color,
    required this.onTap,
    this.skipped = false,
    this.semanticLabel,
  });

  final bool checked;
  final bool skipped;
  final Color color;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final active = checked || skipped;
    final fill = skipped ? p.warning : color;

    return Semantics(
      checked: checked,
      button: true,
      label: semanticLabel ?? (checked ? 'Mark incomplete' : 'Mark done'),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOutCubicEmphasized,
              width: active ? 27 : 26,
              height: active ? 27 : 26,
              decoration: BoxDecoration(
                // Morphs from soft rounded square (9px) -> full clay circle (14px)!
                borderRadius: BorderRadius.circular(active ? 14 : 9),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: active
                      ? [Color.lerp(fill, Colors.white, 0.18)!, fill]
                      : [p.claySurfaceElevated, p.clayWell],
                ),
                border: Border.all(
                  color: active
                      ? Colors.white.withValues(alpha: 0.45)
                      : color.withValues(alpha: 0.48),
                  width: active ? 1.4 : 1.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (active ? fill : p.clayShadow)
                        .withValues(alpha: active ? 0.34 : 0.16),
                    blurRadius: active ? 10 : 4,
                    offset: Offset(0, active ? 4 : 2),
                    spreadRadius: -1,
                  ),
                ],
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: active
                    ? Icon(
                        skipped ? LucideIcons.fastForward : LucideIcons.check,
                        key: ValueKey<bool>(skipped),
                        size: 15,
                        color: Colors.white,
                      )
                    : const SizedBox.shrink(key: ValueKey<String>('empty')),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Restrained editorial badge (color + icon + text label).
class TypeBadge extends StatelessWidget {
  const TypeBadge({
    super.key,
    required this.type,
    this.compact = false,
    this.inverted = false,
  });

  final String type;
  final bool compact;
  final bool inverted;

  static IconData iconFor(String type) {
    switch (type) {
      case 'schedule':
        return LucideIcons.calendarClock;
      case 'deadline':
        return LucideIcons.flag;
      case 'routine':
        return LucideIcons.repeat;
      default:
        return LucideIcons.sparkles;
    }
  }

  static String labelFor(String type) {
    switch (type) {
      case 'schedule':
        return 'Schedule';
      case 'deadline':
        return 'Deadline';
      case 'routine':
        return 'Routine';
      default:
        return type;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final c = p.colorForType(type);
    final bg = inverted
        ? Colors.white.withValues(alpha: 0.22)
        : p.softColorForType(type);
    final fg = inverted ? Colors.white : c;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3.5 : 4.5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Icon(iconFor(type), size: compact ? 11.5 : 13, color: fg),
          ),
          const SizedBox(width: 5),
          Text(
            labelFor(type),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontSize: compact ? 11 : 11.5,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

/// Calm sculpted ceramic progress channel (smooth fluid fill, no flashy shimmer).
class ClayProgressBar extends StatelessWidget {
  const ClayProgressBar({
    super.key,
    required this.value,
    required this.color,
    this.height = 7,
  });

  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final clamped = value.clamp(0.0, 1.0);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: p.clayWell,
        borderRadius: BorderRadius.circular(height),
      ),
      child: LayoutBuilder(
        builder: (context, c) => Align(
          alignment: Alignment.centerLeft,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeInOutCubicEmphasized,
            width: clamped > 0 ? math.max(height, c.maxWidth * clamped) : 0,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(height),
              gradient: LinearGradient(
                colors: [
                  Color.lerp(color, Colors.white, 0.16)!,
                  color,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ---------------------------------------------------------------------------
/// DOTARO SIGNATURE 3D SCULPTED CERAMIC BEAD
/// Directly echoes the luminous periwinkle, cream, and coral spheres from
/// Dotaro's brand icon — real radial dome shading + contact shadow + optional
/// obsidian studio arc accent.
/// ---------------------------------------------------------------------------
class DotaroBead extends StatelessWidget {
  const DotaroBead({
    super.key,
    required this.color,
    this.size = 14,
    this.glow = false,
    this.withObsidianArc = false,
  });

  final Color color;
  final double size;
  final bool glow;
  final bool withObsidianArc;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return SizedBox(
      width: withObsidianArc ? size + 8 : size,
      height: withObsidianArc ? size + 8 : size,
      child: CustomPaint(
        painter: _DotaroBeadPainter(
          color: color,
          isDark: p.isDark,
          glow: glow,
          withObsidianArc: withObsidianArc,
          arcColor: p.textPrimary,
        ),
      ),
    );
  }
}

class _DotaroBeadPainter extends CustomPainter {
  _DotaroBeadPainter({
    required this.color,
    required this.isDark,
    required this.glow,
    required this.withObsidianArc,
    required this.arcColor,
  });

  final Color color;
  final bool isDark;
  final bool glow;
  final bool withObsidianArc;
  final Color arcColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = (withObsidianArc ? size.width - 8 : size.width) * 0.5;

    if (glow) {
      canvas.drawCircle(
        center,
        r + 3.5,
        Paint()
          ..color = color.withValues(alpha: isDark ? 0.30 : 0.22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }

    canvas.drawCircle(
      center.translate(0, r * 0.28),
      r * 0.92,
      Paint()
        ..color = color.withValues(alpha: isDark ? 0.42 : 0.26)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
    );

    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.38, -0.42),
          radius: 0.95,
          colors: [
            Color.lerp(color, Colors.white, isDark ? 0.28 : 0.48)!,
            color,
            Color.lerp(color, Colors.black, isDark ? 0.34 : 0.18)!,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: r)),
    );

    if (withObsidianArc) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r + 3.5),
        -math.pi * 0.72,
        math.pi * 0.52,
        false,
        Paint()
          ..color = arcColor.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DotaroBeadPainter old) =>
      old.color != color || old.glow != glow || old.isDark != isDark;
}

/// ---------------------------------------------------------------------------
/// ANTI-CARD-SOUP SATIN PORCELAIN GROUPED SHEET
/// Groups related items into ONE sculptural porcelain pillow separated by
/// razor-clean 0.6px inset hairlines (inspired by Things 3 & Apple Design Award
/// minimalism) — eliminates the 12-floating-boxes AI template look!
/// ---------------------------------------------------------------------------
class PorcelainGroupedList extends StatelessWidget {
  const PorcelainGroupedList({
    super.key,
    required this.children,
    this.borderRadius = 26,
    this.padding = const EdgeInsets.symmetric(vertical: 4),
    this.surfaceColor,
  });

  final List<Widget> children;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final Color? surfaceColor;

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final fill = surfaceColor ?? p.claySurface;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: p.clayShadow.withValues(alpha: p.isDark ? 0.44 : 0.16),
            blurRadius: 22,
            offset: const Offset(0, 10),
            spreadRadius: -5,
          ),
          BoxShadow(
            color: p.clayHighlight.withValues(alpha: p.isDark ? 0.04 : 0.80),
            blurRadius: 8,
            offset: const Offset(-2, -2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: CustomPaint(
          painter: _ClayMaterialPainter(
            radius: borderRadius,
            baseColor: fill,
            gloss: 0.14,
            grain: 0.012,
            pressAmount: 0.0,
            isDark: p.isDark,
          ),
          child: Padding(
            padding: padding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  children[i],
                  if (i < children.length - 1)
                    Padding(
                      padding: const EdgeInsets.only(left: 56, right: 16),
                      child: Divider(
                        height: 1,
                        thickness: 0.7,
                        color: p.clayBorder.withValues(
                          alpha: p.isDark ? 0.55 : 0.65,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
