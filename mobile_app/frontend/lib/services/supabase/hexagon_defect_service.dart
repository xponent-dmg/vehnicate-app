import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:vehnway/models/road_report_model.dart';
import 'package:vehnway/services/supabase/supabase_core_service.dart';
import 'package:vehnway/utils/app_logger.dart';

class HexagonDefect {
  const HexagonDefect({
    required this.report,
    required this.alertEligible,
    required this.parameter,
  });

  final RoadReport report;
  final bool alertEligible;
  final double parameter;
}

/// Fetches confirmed road defects from the web map's `hexagons` Supabase table.
class HexagonDefectService {
  HexagonDefectService({SupabaseCoreService? coreService})
    : _core = coreService ?? SupabaseCoreService();

  final SupabaseCoreService _core;
  final Distance _distance = const Distance();

  Future<List<HexagonDefect>> getNearbyHexagonDefects({
    required double latitude,
    required double longitude,
    double radiusMeters = 2000.0,
  }) async {
    try {
      final client = await _core.getAuthenticatedClient();

      final latDelta = radiusMeters / 111320.0;
      final cosLat = math.cos(latitude * math.pi / 180.0).abs().clamp(0.1, 1.0);
      final lonDelta = radiusMeters / (111320.0 * cosLat);

      final response = await client
          .from('hexagons')
          .select(
            'id, h3_index, lat, lon, confirmed, jerk_values, parameter, rd_trip_ids',
          )
          .eq('confirmed', true)
          .gte('lat', latitude - latDelta)
          .lte('lat', latitude + latDelta)
          .gte('lon', longitude - lonDelta)
          .lte('lon', longitude + lonDelta)
          .limit(1000);

      final center = LatLng(latitude, longitude);
      final results = <HexagonDefect>[];
      final now = DateTime.now().toUtc();

      for (final raw in response as List) {
        final row = Map<String, dynamic>.from(raw as Map);
        if (row['confirmed'] != true) continue;

        final tripIds = row['rd_trip_ids'];
        if (tripIds is! List || tripIds.length <= 2) continue;

        final lat = (row['lat'] as num?)?.toDouble();
        final lon = (row['lon'] as num?)?.toDouble();
        if (lat == null ||
            lon == null ||
            !lat.isFinite ||
            !lon.isFinite ||
            lat < -90 ||
            lat > 90 ||
            lon < -180 ||
            lon > 180) {
          continue;
        }

        final meters = _distance.as(
          LengthUnit.Meter,
          center,
          LatLng(lat, lon),
        );
        if (meters > radiusMeters) continue;

        final id = row['id']?.toString() ?? '';
        if (id.isEmpty) continue;

        final rawJerks = row['jerk_values'];
        final jerkValues = <double>[];
        if (rawJerks is List) {
          for (final item in rawJerks) {
            final v = (item as num?)?.toDouble();
            if (v != null && v.isFinite) jerkValues.add(v);
          }
        }

        final maxJerk =
            jerkValues.isEmpty ? 0.0 : jerkValues.reduce(math.max);
        final alertEligible = maxJerk >= 0.1;
        final parameter = (row['parameter'] as num?)?.toDouble() ?? 0.0;

        final severity =
            maxJerk >= 0.3
                ? RoadReportSeverity.high
                : maxJerk >= 0.15
                ? RoadReportSeverity.moderate
                : RoadReportSeverity.low;

        results.add(
          HexagonDefect(
            alertEligible: alertEligible,
            parameter: parameter,
            report: RoadReport(
              id: 'hex_$id',
              userId: 'hexagons',
              category: RoadReportCategory.pothole,
              latitude: lat,
              longitude: lon,
              severity: severity,
              description: 'Road defect (parameter: ${parameter.toStringAsFixed(2)})',
              status: RoadReportStatus.confirmed,
              createdAt: now,
              updatedAt: now,
              distanceMeters: meters,
            ),
          ),
        );
      }

      AppLogger.info(
        'Loaded ${results.length} confirmed hexagon defects within ${radiusMeters.round()}m',
      );
      return results;
    } catch (e, stack) {
      AppLogger.warning('Could not load hexagon defects', e, stack);
      return const [];
    }
  }
}
