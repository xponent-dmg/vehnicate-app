import 'package:flutter/material.dart';

/// A coupon shape: two parts with a dashed tear line and a notch on each side.
class CouponTicket extends StatelessWidget {
  const CouponTicket({
    super.key,
    required this.top,
    required this.bottom,
    this.faded = false,
  });

  final Widget top;
  final Widget bottom;

  /// For coupons that can't be used any more.
  final bool faded;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      // Its own layer, so the notches cut through to the page behind.
      clipBehavior: Clip.antiAliasWithSaveLayer,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors:
                faded
                    ? const [Color(0xFF55555F), Color(0xFF3F3F48)]
                    : const [Color(0xFF5B36D9), Color(0xFF9A3BC9)],
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            top,
            const CustomPaint(size: Size.fromHeight(28), painter: _TearLine()),
            bottom,
          ],
        ),
      ),
    );
  }
}

class _TearLine extends CustomPainter {
  const _TearLine();

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final hole = Paint()..blendMode = BlendMode.clear;
    canvas.drawCircle(Offset(0, y), y, hole);
    canvas.drawCircle(Offset(size.width, y), y, hole);
    final dash =
        Paint()
          ..color = Colors.white.withValues(alpha: 0.4)
          ..strokeWidth = 1.2;
    for (var x = y + 10; x < size.width - y - 10; x += 9) {
      canvas.drawLine(Offset(x, y), Offset(x + 5, y), dash);
    }
  }

  @override
  bool shouldRepaint(_TearLine oldDelegate) => false;
}

/// Stands in for a partner's logo until there is an image for it.
class PartnerMark extends StatelessWidget {
  const PartnerMark(this.name, {super.key, this.size = 52});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color(0xFF2A1463),
      borderRadius: BorderRadius.circular(size * 0.28),
    ),
    child: Text(
      name.split(' ').map((w) => w[0]).take(2).join(),
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        color: Colors.white,
        fontSize: size * 0.36,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// White button, used on top of a ticket.
class TicketButton extends StatelessWidget {
  const TicketButton({super.key, required this.onPressed, required this.child});
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      backgroundColor: Colors.white,
      foregroundColor: const Color(0xFF4A25B8),
      disabledBackgroundColor: Colors.white.withValues(alpha: 0.2),
      disabledForegroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    ),
    child: child,
  );
}
