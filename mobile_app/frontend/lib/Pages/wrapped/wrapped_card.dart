import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/models/trip_summary.dart';

/// Drive Wrapped: one trip as a story-sized picture.
class WrappedCard extends StatelessWidget {
  const WrappedCard({super.key, required this.trip, this.progress = 1});
  final TripSummary trip;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final badge = trip.badge;
    return WrappedLayout(
      progress: progress,
      colors: badge.colors,
      corner: DateFormat('EEE, d MMM').format(trip.start),
      picture:
          (drawn) => CustomPaint(
            painter: _RoutePainter(trip.route, badge.colors, drawn),
          ),
      icon: badge.icon,
      title: badge.label,
      subtitle: badge.reason(trip),
      km: trip.distanceKm,
      smoothness: trip.smoothness,
      stats: [
        ('Time', wrappedDuration(trip.duration)),
        ('Average', '${trip.avgSpeedKmh.round()} km/h'),
        if (trip.topSpeedKmh case final top?)
          ('Top speed', '${top.round()} km/h'),
        if (trip.harshBrakes case final brakes?) ('Harsh brakes', '$brakes'),
        if (trip.sharpTurns case final turns?) ('Sharp turns', '$turns'),
        if (trip.roughSpots case final rough?) ('Rough spots', '$rough'),
      ],
    );
  }
}

/// What every Drive Wrapped card looks like. Always drawn at [size] with its
/// own dark colours, so the shared image is the same from any phone and theme.
class WrappedLayout extends StatelessWidget {
  const WrappedLayout({
    super.key,
    required this.progress,
    required this.colors,
    required this.corner,
    required this.picture,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.km,
    required this.stats,
    this.smoothness,
  });

  /// Plays the card in, from 0 to 1.
  final double progress;
  final List<Color> colors;
  final String corner;

  /// Gets how much of it to draw, from 0 to 1.
  final Widget Function(double drawn) picture;
  final IconData icon;
  final String title;
  final String subtitle;
  final double km;
  final List<(String, String)> stats;
  final int? smoothness;

  /// Three times this is 1080 x 1920, the size of a story.
  static const size = Size(360, 640);

  @override
  Widget build(BuildContext context) {
    final drawn = Curves.easeInOutCubic.transform(
      (progress / 0.75).clamp(0, 1),
    );
    final shown = Curves.easeOut.transform(
      ((progress - 0.45) / 0.4).clamp(0, 1),
    );

    return MediaQuery.withNoTextScaling(
      child: SizedBox.fromSize(
        size: size,
        child: DecoratedBox(
          decoration: const BoxDecoration(color: Color(0xFF04090C)),
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _Glow(colors))),
              Positioned(
                left: 34,
                right: 34,
                top: 78,
                height: 196,
                child: picture(drawn),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(26, 26, 26, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'vehnicate',
                          style: BrandText.display(
                            size: 19,
                            color: Colors.white,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            corner,
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              color: wrappedSoft,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Opacity(
                      opacity: shown,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(icon, color: colors.first, size: 26),
                          const SizedBox(height: 8),
                          FittedBox(
                            child: Text(
                              title,
                              style: BrandText.display(
                                size: 37,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              color: wrappedSoft,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: FittedBox(
                            alignment: Alignment.bottomLeft,
                            fit: BoxFit.scaleDown,
                            child: Text.rich(
                              TextSpan(
                                text: (km * drawn).toStringAsFixed(1),
                                style: BrandText.metric(
                                  size: 58,
                                  color: Colors.white,
                                ),
                                children: const [
                                  TextSpan(
                                    text: ' km',
                                    style: TextStyle(
                                      fontSize: 19,
                                      color: wrappedSoft,
                                      letterSpacing: 0,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (smoothness case final score?)
                          _Smoothness(
                            score: score,
                            shown: drawn,
                            colors: colors,
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const Divider(height: 1, color: Color(0x24FFFFFF)),
                    const SizedBox(height: 16),
                    // Only what is known. Older trips have fewer numbers.
                    for (var i = 0; i < stats.length; i += 3) ...[
                      if (i > 0) const SizedBox(height: 14),
                      Row(
                        children: [
                          for (var j = i; j < i + 3; j++)
                            j < stats.length
                                ? _Stat(stats[j].$1, stats[j].$2)
                                : const Spacer(),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const wrappedSoft = Color(0xB8FFFFFF);

String wrappedDuration(Duration d) {
  final m = d.inMinutes;
  return m < 60 ? '$m min' : '${m ~/ 60} h ${m % 60} min';
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: wrappedSoft, fontSize: 12)),
      ],
    ),
  );
}

class _Smoothness extends StatelessWidget {
  const _Smoothness({
    required this.score,
    required this.shown,
    required this.colors,
  });
  final int score;
  final double shown;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox.square(
        dimension: 62,
        child: CustomPaint(
          painter: _Ring(score / 100 * shown, colors),
          child: Center(
            child: Text(
              '${(score * shown).round()}',
              style: BrandText.metric(
                size: 23,
                color: Colors.white,
                weight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      const Text(
        'Smoothness',
        style: TextStyle(color: wrappedSoft, fontSize: 12),
      ),
    ],
  );
}

class _Ring extends CustomPainter {
  const _Ring(this.value, this.colors);
  final double value;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(3);
    final line =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = const Color(0x24FFFFFF);
    canvas.drawOval(rect, line);
    if (value <= 0) return;
    line
      ..color = Colors.white
      ..shader = LinearGradient(colors: colors).createShader(rect);
    canvas.drawArc(rect, -pi / 2, 2 * pi * value, false, line);
  }

  @override
  bool shouldRepaint(_Ring old) => old.value != value || old.colors != colors;
}

/// Soft light in the badge's colours behind the route.
class _Glow extends CustomPainter {
  const _Glow(this.colors);
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    void orb(Offset center, double radius, Color color, double alpha) {
      final rect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha),
              color.withValues(alpha: alpha * 0.35),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.5, 1],
          ).createShader(rect),
      );
    }

    orb(Offset(size.width * 0.95, size.height * 0.08), 330, colors.last, 0.5);
    orb(Offset(size.width * 0.05, size.height * 0.4), 270, colors.first, 0.26);
  }

  @override
  bool shouldRepaint(_Glow old) => old.colors != colors;
}

/// The route as a glowing line with no map, north up.
class _RoutePainter extends CustomPainter {
  const _RoutePainter(this.route, this.colors, this.drawn);
  final List<LatLng> route;
  final List<Color> colors;
  final double drawn;

  @override
  void paint(Canvas canvas, Size size) {
    if (route.length < 2) return;
    // A degree of longitude is shorter the further from the equator.
    final squeeze = cos(route.first.latitude * pi / 180);
    final points = [
      for (final p in route) Offset(p.longitude * squeeze, -p.latitude),
    ];
    var box = Rect.fromPoints(points.first, points.first);
    for (final p in points) {
      box = box.expandToInclude(Rect.fromPoints(p, p));
    }
    if (box.longestSide == 0) return;
    final scale = min(
      size.width / max(box.width, 1e-9),
      size.height / max(box.height, 1e-9),
    );
    Offset place(Offset p) =>
        (p - box.center) * scale + size.center(Offset.zero);

    final whole = Path()..addPolygon([for (final p in points) place(p)], false);
    final metric = whole.computeMetrics().first;
    final line = metric.extractPath(0, metric.length * drawn);

    Paint stroke(double width) =>
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(whole, stroke(2)..color = const Color(0x1FFFFFFF));
    final shader = LinearGradient(
      begin: Alignment.bottomLeft,
      end: Alignment.topRight,
      colors: colors,
    ).createShader(Offset.zero & size);
    for (final (width, blur, alpha) in const [
      (16.0, 14.0, 0.55),
      (8.0, 5.0, 0.7),
    ]) {
      canvas.drawPath(
        line,
        stroke(width)
          ..shader = shader
          ..color = Colors.white.withValues(alpha: alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
      );
    }
    canvas.drawPath(line, stroke(4.5)..shader = shader);

    // Start is a ring, the car's place now is a dot.
    final start = place(points.first);
    canvas.drawCircle(start, 6.5, Paint()..color = const Color(0xFF04090C));
    canvas.drawCircle(start, 6.5, stroke(2.5)..color = Colors.white);
    final head = metric.getTangentForOffset(metric.length * drawn)?.position;
    if (head != null && drawn > 0) {
      canvas.drawCircle(
        head,
        13,
        Paint()..color = colors.last.withValues(alpha: 0.4),
      );
      canvas.drawCircle(head, 6.5, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_RoutePainter old) =>
      old.drawn != drawn || old.route != route || old.colors != colors;
}
