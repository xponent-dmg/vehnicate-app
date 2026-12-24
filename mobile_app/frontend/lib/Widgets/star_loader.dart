import 'dart:math';

import 'package:flutter/material.dart';

/// The app's one loading icon: a four-pointed star that keeps turning.
/// [StarRefreshIndicator] draws the same star for pull-to-refresh.
class StarLoader extends StatefulWidget {
  const StarLoader({super.key, this.size = 32, this.color});

  /// For use inside a button or a text field.
  const StarLoader.small({super.key, this.size = 20, this.color});

  final double size;

  /// The theme's primary colour if not set.
  final Color? color;

  @override
  State<StarLoader> createState() => _StarLoaderState();
}

class _StarLoaderState extends State<StarLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turns = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  )..repeat();

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _turns,
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: AstroidStarPainter(
          color: widget.color ?? Theme.of(context).primaryColor,
        ),
      ),
    );
  }
}

/// Draws a smooth 4-pointed star using the astroid curve:
///   x = R · cos³(t),  y = R · sin³(t)
///
/// This produces concave, softly-curved sides between the four cardinal tips.
class AstroidStarPainter extends CustomPainter {
  const AstroidStarPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true;

    final fillPaint =
        Paint()
          ..color = color
          ..style = PaintingStyle.fill
          ..isAntiAlias = true;

    final double fullSize = (size.width / 2) - 0.75; // Adjust for stroke width
    final center = Offset(size.width / 2, size.height / 2);
    final path = Path();

    // Control point distance for the quadratic curves
    // This controls how much the sides curve inward
    final double controlPointDistance = fullSize * 0.4;

    for (int i = 0; i < 4; i++) {
      final angle = (i * pi / 2); // 90 degree rotation for each point

      // Calculate point position
      final pointX = center.dx + cos(angle) * fullSize;
      final pointY = center.dy + sin(angle) * fullSize;

      if (i == 0) {
        path.moveTo(pointX, pointY);
      } else {
        // Calculate control point for the quadratic curve
        final prevAngle = ((i - 1) * pi / 2);
        final midAngle = prevAngle + pi / 4; // Halfway between points

        final controlX = center.dx + cos(midAngle) * controlPointDistance;
        final controlY = center.dy + sin(midAngle) * controlPointDistance;

        // Draw curved line to next point
        path.quadraticBezierTo(controlX, controlY, pointX, pointY);
      }
    }

    // Close the path with final curve
    final controlX = center.dx + cos(7 * pi / 4) * controlPointDistance;
    final controlY = center.dy + sin(7 * pi / 4) * controlPointDistance;

    path.quadraticBezierTo(controlX, controlY, center.dx + fullSize, center.dy);

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(AstroidStarPainter oldDelegate) =>
      oldDelegate.color != color;
}
