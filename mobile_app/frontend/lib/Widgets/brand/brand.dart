// Shared building blocks for the vehnicate.com look:
// glowing orb background with a faint grid, gradient headline text,
// mono uppercase eyebrow labels, and pill CTA buttons with a teal glow.

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/star_loader.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

class BrandText {
  static TextStyle mono({
    double size = 11,
    Color? color,
    FontWeight weight = FontWeight.w500,
    double spacing = 1.1,
  }) => GoogleFonts.jetBrainsMono(
    fontSize: size,
    color: color ?? AppColors.textMuted,
    fontWeight: weight,
    letterSpacing: spacing,
  );

  /// Big light numerals, as in the reference dashboard tiles.
  static TextStyle metric({
    double size = 34,
    Color? color,
    FontWeight weight = FontWeight.w300,
  }) => GoogleFonts.inter(
    fontSize: size,
    color: color ?? AppColors.text,
    fontWeight: weight,
    height: 1.0,
    letterSpacing: -size * 0.03,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  /// Headings: Ledger serif, as used for h1–h3 on vehnicate.com.
  static TextStyle display({double size = 30, Color? color}) =>
      GoogleFonts.ledger(
        fontSize: size,
        color: color ?? AppColors.text,
        fontWeight: FontWeight.w400,
        height: 1.15,
        letterSpacing: -size * 0.01,
      );
}

/// Black canvas with two blurred brand orbs and a faded grid.
class BrandBackground extends StatelessWidget {
  final Widget child;
  final bool showGrid;
  const BrandBackground({
    super.key,
    required this.child,
    this.showGrid = false,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(gradient: AppGradients.mainBackground),
      child: Stack(
        children: [
          if (showGrid)
            const Positioned.fill(
              child: IgnorePointer(child: CustomPaint(painter: _GridPainter())),
            ),
          Positioned(
            top: -190,
            right: -190,
            child: _Orb(
              size: 460,
              color: const Color(0xFF3A8299),
              opacity: AppColors.isLight ? 0.16 : 0.38,
            ),
          ),
          const Positioned(
            bottom: -140,
            left: -120,
            child: _Orb(size: 300, color: Color(0xFF1583A0), opacity: 0.0),
          ),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class _Orb extends StatelessWidget {
  final double size;
  final Color color;
  final double opacity;
  const _Orb({required this.size, required this.color, required this.opacity});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: opacity),
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const step = 34.0;
    final center = Offset(size.width * 0.7, size.height * 0.18);
    final radius = size.longestSide * 0.55;
    final paint = Paint()..strokeWidth = 1;
    for (double x = 0; x <= size.width; x += step) {
      for (double y = 0; y <= size.height; y += step) {
        final d = (Offset(x, y) - center).distance / radius;
        final a = (1 - d).clamp(0.0, 1.0) * 0.10;
        if (a <= 0.005) continue;
        paint.color = const Color(0xFF1583A0).withValues(alpha: a);
        canvas.drawLine(Offset(x, y), Offset(x + step, y), paint);
        canvas.drawLine(Offset(x, y), Offset(x, y + step), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Text painted with the hero teal gradient.
class GradientText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final Gradient gradient;
  const GradientText(
    this.text, {
    super.key,
    required this.style,
    this.gradient = AppGradients.heroText,
  });

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (b) => gradient.createShader(Offset.zero & b.size),
      child: Text(text, style: style),
    );
  }
}

/// Mono uppercase pill with a glowing teal dot (.eyebrow-pill).
class EyebrowPill extends StatelessWidget {
  final String text;
  final Color dotColor;
  const EyebrowPill(
    this.text, {
    super.key,
    this.dotColor = const Color(0xFF2A9DB7),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.border),
        color: Colors.black.withValues(alpha: 0.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dotColor,
              boxShadow: [BoxShadow(color: dotColor, blurRadius: 10)],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            text.toUpperCase(),
            style: BrandText.mono(size: 10, color: AppColors.textBody),
          ),
        ],
      ),
    );
  }
}

/// Small mono uppercase section label (.label).
class SectionLabel extends StatelessWidget {
  final String text;
  final Color color;
  const SectionLabel(this.text, {super.key, this.color = AppColors.labelTeal});

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: BrandText.mono(size: 10.5, color: color),
    );
  }
}

/// Primary pill button with the CTA gradient and teal glow (.hero-primary).
class BrandButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final bool secondary;
  final double height;

  const BrandButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
    this.secondary = false,
    this.height = 52,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final radius = BorderRadius.circular(999);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: enabled || loading ? 1 : 0.5,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: secondary ? null : AppGradients.cta,
          color:
              secondary
                  ? (AppColors.isLight
                      ? Colors.black.withValues(alpha: 0.04)
                      : Colors.black.withValues(alpha: 0.4))
                  : null,
          border: secondary ? Border.all(color: AppColors.borderStrong) : null,
          boxShadow:
              secondary
                  ? null
                  : [
                    BoxShadow(
                      color: AppColors.brandTeal.withValues(alpha: 0.30),
                      blurRadius: 30,
                      offset: const Offset(0, 8),
                    ),
                  ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: enabled ? onPressed : null,
            child: Center(
              child:
                  loading
                      ? StarLoader.small(
                        color: secondary ? AppColors.text : Colors.white,
                      )
                      : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (icon != null) ...[
                            Icon(
                              icon,
                              size: 18,
                              color: secondary ? AppColors.text : Colors.white,
                            ),
                            const SizedBox(width: 10),
                          ],
                          Text(
                            label,
                            style: GoogleFonts.inter(
                              color: secondary ? AppColors.text : Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The app's second shade: a soft blue glow from the top-right corner of
/// dark cards, next to the teal ones. Turn [onCards] off to go back to
/// plain dark cards everywhere.
class BlueGlow {
  static const bool onCards = false;
  static const RadialGradient gradient = RadialGradient(
    center: Alignment.topRight,
    radius: 1.25,
    colors: [Color(0x403D7DD8), Color(0x003D7DD8)],
  );
  static const BoxDecoration? decoration =
      onCards ? BoxDecoration(gradient: gradient) : null;
}

/// Glass card (.glass-card / .float-card).
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final bool glow;
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = 18,
    this.onTap,
    this.glow = false,
  });

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(
        borderRadius: br,
        boxShadow:
            glow
                ? [
                  BoxShadow(
                    color: const Color(0xFF0A6F89).withValues(alpha: 0.25),
                    blurRadius: 40,
                    offset: const Offset(0, 18),
                  ),
                ]
                : null,
      ),
      child: Material(
        color: AppColors.cardFill,
        shape: RoundedRectangleBorder(
          borderRadius: br,
          side: BorderSide(color: AppColors.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BlueGlow.decoration,
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}
