import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:vehnway/services/supabase/supabase_core_service.dart';
import 'package:vehnway/utils/app_logger.dart';

enum RoadHazardSeverity {
  low('Low', Color(0xFF2E7D32)),
  moderate('Moderate', Color(0xFFEF6C00)),
  high('High', Color(0xFFC62828));

  const RoadHazardSeverity(this.label, this.color);

  final String label;
  final Color color;
}

class RoadHazard {
  const RoadHazard({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.parameter,
    required this.severity,
    required this.alertEligible,
    this.categoryLabel = 'Road defect',
  });

  final String id;
  final double latitude;
  final double longitude;
  final double parameter;
  final RoadHazardSeverity severity;
  final bool alertEligible;
  final String categoryLabel;
}

/// Fetches confirmed road defects from the `hexagons` Supabase table.
class HexagonDefectService {
  HexagonDefectService({SupabaseCoreService? coreService})
    : _core = coreService ?? SupabaseCoreService();

  final SupabaseCoreService _core;
  final Distance _distance = const Distance();

  Future<List<RoadHazard>> getNearbyHexagonDefects({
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
      final results = <RoadHazard>[];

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

        final maxJerk = jerkValues.isEmpty ? 0.0 : jerkValues.reduce(math.max);
        final alertEligible = maxJerk >= 0.1;
        final parameter = (row['parameter'] as num?)?.toDouble() ?? 0.0;

        final severity =
            maxJerk >= 0.3
                ? RoadHazardSeverity.high
                : maxJerk >= 0.15
                ? RoadHazardSeverity.moderate
                : RoadHazardSeverity.low;

        results.add(
          RoadHazard(
            id: 'hex_$id',
            latitude: lat,
            longitude: lon,
            parameter: parameter,
            severity: severity,
            alertEligible: alertEligible,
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
