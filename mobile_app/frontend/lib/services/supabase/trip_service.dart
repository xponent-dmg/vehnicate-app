import 'dart:convert';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:vehnway/services/route_cleaner.dart';
import 'package:vehnway/services/trip_summary_builder.dart';
import 'package:vehnway/utils/app_logger.dart';

import 'supabase_core_service.dart';

/// One road event detected in a trip (row of `imu_events`).
class TripEvent {
  TripEvent({
    required this.id,
    required this.position,
    required this.start,
    required this.end,
    required this.label,
    required this.h3,
    required this.raw,
    required this.metrics,
    this.speedMps,
  });

  final String id;
  final LatLng position;
  final DateTime? start;
  final DateTime? end;
  final String label;
  final String? h3;

  /// Unnormalised severity, as computed on the dashboard.
  final double? raw;

  /// 0..1 within this trip (set after loading).
  double severity = 0.5;
  final double? speedMps;
  final Map<String, double?> metrics;
}

/// A cell of the shared road-quality grid that this trip passed through.
class TripHexPoint {
  const TripHexPoint(this.position, this.parameter);
  final LatLng position;
  final double parameter;
}

class TripSample {
  const TripSample(this.t, this.values);

  /// Seconds since trip start.
  final double t;
  final List<double> values;
}

class TripData {
  TripData({
    required this.shift,
    required this.route,
    required this.gps,
    required this.events,
    required this.cells,
    required this.cellPoints,
    required this.speed,
    required this.accel,
    required this.gyro,
    List<List<LatLng>>? routeParts,
  }) : routeParts = routeParts ?? [route];

  /// Correction to apply to the session's start/end (see [TripService.load]).
  final Duration shift;
  final List<LatLng> route;

  /// [route] split where nothing is known in between (no GPS for a while,
  /// or the matcher had to start over). Each part is drawn on its own, so a
  /// gap is never bridged by a straight line across the map.
  final List<List<LatLng>> routeParts;

  /// Every usable GPS reading, oldest first.
  final List<GpsFix> gps;
  final List<TripEvent> events;
  final List<String> cells;
  final List<TripHexPoint> cellPoints;

  /// km/h over time.
  final List<TripSample> speed;

  /// m/s² x/y/z over time (downsampled).
  final List<TripSample> accel;

  /// Degrees per second, x/y/z over time (downsampled).
  final List<TripSample> gyro;
}

/// Read-only loaders for one trip, mirroring the web dashboard's
/// `/session-data/{id}` (imu_events, gps_data, imu_data) plus the H3 cells
/// from the `hexagons` table. Nothing here writes.
class TripService {
  static final TripService _instance = TripService._internal();
  factory TripService() => _instance;
  TripService._internal();

  final _core = SupabaseCoreService();

  Future<TripData> load({
    required String sessionId,
    required DateTime start,
    required int vehicleId,
    required DateTime end,
  }) async {
    final first = await Future.wait([
      _events(sessionId),
      _gps(sessionId),
      _matched(sessionId),
      _roadRoute(sessionId),
    ]);
    final events = first[0] as List<TripEvent>;
    final gps = first[1] as List<Map<String, dynamic>>;
    final matched = first[2] as List<Map<String, dynamic>>;
    final roadParts = first[3] as List<List<LatLng>>;
    final roadRoute = [for (final p in roadParts) ...p];

    // Older sessions stored local (IST) time without a zone, newer ones UTC.
    // Check against the GPS / event clocks and correct the trip window.
    var shift = Duration.zero;
    final ref =
        gps.isNotEmpty && gps.first['timestamp_ms'] != null
            ? DateTime.fromMillisecondsSinceEpoch(
              (gps.first['timestamp_ms'] as num).toInt(),
              isUtc: true,
            )
            : events.map((e) => e.start).whereType<DateTime>().firstOrNull;
    if (ref != null) {
      final diff = ref.difference(start).inMinutes;
      if (diff < -300 && diff > -360) {
        shift = const Duration(hours: -5, minutes: -30);
      }
    }
    final tStart = start.add(shift), tEnd = end.add(shift);

    final second = await Future.wait([
      _imu(sessionId, tStart, tEnd),
      _cleanRoute(vehicleId, start, end),
    ]);
    final imu = second[0] as List<Map<String, dynamic>>;
    final clean = second[1] as List<LatLng>;

    // Normalise severity across this trip's events (dashboard: min-max).
    final raws = events.map((e) => e.raw).whereType<double>().toList();
    if (raws.isNotEmpty) {
      final lo = raws.reduce(math.min), hi = raws.reduce(math.max);
      for (final e in events) {
        e.severity =
            e.raw == null ? 0.5 : (hi > lo ? (e.raw! - lo) / (hi - lo) : 0.5);
      }
    }

    // Route: each real GPS fix once, on its road where the server's snap is
    // close to it, else the fix itself (RouteCleaner); then the cleaned route
    // RPC, else the event trail. Deduped to ~10 m.
    // The road path the server's matcher found, when it saved one: it
    // follows every road between fixes, so it is drawn as it is.
    var route =
        roadRoute.length >= 2
            ? roadRoute
            : _dedupe(
              gps.isNotEmpty
                  ? RouteCleaner.clean(gps, matched)
                  : RouteCleaner.cleanPoints(_points(matched)),
            );
    final fromRoads =
        (roadRoute.length >= 2 || matched.isNotEmpty) && route.length >= 2;
    if (route.length < 2) route = clean;
    if (route.length < 2) route = [for (final e in events) e.position];
    final routeParts =
        roadRoute.length >= 2 && identical(route, roadRoute)
            ? roadParts
            : splitAtGaps(route);

    final t0 = tStart.millisecondsSinceEpoch.toDouble();
    double secs(dynamic ms) => ((ms as num).toDouble() - t0) / 1000;

    final speed = <TripSample>[
      for (final g in gps)
        if (g['timestamp_ms'] != null && g['speed'] != null)
          TripSample(secs(g['timestamp_ms']), [
            math.max(0, (g['speed'] as num).toDouble() * 3.6),
          ]),
    ];

    double n(dynamic v) => (v as num?)?.toDouble() ?? 0;
    final accel = <TripSample>[], gyro = <TripSample>[];
    for (final r in imu) {
      if (r['timestamp_ms'] == null) continue;
      final t = secs(r['timestamp_ms']);
      accel.add(
        TripSample(t, [n(r['accel_x']), n(r['accel_y']), n(r['accel_z'])]),
      );
      gyro.add(TripSample(t, [n(r['gyro_x']), n(r['gyro_y']), n(r['gyro_z'])]));
    }

    final cells =
        {
          for (final e in events)
            if (e.h3 != null && e.h3!.isNotEmpty) e.h3!,
        }.toList();
    final cellPoints = await _cellPoints(cells);

    AppLogger.info(
      'Trip $sessionId: ${events.length} events, ${gps.length} gps, '
      '${imu.length} imu, ${cells.length} cells, route ${route.length} '
      '(${fromRoads ? 'matched to roads' : 'raw GPS'})',
    );

    return TripData(
      shift: shift,
      route: route,
      routeParts: routeParts,
      gps: [
        for (final g in gps)
          if (g case {
            'timestamp_ms': final num ms,
            'latitude': final num lat,
            'longitude': final num lon,
            'speed': final num speed,
          } when lat != 0 || lon != 0)
            GpsFix(
              ms.toInt(),
              LatLng(lat.toDouble(), lon.toDouble()),
              math.max(0, speed.toDouble()),
              (g['bearing'] as num?)?.toDouble(),
            ),
      ],
      events: events,
      cells: cells,
      cellPoints: cellPoints,
      speed: _downsample(speed, 400),
      accel: _downsample(accel, 400),
      gyro: _downsample(gyro, 400),
    );
  }

  Future<List<TripEvent>> _events(String sessionId) async {
    try {
      final client = await _core.getAuthenticatedClient();
      final rows = await client
          .from('imu_events')
          .select()
          .eq('session_id', sessionId)
          .order('start_time', ascending: true)
          .limit(2000);
      final out = <TripEvent>[];
      double? f(dynamic v) =>
          v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '');
      for (final ev in rows) {
        final coords = <LatLng>[];
        final path = ev['path'];
        if (path is List) {
          for (final pt in path) {
            if (pt is List && pt.length >= 2) {
              final a = f(pt[0]), b = f(pt[1]);
              if (a != null && b != null) coords.add(LatLng(a, b));
            } else if (pt is Map) {
              final a = f(pt['lat'] ?? pt['latitude']);
              final b = f(pt['lon'] ?? pt['longitude'] ?? pt['lng']);
              if (a != null && b != null) coords.add(LatLng(a, b));
            }
          }
        }
        LatLng? pos;
        if (coords.isNotEmpty) {
          pos = LatLng(
            coords.map((c) => c.latitude).reduce((a, b) => a + b) /
                coords.length,
            coords.map((c) => c.longitude).reduce((a, b) => a + b) /
                coords.length,
          );
        } else {
          final a = f(ev['latitude'] ?? ev['lat']);
          final b = f(ev['longitude'] ?? ev['lon']);
          if (a != null && b != null) pos = LatLng(a, b);
        }
        if (pos == null) continue;
        final dpOg = f(ev['dp_og']), dp = f(ev['dp']);
        final gymax = f(ev['gymax']), stdp = f(ev['stdp']);
        final azRms = f(ev['az_rms']);
        double? raw;
        if (dpOg != null && dp != null && gymax != null && stdp != null) {
          raw =
              ((dpOg + dp) / 2) *
              gymax *
              stdp *
              (1 + math.max(0, azRms ?? 0) / 9.81);
        }
        out.add(
          TripEvent(
            id: ev['imu_events_id']?.toString() ?? '${out.length}',
            position: pos,
            start: DateTime.tryParse(ev['start_time']?.toString() ?? ''),
            end: DateTime.tryParse(ev['end_time']?.toString() ?? ''),
            label: (ev['direction_label'] as String?) ?? 'Road event',
            h3: ev['h3_index'] as String?,
            raw: raw,
            speedMps: f(ev['median_speed_mps']),
            metrics: {
              'Max jerk': gymax,
              'dp': dp,
              'stdp': stdp,
              'az rms': azRms,
            },
          ),
        );
      }
      return out;
    } catch (e, s) {
      AppLogger.error('Trip events load failed', e, s);
      return [];
    }
  }

  /// Pages through a table for one session (PostgREST caps a response at
  /// 1000 rows). [maxRows] keeps very long trips bounded.
  Future<List<Map<String, dynamic>>> _paged(
    String table,
    String columns,
    String sessionId, {
    int maxRows = 20000,
  }) async {
    const page = 1000;
    final out = <Map<String, dynamic>>[];
    try {
      final client = await _core.getAuthenticatedClient();
      for (var from = 0; from < maxRows; from += page) {
        final rows = await client
            .from(table)
            .select(columns)
            .eq('session_id', sessionId)
            .order('timestamp_ms', ascending: true)
            .range(from, from + page - 1);
        out.addAll(List<Map<String, dynamic>>.from(rows));
        if (rows.length < page) break;
      }
    } catch (e) {
      AppLogger.warning('Trip $table not readable: $e');
    }
    return out;
  }

  static List<LatLng> _dedupe(List<LatLng> points) {
    final out = <LatLng>[];
    for (final p in points) {
      if (p.latitude == 0 && p.longitude == 0) continue;
      if (out.isNotEmpty &&
          (out.last.latitude - p.latitude).abs() < 0.0001 &&
          (out.last.longitude - p.longitude).abs() < 0.0001) {
        continue;
      }
      out.add(p);
    }
    return out;
  }

  /// `sessions.matched_route`: the roads the trip followed, as segments of
  /// `[lat, lon]` pairs, written by the server's matcher. Empty when the
  /// column or the value isn't there yet.
  Future<List<List<LatLng>>> _roadRoute(String id) async {
    try {
      final client = await _core.getAuthenticatedClient();
      final row =
          await client
              .from('sessions')
              .select('matched_route')
              .eq('session_id', id)
              .maybeSingle();
      return parseRoadRoute(row?['matched_route']);
    } catch (e) {
      // No such column yet: the server change isn't live.
      return const [];
    }
  }

  /// The segments of a `matched_route` value, each with at least 2 points.
  /// Also takes the value stored as a JSON string by mistake.
  static List<List<LatLng>> parseRoadRoute(dynamic value) {
    if (value is String) {
      try {
        value = jsonDecode(value);
      } catch (_) {
        return const [];
      }
    }
    if (value is! List) return const [];
    final parts = <List<LatLng>>[];
    for (final segment in value) {
      if (segment is! List) continue;
      final line = <LatLng>[];
      for (final p in segment) {
        if (p is List && p.length >= 2 && p[0] is num && p[1] is num) {
          final lat = (p[0] as num).toDouble(), lon = (p[1] as num).toDouble();
          if (lat.abs() <= 90 && lon.abs() <= 180 && (lat != 0 || lon != 0)) {
            line.add(LatLng(lat, lon));
          }
        }
      }
      if (line.length >= 2) parts.add(line);
    }
    return parts;
  }

  /// Splits [points] wherever two neighbours are more than [maxGapM] apart:
  /// a jump that long means missing data, not a road.
  static List<List<LatLng>> splitAtGaps(
    List<LatLng> points, {
    double maxGapM = 250,
  }) {
    const d = Distance();
    final parts = <List<LatLng>>[];
    var cur = <LatLng>[];
    for (final p in points) {
      if (cur.isNotEmpty && d(cur.last, p) > maxGapM) {
        if (cur.length >= 2) parts.add(cur);
        cur = <LatLng>[];
      }
      cur.add(p);
    }
    if (cur.length >= 2) parts.add(cur);
    return parts.isEmpty && points.length >= 2 ? [points] : parts;
  }

  /// The trip's GPS fixes snapped to roads by the server
  /// (`matched_gps_data`). Empty until the server has processed the trip.
  Future<List<Map<String, dynamic>>> _matched(String id) =>
      _paged('matched_gps_data', '*', id);

  /// The snapped positions alone; rows without one are skipped.
  static List<LatLng> _points(List<Map<String, dynamic>> rows) {
    double? pick(Map<String, dynamic> r, List<String> keys) {
      for (final k in keys) {
        if (r[k] case final num v) return v.toDouble();
      }
      return null;
    }

    return [
      for (final r in rows)
        if (pick(r, const ['matched_lat', 'matched_latitude', 'latitude'])
            case final lat?)
          if (pick(r, const [
                'matched_lon',
                'matched_lng',
                'matched_longitude',
                'longitude',
              ])
              case final lon?)
            LatLng(lat, lon),
    ];
  }

  Future<List<Map<String, dynamic>>> _gps(String id) =>
      _paged('gps_data', 'timestamp_ms,latitude,longitude,speed,bearing', id);

  /// IMU is logged at ~50 Hz, far too much to pull for a long trip. Take
  /// short slices spread evenly across the trip instead, so the chart covers
  /// the whole drive.
  Future<List<Map<String, dynamic>>> _imu(
    String id,
    DateTime start,
    DateTime end,
  ) async {
    const slices = 60, perSlice = 25;
    final t0 = start.millisecondsSinceEpoch;
    final span = math.max(1, end.millisecondsSinceEpoch - t0);
    try {
      final client = await _core.getAuthenticatedClient();
      final parts = await Future.wait([
        for (var k = 0; k < slices; k++)
          client
              .from('imu_data')
              .select(
                'timestamp_ms,accel_x,accel_y,accel_z,gyro_x,gyro_y,gyro_z',
              )
              .eq('session_id', id)
              .gte('timestamp_ms', t0 + (span * k) ~/ slices)
              .order('timestamp_ms', ascending: true)
              .limit(perSlice),
      ]);
      final seen = <int>{};
      final out = <Map<String, dynamic>>[];
      for (final rows in parts) {
        for (final r in rows) {
          final ts = (r['timestamp_ms'] as num?)?.toInt();
          if (ts == null || !seen.add(ts)) continue;
          out.add(r);
        }
      }
      out.sort(
        (a, b) =>
            (a['timestamp_ms'] as num).compareTo(b['timestamp_ms'] as num),
      );
      return out;
    } catch (e) {
      AppLogger.warning('Trip imu_data not readable: $e');
      return [];
    }
  }

  Future<List<LatLng>> _cleanRoute(
    int vehicleId,
    DateTime s,
    DateTime e,
  ) async {
    try {
      final client = await _core.getAuthenticatedClient();
      final res = await client.rpc(
        'get_clean_route',
        params: {
          'vehicle_id_input': vehicleId,
          'start_time_input': s.toIso8601String(),
          'end_time_input': e.toIso8601String(),
        },
      );
      return [
        for (final r in List<Map<String, dynamic>>.from(res))
          if (r['latitude'] != null && r['longitude'] != null)
            LatLng(
              (r['latitude'] as num).toDouble(),
              (r['longitude'] as num).toDouble(),
            ),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<List<TripHexPoint>> _cellPoints(List<String> cells) async {
    if (cells.isEmpty) return [];
    try {
      final client = await _core.getAuthenticatedClient();
      final out = <TripHexPoint>[];
      for (var i = 0; i < cells.length; i += 150) {
        final chunk = cells.sublist(i, math.min(i + 150, cells.length));
        final rows = await client
            .from('hexagons')
            .select('lat,lon,parameter')
            .inFilter('h3_index', chunk);
        for (final r in rows) {
          final lat = (r['lat'] as num?)?.toDouble();
          final lon = (r['lon'] as num?)?.toDouble();
          if (lat == null || lon == null) continue;
          out.add(
            TripHexPoint(
              LatLng(lat, lon),
              (r['parameter'] as num?)?.toDouble() ?? 0,
            ),
          );
        }
      }
      return out;
    } catch (e) {
      AppLogger.warning('Trip hexagons not readable: $e');
      return [];
    }
  }

  /// Largest-triangle-three-buckets on the first series value, as the
  /// dashboard does for its IMU charts.
  static List<TripSample> _downsample(List<TripSample> data, int target) {
    if (data.length <= target) return data;
    final out = <TripSample>[data.first];
    final bucket = (data.length - 2) / (target - 2);
    var a = 0;
    for (var i = 0; i < target - 2; i++) {
      final s = (i * bucket).floor() + 1;
      final e = math.min(((i + 1) * bucket).floor() + 1, data.length - 1);
      final ns = e, ne = math.min(((i + 2) * bucket).floor() + 1, data.length);
      var ax = 0.0, ay = 0.0;
      final cnt = math.max(1, ne - ns);
      for (var j = ns; j < ne; j++) {
        ax += data[j].t;
        ay += data[j].values.first;
      }
      ax /= cnt;
      ay /= cnt;
      var best = -1.0, bi = s;
      for (var j = s; j < e; j++) {
        final area =
            ((data[a].t - ax) * (data[j].values.first - data[a].values.first) -
                    (data[a].t - data[j].t) * (ay - data[a].values.first))
                .abs();
        if (area > best) {
          best = area;
          bi = j;
        }
      }
      out.add(data[bi]);
      a = bi;
    }
    out.add(data.last);
    return out;
  }
}

/// Dashboard's severity ramp: green → orange → red.
int severityArgb(double p) {
  p = p.clamp(0, 1);
  int r, g;
  if (p < 0.3) {
    final x = math.pow(p / 0.3, 2);
    r = 0;
    g = (120 + 135 * x).round();
  } else if (p < 0.5) {
    final x = math.pow((p - 0.3) / 0.2, 2);
    r = 255;
    g = (140 - 90 * x).round();
  } else {
    final x = math.pow((p - 0.5) / 0.5, 2);
    r = 255;
    g = (50 * (1 - x)).round();
  }
  return 0xFF000000 | (r << 16) | (g << 8);
}
