import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Zomato-style 3D top-down animated vehicle marker for the 2D driving map.
///
/// Renders a 2-wheeler with rider when [vehicleType] is `'bike'` or `'scooty'`,
/// and a 3D top-down car otherwise.
class DriveVehicleMarker extends StatefulWidget {
  const DriveVehicleMarker({
    super.key,
    required this.vehicleType,
    required this.bearingDegrees,
    required this.isMoving,
  });

  final String? vehicleType;
  final double bearingDegrees;
  final bool isMoving;

  @override
  State<DriveVehicleMarker> createState() => _DriveVehicleMarkerState();
}

class _DriveVehicleMarkerState extends State<DriveVehicleMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bobController;

  @override
  void initState() {
    super.initState();
    _bobController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _bobController.dispose();
    super.dispose();
  }

  bool get _isTwoWheeler {
    final type = widget.vehicleType?.toLowerCase().trim();
    return type == 'bike' || type == 'scooty';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _bobController,
      builder: (context, _) {
        final pulse = widget.isMoving ? _bobController.value : 0.35;
        return TweenAnimationBuilder<double>(
          tween: Tween<double>(end: widget.bearingDegrees * (math.pi / 180)),
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          builder: (context, angle, child) {
            return Transform.rotate(
              angle: angle,
              child: CustomPaint(
                size: const Size(64, 64),
                painter:
                    _isTwoWheeler
                        ? _TwoWheeler3DPainter(pulse: pulse)
                        : _Car3DPainter(pulse: pulse),
              ),
            );
          },
        );
      },
    );
  }
}

class _Car3DPainter extends CustomPainter {
  const _Car3DPainter({required this.pulse});

  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // 1. Subtle ground halo
    canvas.drawCircle(
      Offset(cx, cy),
      26 + pulse * 3,
      Paint()..color = const Color(0xFF1A73E8).withOpacity(0.14),
    );

    // 2. 3D drop shadow offset to bottom-right
    final shadowRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx + 2.5, cy + 4.5), width: 28, height: 48),
      const Radius.circular(11),
    );
    canvas.drawRRect(
      shadowRect,
      Paint()
        ..color = Colors.black.withOpacity(0.38)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // 3. Headlight glow cones (pointing up = 0° north)
    final beamPaint =
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Colors.amberAccent.withOpacity(0.35),
              Colors.amberAccent.withOpacity(0.0),
            ],
          ).createShader(Rect.fromLTWH(cx - 14, cy - 36, 28, 16));
    canvas.drawPath(
      Path()
        ..moveTo(cx - 8, cy - 22)
        ..lineTo(cx - 14, cy - 34)
        ..lineTo(cx + 14, cy - 34)
        ..lineTo(cx + 8, cy - 22)
        ..close(),
      beamPaint,
    );

    // 4. Four wheels
    final wheelPaint = Paint()..color = const Color(0xFF111318);
    for (final dy in [-13.0, 12.0]) {
      for (final dx in [-13.5, 13.5]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx + dx, cy + dy), width: 4, height: 9),
            const Radius.circular(2),
          ),
          wheelPaint,
        );
      }
    }

    // 5. Car body with 3D metallic gradient
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy), width: 26, height: 46),
      const Radius.circular(10),
    );
    final bodyPaint =
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Color(0xFF1557B0),
              Color(0xFF3B82F6),
              Color(0xFF60A5FA),
              Color(0xFF1D4ED8),
            ],
          ).createShader(bodyRect.outerRect);
    canvas.drawRRect(bodyRect, bodyPaint);

    // Body rim highlight
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withOpacity(0.55),
    );

    // 6. Windshield + rear glass
    final glassPaint = Paint()..color = const Color(0xFF0F172A);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy - 8), width: 20, height: 11),
        const Radius.circular(4),
      ),
      glassPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy + 12), width: 18, height: 7),
        const Radius.circular(3),
      ),
      glassPaint,
    );

    // 7. Elevated 3D roof panel
    final roofRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy + 2), width: 18, height: 15),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      roofRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF93C5FD), Color(0xFF2563EB)],
        ).createShader(roofRect.outerRect),
    );

    // 8. Headlights & taillights
    final headPaint = Paint()..color = const Color(0xFFFEF08A);
    final tailPaint = Paint()..color = const Color(0xFFEF4444);
    canvas.drawCircle(Offset(cx - 8, cy - 21), 2.2, headPaint);
    canvas.drawCircle(Offset(cx + 8, cy - 21), 2.2, headPaint);
    canvas.drawCircle(Offset(cx - 8, cy + 21), 2.0, tailPaint);
    canvas.drawCircle(Offset(cx + 8, cy + 21), 2.0, tailPaint);
  }

  @override
  bool shouldRepaint(_Car3DPainter oldDelegate) => oldDelegate.pulse != pulse;
}

class _TwoWheeler3DPainter extends CustomPainter {
  const _TwoWheeler3DPainter({required this.pulse});

  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final lean = (pulse - 0.5) * 1.6; // subtle rider animation

    // 1. Subtle ground halo
    canvas.drawCircle(
      Offset(cx, cy),
      24 + pulse * 3,
      Paint()..color = const Color(0xFF1A73E8).withOpacity(0.14),
    );

    // 2. 3D drop shadow
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx + 2.5, cy + 4.5), width: 18, height: 42),
        const Radius.circular(9),
      ),
      Paint()
        ..color = Colors.black.withOpacity(0.38)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // 3. Headlight beam
    final beamPaint =
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Colors.amberAccent.withOpacity(0.38),
              Colors.amberAccent.withOpacity(0.0),
            ],
          ).createShader(Rect.fromLTWH(cx - 10, cy - 34, 20, 14));
    canvas.drawPath(
      Path()
        ..moveTo(cx - 3, cy - 20)
        ..lineTo(cx - 10, cy - 33)
        ..lineTo(cx + 10, cy - 33)
        ..lineTo(cx + 3, cy - 20)
        ..close(),
      beamPaint,
    );

    // 4. Front & rear tires
    final tirePaint = Paint()..color = const Color(0xFF111318);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy - 17), width: 5, height: 10),
        const Radius.circular(2.5),
      ),
      tirePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy + 16), width: 6, height: 10),
        const Radius.circular(3),
      ),
      tirePaint,
    );

    // 5. Handlebars
    canvas.drawLine(
      Offset(cx - 11, cy - 11),
      Offset(cx + 11, cy - 11),
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );

    // 6. Scooter/bike 3D body
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy + 1), width: 14, height: 32),
      const Radius.circular(7),
    );
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF1557B0), Color(0xFF60A5FA), Color(0xFF1D4ED8)],
        ).createShader(bodyRect.outerRect),
    );

    // 7. Rider shoulders + helmet (subtle animated bob)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx + lean, cy + 1), width: 19, height: 11),
        const Radius.circular(5.5),
      ),
      Paint()..color = const Color(0xFF1E293B),
    );
    // Helmet with 3D specular highlight
    canvas.drawCircle(
      Offset(cx + lean, cy - 2),
      7.2,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Color(0xFFFFFFFF), Color(0xFFE2E8F0), Color(0xFF64748B)],
        ).createShader(
          Rect.fromCircle(center: Offset(cx + lean, cy - 2), radius: 7.2),
        ),
    );
    // Visor
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx + lean, cy - 2), radius: 6.2),
      -math.pi * 0.8,
      math.pi * 0.6,
      false,
      Paint()
        ..color = const Color(0xFF0F172A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    // 8. Headlight & taillight
    canvas.drawCircle(Offset(cx, cy - 19), 2.2, Paint()..color = const Color(0xFFFEF08A));
    canvas.drawCircle(Offset(cx, cy + 19), 2.0, Paint()..color = const Color(0xFFEF4444));
  }

  @override
  bool shouldRepaint(_TwoWheeler3DPainter oldDelegate) =>
      oldDelegate.pulse != pulse;
}
