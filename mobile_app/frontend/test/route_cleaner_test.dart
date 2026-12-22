import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:vehnway/services/route_cleaner.dart';
import 'package:vehnway/services/supabase/trip_service.dart';

Map<String, dynamic> fix(int t, double lat, double lon) => {
  'timestamp_ms': t,
  'latitude': lat,
  'longitude': lon,
};

Map<String, dynamic> snap(int t, double lat, double lon, double off) => {
  'timestamp_ms': t,
  'matched_lat': lat,
  'matched_lon': lon,
  'match_raw_distance': off,
};

void main() {
  test('a fix repeated by the phone is kept once', () {
    final gps = [
      fix(1, 12.9600, 80.1100),
      fix(2, 12.9600, 80.1100),
      fix(3, 12.9600, 80.1100),
      fix(4, 12.9610, 80.1100),
    ];
    expect(RouteCleaner.clean(gps, const []).length, 2);
  });

  test('a snap far from its fix is replaced by the fix', () {
    final gps = [fix(1, 12.9600, 80.1100), fix(2, 12.9610, 80.1100)];
    final matched = [
      snap(1, 12.96001, 80.11001, 2),
      snap(2, 12.9610, 80.1105, 54), // a parallel road ~50 m away
    ];
    final route = RouteCleaner.clean(gps, matched);
    expect(route.first, const LatLng(12.96001, 80.11001));
    expect(route.last, const LatLng(12.9610, 80.1100));
  });

  test('an out-and-back spike is removed', () {
    // Driving north; one point juts 80 m east and the next comes back.
    final route = RouteCleaner.removeSpikes(const [
      LatLng(12.9600, 80.1100),
      LatLng(12.9605, 80.1100),
      LatLng(12.9610, 80.1100),
      LatLng(12.9611, 80.1107),
      LatLng(12.9612, 80.1100),
      LatLng(12.9620, 80.1100),
    ]);
    expect(route, isNot(contains(const LatLng(12.9611, 80.1107))));
    expect(route.length, 5);
  });

  test('a real right-angle turn stays', () {
    const turn = [
      LatLng(12.9600, 80.1100),
      LatLng(12.9610, 80.1100),
      LatLng(12.9610, 80.1110),
    ];
    expect(RouteCleaner.removeSpikes(turn), turn);
  });

  test('the server road route keeps its segments apart', () {
    final parts = TripService.parseRoadRoute([
      [
        [12.96, 80.11],
        [12.961, 80.11],
      ],
      [
        [12.962, 80.111],
        ['x', 1],
        [12.963, 80.111],
      ],
      [
        [12.97, 80.12],
      ],
    ]);
    expect(parts, const [
      [LatLng(12.96, 80.11), LatLng(12.961, 80.11)],
      [LatLng(12.962, 80.111), LatLng(12.963, 80.111)],
    ]);
    // Stored as a JSON string by mistake: still read.
    expect(TripService.parseRoadRoute('[[[1,2],[1.001,2]]]'), hasLength(1));
    expect(TripService.parseRoadRoute(null), isEmpty);
  });

  test('a route is split where data is missing, not bridged', () {
    final parts = TripService.splitAtGaps(const [
      LatLng(12.9600, 80.1100),
      LatLng(12.9601, 80.1100),
      LatLng(12.9700, 80.1100), // ~1 km jump
      LatLng(12.9701, 80.1100),
    ]);
    expect(parts.map((p) => p.length), [2, 2]);
  });
}
