import 'package:flutter/material.dart';
import 'package:vehnway/Pages/wrapped/wrapped_page.dart';
import 'package:vehnway/Widgets/brand/brand.dart';

/// Opens Drive Wrapped. Brighter than the cards around it, in both themes, so
/// people notice it.
class WrappedBanner extends StatelessWidget {
  const WrappedBanner({
    super.key,
    required this.subtitle,
    this.card,
    this.onStartDrive,
  });
  final String subtitle;

  /// The card to open. Without one, the banner only shows its text.
  final Widget Function(double progress)? card;

  /// See [WrappedPage.onStartDrive].
  final VoidCallback? onStartDrive;

  static const _radius = BorderRadius.all(Radius.circular(24));

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: const BoxDecoration(
      borderRadius: _radius,
      boxShadow: [
        BoxShadow(
          color: Color(0x52C02A8C),
          blurRadius: 22,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: Material(
      borderRadius: _radius,
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF5B21B6), Color(0xFFA21C8A), Color(0xFFDB2777)],
          ),
        ),
        child: InkWell(
          onTap:
              card == null
                  ? null
                  : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder:
                          (_) => WrappedPage(
                            cards: [card!],
                            onStartDrive: onStartDrive,
                          ),
                    ),
                  ),
          child: CustomPaint(
            painter: const _RouteLine(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 126, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Drive Wrapped',
                    style: BrandText.display(size: 24, color: Colors.white),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.white, fontSize: 13.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A glowing route on the right, like the one on the card itself.
class _RouteLine extends CustomPainter {
  const _RouteLine();

  @override
  void paint(Canvas canvas, Size size) {
    final left = size.width - 118, h = size.height;
    final start = Offset(left, h * 0.76);
    final end = Offset(left + 90, h * 0.26);
    final path =
        Path()
          ..moveTo(start.dx, start.dy)
          ..cubicTo(left + 34, h * 0.86, left + 22, h * 0.3, left + 48, h * 0.4)
          ..cubicTo(left + 70, h * 0.5, left + 58, h * 0.8, end.dx, end.dy);
    Paint line(double width, Color color) =>
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width
          ..color = color;
    canvas.drawPath(
      path,
      line(10, const Color(0x80FFFFFF))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(path, line(3.5, Colors.white));
    canvas.drawCircle(start, 5, Paint()..color = const Color(0xFFA21C8A));
    canvas.drawCircle(start, 5, line(2.5, Colors.white));
    canvas.drawCircle(end, 11, Paint()..color = const Color(0x59FFFFFF));
    canvas.drawCircle(end, 5.5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_RouteLine old) => false;
}
