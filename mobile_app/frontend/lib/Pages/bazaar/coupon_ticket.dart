import 'dart:math';

import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/brand/brand.dart';

/// A coupon shape: two parts with a dashed tear line and a notch on each side.
/// [tear] goes from 0 (whole) to 1 (the bottom part torn off).
class CouponTicket extends StatelessWidget {
  const CouponTicket({
    super.key,
    required this.top,
    required this.bottom,
    this.faded = false,
    this.tear = 0,
  });

  final Widget top;
  final Widget bottom;
  final double tear;

  /// For coupons that ran out.
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final colors =
        faded
            ? const [Color(0xFF55555F), Color(0xFF4A4A54), Color(0xFF3F3F48)]
            : const [Color(0xFF5B36D9), Color(0xFF7B38D1), Color(0xFF9A3BC9)];
    // It rips open from the left, then comes away and drops a little.
    final rip = Curves.easeInOut.transform((tear / 0.6).clamp(0, 1));
    final drop = Curves.easeOutBack.transform(((tear - 0.6) / 0.4).clamp(0, 1));
    final rough = (tear * 6).clamp(0.0, 1.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipPath(
          clipper: _HalfClipper(isTop: true, rough: rough),
          child: _Half(
            colors: [colors[0], colors[1]],
            children: [top, _TearEdge(isTop: true, hidden: tear > 0)],
          ),
        ),
        Transform.translate(
          // The half pixel hides the seam while the ticket is whole.
          offset: Offset(0, tear == 0 ? -0.5 : 14 * drop),
          child: Transform.rotate(
            alignment: Alignment.topRight,
            angle: -0.075 * rip + 0.04 * drop,
            child: ClipPath(
              clipper: _HalfClipper(isTop: false, rough: rough),
              child: _Half(
                colors: [colors[1], colors[2]],
                children: [_TearEdge(isTop: false, hidden: tear > 0), bottom],
              ),
            ),
          ),
        ),
        // Room for the part that dropped.
        SizedBox(height: 30 * rip),
      ],
    );
  }
}

const _notch = 14.0;

class _Half extends StatelessWidget {
  const _Half({required this.colors, required this.children});
  final List<Color> colors;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      ),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// Rounded on the outside. On the tear side: a notch in each corner, and a
/// ragged edge once [rough] is above 0.
class _HalfClipper extends CustomClipper<Path> {
  const _HalfClipper({required this.isTop, required this.rough});
  final bool isTop;
  final double rough;

  @override
  Path getClip(Size size) {
    const corner = Radius.circular(26);
    const notch = Radius.circular(_notch);
    final w = size.width;
    final h = size.height;
    // Drawn for the bottom half, then flipped for the top one.
    final path =
        Path()
          ..moveTo(0, _notch)
          ..arcToPoint(
            const Offset(_notch, 0),
            radius: notch,
            clockwise: false,
          );
    if (rough > 0) {
      final random = Random(7);
      for (var x = _notch + 6; x < w - _notch - 4; x += 6) {
        path.lineTo(x, rough * 5 * random.nextDouble());
      }
    }
    path
      ..lineTo(w - _notch, 0)
      ..arcToPoint(Offset(w, _notch), radius: notch, clockwise: false)
      ..lineTo(w, h - 26)
      ..arcToPoint(Offset(w - 26, h), radius: corner)
      ..lineTo(26, h)
      ..arcToPoint(Offset(0, h - 26), radius: corner)
      ..close();
    if (!isTop) return path;
    return path.transform(
      (Matrix4.identity()
            ..setEntry(1, 1, -1)
            ..setEntry(1, 3, h))
          .storage,
    );
  }

  @override
  bool shouldReclip(_HalfClipper old) =>
      old.rough != rough || old.isTop != isTop;
}

/// Half the height of the tear line, with half of the dashes.
class _TearEdge extends StatelessWidget {
  const _TearEdge({required this.isTop, required this.hidden});
  final bool isTop;
  final bool hidden;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.fromHeight(_notch),
    painter: hidden ? null : _Dashes(isTop),
  );
}

class _Dashes extends CustomPainter {
  const _Dashes(this.isTop);
  final bool isTop;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.4);
    final y = isTop ? size.height - 0.6 : 0.0;
    for (var x = _notch + 10; x < size.width - _notch - 10; x += 9) {
      canvas.drawRect(Rect.fromLTWH(x, y, 5, 0.6), paint);
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.isTop != isTop;
}

/// Rubber stamp that lands on a used coupon. [progress] goes from 0 to 1.
class RedeemedStamp extends StatelessWidget {
  const RedeemedStamp({super.key, required this.progress, required this.date});
  final double progress;
  final String date;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFFBE185D);
    final t = Curves.easeInCubic.transform(progress);
    return Opacity(
      opacity: (progress * 2.5).clamp(0, 1),
      child: Transform.rotate(
        angle: -0.16,
        child: Transform.scale(
          scale: 1.8 - 0.8 * t,
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 9, 18, 9),
              decoration: BoxDecoration(
                border: Border.all(color: ink, width: 3),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'REDEEMED',
                    style: TextStyle(
                      color: ink,
                      fontSize: 25,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2.5,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    date,
                    style: BrandText.mono(
                      size: 11.5,
                      color: ink,
                      weight: FontWeight.w700,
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
