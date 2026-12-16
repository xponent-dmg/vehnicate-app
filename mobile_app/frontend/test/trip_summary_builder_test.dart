import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:vehnway/models/trip_summary.dart';
import 'package:vehnway/services/trip_summary_builder.dart';

const _home = LatLng(13, 80);
const _metre = 1 / 111320;

/// Drives north, one reading a second, at the given speeds in m/s.
List<GpsFix> _drive(List<double> speeds, {List<double>? bearings}) {
  var north = 0.0;
  return [
    for (var i = 0; i < speeds.length; i++)
      GpsFix(
        i * 1000,
        LatLng(_home.latitude + (north += speeds[i]) * _metre, 80),
        speeds[i],
        bearings?[i] ?? 0,
      ),
  ];
}

List<double> _steady(double speed, int seconds) => List.filled(seconds, speed);

TripSummary? _build(
  List<GpsFix> gps, {
  int? seconds,
  double km = 0,
  List<LatLng> route = const [],
}) {
  final start = DateTime(2026, 12, 1, 10);
  return TripSummaryBuilder.build(
    gps: gps,
    start: start,
    end: start.add(Duration(seconds: seconds ?? gps.length)),
    savedKm: km,
    route: route,
  );
}

double _metres(LatLng a, LatLng b) => (a.latitude - b.latitude).abs() / _metre;

void main() {
  test('a calm drive', () {
    final t = _build(_drive(_steady(10, 600)))!;
    expect(t.distanceKm, closeTo(6, 0.05));
    expect(t.topSpeedKmh, closeTo(36, 0.1));
    expect([t.harshBrakes, t.sharpTurns, t.smoothness], [0, 0, 100]);
    expect(t.roughSpots, isNull);
  });

  test('the saved distance is used when there is one', () {
    expect(_build(_drive(_steady(10, 600)), km: 7.5)!.distanceKm, 7.5);
  });

  test('a hard stop counts once and a gentle one does not', () {
    final hard = [..._steady(15, 300), 10.0, 5.0, 0.0, ..._steady(0, 60)];
    expect(_build(_drive(hard))!.harshBrakes, 1);
    final gentle = [
      ..._steady(15, 300),
      for (var v = 14.0; v >= 0; v--) v,
      ..._steady(0, 60),
    ];
    final t = _build(_drive(gentle))!;
    expect([t.harshBrakes, t.smoothness], [0, 100]);
  });

  test('a gap in the recording is not a hard stop', () {
    final before = _drive(_steady(15, 300));
    final gps = [
      ...before,
      for (var i = 0; i < 60; i++)
        GpsFix(330000 + i * 1000, before.last.position, 0, 0),
    ];
    expect(_build(gps, seconds: 390)!.harshBrakes, 0);
  });

  test('turns count across north, but not when crawling', () {
    final bearings = [
      for (var i = 0; i < 400; i++) i < 200 ? 340.0 : (i == 200 ? 0.0 : 20.0),
    ];
    final fast = _build(_drive(_steady(12, 400), bearings: bearings))!;
    expect(fast.sharpTurns, 1);
    final slow = _build(_drive(_steady(3, 400), bearings: bearings))!;
    expect(slow.sharpTurns, 0);
  });

  test('one wrong speed or place changes nothing', () {
    final gps = _drive(_steady(10, 600));
    gps[300] = const GpsFix(300000, LatLng(14, 81), 60, 0);
    final t = _build(gps)!;
    expect(t.topSpeedKmh, closeTo(36, 0.1));
    expect(t.distanceKm, closeTo(6, 0.05));
  });

  test('both ends of the route are hidden', () {
    final gps = _drive(_steady(10, 600));
    final route = _build(gps)!.route;
    expect(route.length, greaterThan(50));
    for (final p in route) {
      expect(_metres(p, gps.first.position), greaterThanOrEqualTo(299));
      expect(_metres(p, gps.last.position), greaterThanOrEqualTo(299));
    }
  });

  test('home stays hidden when the first reading was an old one', () {
    final gps = _drive(_steady(10, 600));
    final home = gps[1].position;
    gps[0] = const GpsFix(0, LatLng(12, 80), 0, 0);
    final route = _build(gps)!.route;
    expect(route, isNotEmpty);
    for (final p in route) {
      expect(_metres(p, home), greaterThanOrEqualTo(299));
    }
  });

  test('an older trip without GPS readings shows only what is known', () {
    final path = [for (final g in _drive(_steady(50, 100))) g.position];
    final t = _build([], seconds: 600, km: 5, route: path)!;
    expect(t.distanceKm, 5);
    expect(
      [t.topSpeedKmh, t.harshBrakes, t.sharpTurns, t.smoothness],
      [null, null, null, null],
    );
    expect(_metres(t.route.first, path.first), greaterThanOrEqualTo(299));
    expect(_metres(t.route.last, path.last), greaterThanOrEqualTo(299));
    expect(_build([], seconds: 600, route: path), isNull);
  });

  test('a short trip has no route, score or sometimes no card', () {
    final short = _build(_drive(_steady(10, 70)))!;
    expect(short.route, isEmpty);
    expect(short.smoothness, isNull);
    expect(_build(_drive(_steady(5, 40))), isNull);
    expect(_build(_drive(_steady(10, 600)), seconds: 0), isNull);
    expect(_build(_drive(_steady(10, 600)), seconds: 3600), isNull);
    expect(_build([]), isNull);
  });
}
