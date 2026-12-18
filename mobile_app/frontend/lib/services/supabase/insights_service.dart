import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/utils/app_logger.dart';

import 'supabase_core_service.dart';
import 'supabase_drive_service.dart';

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

  /// Every trip the signed-in user recorded (by Firebase uid), newest first.
  Future<List<Drive>> tripsForUser() async {
    final rows = await SupabaseDriveService().fetchUserDrives();
    return Drive.listFromJson(rows);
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
