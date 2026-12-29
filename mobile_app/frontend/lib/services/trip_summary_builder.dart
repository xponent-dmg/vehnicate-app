import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:vehnway/models/trip_summary.dart';

/// One GPS reading, recorded about once a second.
class GpsFix {
  const GpsFix(this.ms, this.position, this.speed, this.bearing);

  /// Milliseconds since the epoch.
  final int ms;
  final LatLng position;

  /// Metres per second.
  final double speed;

  /// Degrees from north, if the phone knew it.
  final double? bearing;
}

/// Works out a Drive Wrapped card from a trip's GPS readings. The phone can
/// sit at any angle in the car, so its motion sensor can't reliably tell
/// braking from turning, and GPS is used instead.
///
/// The limits are starting guesses, to be adjusted against known trips.
abstract final class TripSummaryBuilder {
  /// m/s², for braking and speeding up.
  static const harshChange = 3.0;

  /// m/s² sideways, only above [turnMinSpeed].
  static const sharpTurn = 4.0;
  static const turnMinSpeed = 15 / 3.6;

  /// Points lost for each harsh moment per 10 km.
  static const pointsPerHarsh = 8;

  /// Metres hidden around both ends of the route, so a shared card doesn't
  /// show where someone lives.
  static const hiddenEnds = 300.0;

  static const _impossibleSpeed = 70.0; // m/s, about 250 km/h

  /// Null when there isn't enough to make a fair card. Without enough GPS
  /// readings, [savedKm] and [route] still make a simpler one.
  ///
  /// [start] and [end] are
  /// in the time zone to show. [savedKm] is the distance stored with the trip,
  /// or 0 if it hasn't been worked out. [roughSpots] is null if unknown.
  static TripSummary? build({
    required List<GpsFix> gps,
    required DateTime start,
    required DateTime end,
    double savedKm = 0,
    int? roughSpots,
    List<LatLng> route = const [],
  }) {
    final seconds = end.difference(start).inSeconds;
    if (seconds <= 0) return null;
    // Half the trip missing would make the counts and top speed wrong.
    if (gps.length < 30 ||
        (gps.last.ms - gps.first.ms) / 1000 < seconds * 0.5) {
      if (savedKm < 0.5 || route.length < 2) return null;
      return TripSummary(
        start: start,
        end: end,
        distanceKm: savedKm,
        roughSpots: roughSpots,
        route: hideEnds(route),
      );
    }

    final pieces = _pieces(gps);
    final km =
        savedKm > 0
            ? savedKm
            : pieces.fold(0.0, (sum, p) => sum + _length(p)) / 1000;
    if (km < 0.5) return null;

    final brakes = _count(
      gps,
      (a, b, s) => (a.speed - b.speed) / s,
      harshChange,
    );
    final accels = _count(
      gps,
      (a, b, s) => (b.speed - a.speed) / s,
      harshChange,
    );
    final turns = _count(gps, _sideways, sharpTurn);

    final longest = pieces.reduce((a, b) => _length(a) >= _length(b) ? a : b);
    return TripSummary(
      start: start,
      end: end,
      distanceKm: km,
      topSpeedKmh: _topSpeed(gps) * 3.6,
      harshBrakes: brakes,
      sharpTurns: turns,
      roughSpots: roughSpots,
      // One harsh moment on a very short trip shouldn't ruin the score.
      smoothness:
          km < 1
              ? null
              : (100 -
                      pointsPerHarsh *
                          (brakes + accels + turns) *
                          10 /
                          math.max(km, 5))
                  .round()
                  .clamp(0, 100),
      route: hideEnds(longest),
    );
  }

  /// The route without the parts near where it starts and ends. Empty if too
  /// little is left to draw.
  static List<LatLng> hideEnds(List<LatLng> route) {
    if (route.length < 2) return const [];
    bool clear(LatLng p, LatLng end) => _metres(p, end) >= hiddenEnds;
    final from = route.indexWhere((p) => clear(p, route.first));
    final to = route.lastIndexWhere((p) => clear(p, route.last));
    if (from < 0 || to - from < 2) return const [];
    final kept = route.sublist(from, to + 1);
    if (_length(kept) < hiddenEnds) return const [];
    // Plenty for a small drawing.
    final step = math.max(1, (kept.length / 300).ceil());
    return [for (var i = 0; i < kept.length - 1; i += step) kept[i], kept.last];
  }

  /// The path, about every 10 m. Single wrong readings are skipped. If the
  /// position really moves somewhere impossible, such as when the first
  /// reading was an old one, a new piece starts.
  static List<List<LatLng>> _pieces(List<GpsFix> gps) {
    final pieces = [
      [gps.first.position],
    ];
    var last = gps.first;
    var skipped = 0;
    for (final g in gps.skip(1)) {
      final metres = _metres(last.position, g.position);
      if (metres < 10) {
        skipped = 0;
        continue;
      }
      final s = math.max(1.0, (g.ms - last.ms) / 1000);
      if (metres / s > _impossibleSpeed && ++skipped < 5) continue;
      if (skipped >= 5) {
        pieces.add([g.position]);
      } else {
        pieces.last.add(g.position);
      }
      skipped = 0;
      last = g;
    }
    return pieces;
  }

  /// Highest speed held for about 3 seconds, so one bad reading can't win.
  static double _topSpeed(List<GpsFix> gps) {
    var top = 0.0;
    for (var i = 0; i < gps.length; i++) {
      var low = gps[i].speed;
      for (var j = i + 1; j < gps.length; j++) {
        final ms = gps[j].ms - gps[i].ms;
        if (ms > 5000) break;
        low = math.min(low, gps[j].speed);
        if (ms >= 2500) {
          top = math.max(top, low);
          break;
        }
      }
    }
    return top;
  }

  /// How many separate times [force] reaches [limit], measured over about two
  /// seconds because the phone sometimes repeats a reading.
  static int _count(
    List<GpsFix> gps,
    double Function(GpsFix a, GpsFix b, double seconds) force,
    double limit,
  ) {
    var count = 0;
    int? lastMs;
    var j = 0;
    for (var i = 0; i < gps.length; i++) {
      if (j < i) j = i;
      while (j < gps.length && gps[j].ms - gps[i].ms < 1800) {
        j++;
      }
      if (j == gps.length) break;
      final ms = gps[j].ms - gps[i].ms;
      if (ms > 3500) continue; // a gap in the recording
      if (gps[i].speed > _impossibleSpeed || gps[j].speed > _impossibleSpeed) {
        continue;
      }
      if (force(gps[i], gps[j], ms / 1000) < limit) continue;
      if (lastMs == null || gps[i].ms - lastMs > 3000) count++;
      lastMs = gps[i].ms;
    }
    return count;
  }

  static double _sideways(GpsFix a, GpsFix b, double seconds) {
    final from = a.bearing, to = b.bearing;
    final slowest = math.min(a.speed, b.speed);
    if (from == null || to == null || slowest < turnMinSpeed) return 0;
    var turn = (to - from).abs() % 360;
    if (turn > 180) turn = 360 - turn;
    return (a.speed + b.speed) / 2 * turn * math.pi / 180 / seconds;
  }

  static double _metres(LatLng a, LatLng b) {
    const perDegree = 111320.0;
    final y = (b.latitude - a.latitude) * perDegree;
    final x =
        (b.longitude - a.longitude) *
        perDegree *
        math.cos(a.latitude * math.pi / 180);
    return math.sqrt(x * x + y * y);
  }

  static double _length(List<LatLng> path) {
    var total = 0.0;
    for (var i = 1; i < path.length; i++) {
      total += _metres(path[i - 1], path[i]);
    }
    return total;
  }
}
