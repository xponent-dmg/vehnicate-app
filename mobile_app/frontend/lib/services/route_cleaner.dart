import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Turns a trip's GPS fixes and the server's road-snapped points into a line
/// that follows the drive.
///
/// The phone often repeats one fix for several seconds, and the server then
/// snaps some points to a side road and back, which draws spikes and
/// triangles. This keeps one point per real fix, trusts a snapped point only
/// when it is close to the fix it came from, and removes sharp out-and-back
/// spikes.
class RouteCleaner {
  /// A snapped point further than this from its own fix is on the wrong road.
  static const maxSnapM = 15.0;

  /// Spikes shorter than this that turn back on themselves are removed.
  static const maxSpikeM = 150.0;

  /// A turn sharper than this (degrees between the way in and the way out)
  /// counts as turning back.
  static const spikeAngle = 35.0;

  static const _distance = Distance();

  /// [gps] rows have `timestamp_ms`, `latitude`, `longitude`. [matched] rows
  /// have `matched_lat`, `matched_lon`, `match_raw_distance` and, where the
  /// table has it, `timestamp_ms`. Both are in time order.
  static List<LatLng> clean(
    List<Map<String, dynamic>> gps,
    List<Map<String, dynamic>> matched,
  ) {
    final byTime = <num, Map<String, dynamic>>{
      for (final m in matched)
        if (m['timestamp_ms'] case final num t) t: m,
    };
    final pairByIndex = byTime.isEmpty && matched.length == gps.length;

    final points = <LatLng>[];
    LatLng? lastFix;
    for (var i = 0; i < gps.length; i++) {
      final g = gps[i];
      final lat = _num(g['latitude']), lon = _num(g['longitude']);
      if (lat == null || lon == null || (lat == 0 && lon == 0)) continue;
      final fix = LatLng(lat, lon);
      // The same fix sent again: the phone had nothing new.
      if (lastFix != null &&
          lastFix.latitude == fix.latitude &&
          lastFix.longitude == fix.longitude) {
        continue;
      }
      lastFix = fix;

      final m =
          pairByIndex
              ? matched[i]
              : (g['timestamp_ms'] is num ? byTime[g['timestamp_ms']] : null);
      final mLat = _pick(m, const ['matched_lat', 'matched_latitude']);
      final mLon = _pick(m, const [
        'matched_lon',
        'matched_lng',
        'matched_longitude',
      ]);
      final off = _num(m?['match_raw_distance']);
      final snapped = mLat != null && mLon != null ? LatLng(mLat, mLon) : null;
      final good =
          snapped != null &&
          (off == null ? _distance(snapped, fix) <= maxSnapM : off <= maxSnapM);
      points.add(good ? snapped : fix);
    }
    return removeSpikes(points);
  }

  /// When only snapped points exist (no GPS rows), at least drop repeats and
  /// spikes.
  static List<LatLng> cleanPoints(List<LatLng> points) {
    final out = <LatLng>[];
    for (final p in points) {
      if (out.isNotEmpty &&
          out.last.latitude == p.latitude &&
          out.last.longitude == p.longitude) {
        continue;
      }
      out.add(p);
    }
    return removeSpikes(out);
  }

  /// Removes points where the line goes out and comes straight back.
  static List<LatLng> removeSpikes(List<LatLng> input) {
    var points = List<LatLng>.of(input);
    for (var pass = 0; pass < 5; pass++) {
      final out = <LatLng>[];
      var removed = false;
      for (var i = 0; i < points.length; i++) {
        if (out.isEmpty || i == points.length - 1) {
          out.add(points[i]);
          continue;
        }
        final a = out.last, b = points[i], c = points[i + 1];
        final ab = _distance(a, b), bc = _distance(b, c);
        if (ab < 1 || bc < 1) {
          out.add(b);
          continue;
        }
        final turn = _angle(a, b, c);
        if (turn < spikeAngle && math.min(ab, bc) <= maxSpikeM) {
          removed = true; // out to b and straight back: skip b
          continue;
        }
        out.add(b);
      }
      points = out;
      if (!removed) break;
    }
    return points;
  }

  /// The angle at [b] between the way back to [a] and the way on to [c].
  /// Near 0 means the line turns right back on itself.
  static double _angle(LatLng a, LatLng b, LatLng c) {
    final ba = _distance.bearing(b, a), bc = _distance.bearing(b, c);
    var d = (ba - bc).abs() % 360;
    if (d > 180) d = 360 - d;
    return d;
  }

  static double? _num(dynamic v) => v is num ? v.toDouble() : null;

  static double? _pick(Map<String, dynamic>? r, List<String> keys) {
    if (r == null) return null;
    for (final k in keys) {
      if (r[k] case final num v) return v.toDouble();
    }
    return null;
  }
}
