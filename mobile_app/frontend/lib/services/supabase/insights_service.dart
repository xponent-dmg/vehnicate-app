import 'package:vehnway/core/constants/app_config.dart';
import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/utils/app_logger.dart';

import 'supabase_core_service.dart';

/// A cell of the public road-quality map (Supabase `hexagons`, H3 res 9).
class RoadCell {
  const RoadCell({
    required this.lat,
    required this.lon,
    required this.intensity,
    required this.confidence,
    required this.passes,
    this.lastConfirmed,
  });

  final double lat;
  final double lon;

  /// 0 (smooth) … ~1 (very bumpy).
  final double intensity;
  final double confidence;
  final int passes;
  final DateTime? lastConfirmed;

  factory RoadCell.fromJson(Map<String, dynamic> j) => RoadCell(
    lat: (j['lat'] as num).toDouble(),
    lon: (j['lon'] as num).toDouble(),
    intensity: (j['parameter'] as num?)?.toDouble() ?? 0,
    confidence: (j['confidence'] as num?)?.toDouble() ?? 0,
    passes: (j['pass_count'] as num?)?.toInt() ?? 0,
    lastConfirmed: DateTime.tryParse(j['last_confirmed_at'] as String? ?? ''),
  );
}

class LeaderboardEntry {
  const LeaderboardEntry({
    required this.rank,
    required this.name,
    required this.region,
    required this.value,
  });

  final int rank;
  final String name;
  final String region;
  final double value;

  factory LeaderboardEntry.fromJson(Map<String, dynamic> j) => LeaderboardEntry(
    rank: (j['rank'] as num?)?.toInt() ?? 0,
    name: j['display_name'] as String? ?? 'Driver',
    region: [
      j['region'],
      j['region_state'],
    ].whereType<String>().where((s) => s.isNotEmpty).join(', '),
    value: (j['value'] as num?)?.toDouble() ?? 0,
  );
}

/// Read-only queries behind the Insights section. Nothing here writes.
class InsightsService {
  static final InsightsService _instance = InsightsService._internal();
  factory InsightsService() => _instance;
  InsightsService._internal();

  final _core = SupabaseCoreService();

  /// Every trip of the signed-in user's vehicles, newest first.
  Future<List<Drive>> tripsForVehicles(List<int> vehicleIds) async {
    if (vehicleIds.isEmpty) return [];
    try {
      final client = await _core.getAuthenticatedClient();
      final rows = await client
          .from(AppConfig.tableSessions)
          .select()
          .inFilter('vehicle_id', vehicleIds)
          .order('start_time', ascending: false);
      return [
        for (final r in List<Map<String, dynamic>>.from(rows))
          Drive.fromJson(r),
      ];
    } catch (e, s) {
      AppLogger.error('Insights: trips fetch failed', e, s);
      return [];
    }
  }

  /// Road cells inside a bounding box (server returns at most 1000).
  Future<List<RoadCell>> roadCells({
    required double south,
    required double west,
    required double north,
    required double east,
  }) async {
    try {
      final client = await _core.getAuthenticatedClient();
      final rows = await client
          .from('hexagons')
          .select(
            'lat, lon, parameter, confidence, pass_count, last_confirmed_at',
          )
          .gte('lat', south)
          .lte('lat', north)
          .gte('lon', west)
          .lte('lon', east)
          .limit(1000);
      return [
        for (final r in List<Map<String, dynamic>>.from(rows))
          if (r['lat'] != null && r['lon'] != null) RoadCell.fromJson(r),
      ];
    } catch (e, s) {
      AppLogger.error('Insights: road cells fetch failed', e, s);
      return [];
    }
  }

  Future<List<String>> leaderboardRegions() async {
    try {
      final client = await _core.getAuthenticatedClient();
      final rows = await client.rpc('public_leaderboard_regions');
      return [
        for (final r in List<Map<String, dynamic>>.from(rows))
          if (r['region'] is String && (r['region'] as String).isNotEmpty)
            r['region'] as String,
      ];
    } catch (e, s) {
      AppLogger.error('Insights: regions fetch failed', e, s);
      return [];
    }
  }

  /// [metric]: distance | frozen_ellar | liquid_ellar | trip_time.
  Future<List<LeaderboardEntry>> leaderboard({
    required String metric,
    String? region,
  }) async {
    final client = await _core.getAuthenticatedClient();
    final rows = await client.rpc(
      'get_public_leaderboard',
      params: {
        'p_metric': metric,
        'p_scope': region == null ? 'global' : 'regional',
        'p_region': region,
      },
    );
    return [
      for (final r in List<Map<String, dynamic>>.from(rows).take(10))
        LeaderboardEntry.fromJson(r),
    ];
  }
}
