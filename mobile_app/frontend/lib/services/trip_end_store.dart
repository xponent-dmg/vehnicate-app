import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// End times on this phone that the server doesn't have yet.
///
/// The running trip is kept here too and refreshed as it goes, so it can still
/// be closed if the app is killed or the phone is offline when it ends.
class TripEndStore {
  static const _key = 'unsaved_trip_ends';

  Future<Map<String, ({String userId, DateTime end})>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as Map<String, dynamic>).map(
        (id, v) => MapEntry(id, (
          userId: v['user_id'] as String,
          end: DateTime.parse(v['end'] as String),
        )),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> put(String sessionId, String userId, DateTime end) async {
    final all = await load();
    all[sessionId] = (userId: userId, end: end);
    await _save(all);
  }

  Future<void> remove(String sessionId) async {
    final all = await load();
    if (all.remove(sessionId) != null) await _save(all);
  }

  Future<void> _save(Map<String, ({String userId, DateTime end})> all) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(
        all.map(
          (id, v) => MapEntry(id, {
            'user_id': v.userId,
            'end': v.end.toUtc().toIso8601String(),
          }),
        ),
      ),
    );
  }
}
