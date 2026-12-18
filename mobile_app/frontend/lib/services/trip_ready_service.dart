import 'dart:async';
import 'dart:convert';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vehnway/core/constants/app_config.dart';
import 'package:vehnway/services/supabase/supabase_core_service.dart';
import 'package:vehnway/utils/app_logger.dart';
import 'package:workmanager/workmanager.dart';

/// Tells the driver when the server has finished processing a trip.
///
/// Ended trips wait in a short list on the phone. The list is checked when the
/// app opens or comes back, and every 15 minutes in the background while it is
/// not empty. No server change is needed: it reads the trip's own row.
class TripReadyService {
  static const _prefsKey = 'trips_waiting_for_processing';
  static const _task = 'vehnway_trip_ready_check';
  static const _channelKey = 'vehnway_trip_ready';
  static const _giveUpAfter = Duration(days: 3);

  static bool _checking = false;

  /// Registers the background check. Call once at startup.
  static Future<void> initialize() async {
    try {
      await Workmanager().initialize(tripReadyCallback);
    } catch (e, st) {
      AppLogger.error('Trip ready checks not available', e, st);
    }
  }

  /// Remembers an ended trip, so the driver hears when it is ready.
  static Future<void> watch(String sessionId, DateTime endedAt) async {
    if (sessionId.isEmpty) return;
    final waiting = await _load();
    waiting[sessionId] = endedAt.toUtc();
    await _save(waiting);
    await _schedule();
  }

  /// Looks up the waiting trips and notifies for each one that is ready.
  static Future<void> check() async {
    if (_checking) return;
    _checking = true;
    try {
      final waiting = await _load();
      if (waiting.isEmpty) {
        await _cancel();
        return;
      }
      final now = DateTime.now().toUtc();
      waiting.removeWhere((_, end) => now.difference(end) > _giveUpAfter);
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && waiting.isNotEmpty) {
        final client = await SupabaseCoreService().getAuthenticatedClient();
        final rows = await client
            .from(AppConfig.tableSessions)
            .select(
              'session_id, start_time, distance, aliv_processed, cv_processed',
            )
            .eq('user_id', uid)
            .inFilter('session_id', waiting.keys.toList())
            .timeout(const Duration(seconds: 20));
        for (final row in List<Map<String, dynamic>>.from(rows)) {
          if (!isProcessed(row)) continue;
          await _notify(row);
          waiting.remove(row['session_id']);
        }
      }
      await _save(waiting);
      if (waiting.isEmpty) await _cancel();
    } catch (e, st) {
      AppLogger.error('Could not check processed trips', e, st);
    } finally {
      _checking = false;
    }
  }

  /// A trip is ready once either server step has marked it processed.
  static bool isProcessed(Map<String, dynamic> row) =>
      row['aliv_processed'] == true || row['cv_processed'] == true;

  /// The notification text for a ready trip.
  static ({String title, String body}) message(
    Map<String, dynamic> row, {
    DateTime? now,
  }) {
    final km = (row['distance'] as num?)?.toDouble() ?? 0;
    final start = DateTime.tryParse('${row['start_time']}')?.toLocal();
    final today = (now ?? DateTime.now()).toLocal();
    String? when;
    if (start != null) {
      final sameDay =
          start.year == today.year &&
          start.month == today.month &&
          start.day == today.day;
      when =
          sameDay
              ? DateFormat('h:mm a').format(start)
              : DateFormat('d MMM, h:mm a').format(start);
    }
    final what = [
      if (km > 0) '${km.toStringAsFixed(1)} km',
      'drive',
      if (when != null) 'from $when',
    ].join(' ');
    return (
      title: 'Your drive is ready',
      body:
          'Your $what has been checked. Tap to see your score and road '
          'events.',
    );
  }

  static Future<void> _notify(Map<String, dynamic> row) async {
    final text = message(row);
    final notifications = AwesomeNotifications();
    await notifications.setChannel(
      NotificationChannel(
        channelKey: _channelKey,
        channelName: 'Drive ready',
        channelDescription: 'Tells you when a drive has been processed.',
        importance: NotificationImportance.High,
        defaultColor: const Color(0xFF2A9DB7), // app teal
      ),
    );
    await notifications.createNotification(
      content: NotificationContent(
        // One notification per trip, so two ready trips both show.
        id: ('${row['session_id']}'.hashCode & 0x3fffffff) | 0x10000,
        channelKey: _channelKey,
        title: text.title,
        body: text.body,
        notificationLayout: NotificationLayout.BigText,
      ),
    );
  }

  static Future<void> _schedule() async {
    try {
      await Workmanager().registerPeriodicTask(
        _task,
        _task,
        frequency: const Duration(minutes: 15),
        initialDelay: const Duration(minutes: 5),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } catch (e, st) {
      AppLogger.error('Could not schedule trip ready check', e, st);
    }
  }

  static Future<void> _cancel() async {
    try {
      await Workmanager().cancelByUniqueName(_task);
    } catch (_) {}
  }

  static Future<Map<String, DateTime>> _load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // the background task may have changed it
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as Map<String, dynamic>).map(
        (id, end) => MapEntry(id, DateTime.parse(end as String).toUtc()),
      );
    } catch (_) {
      return {};
    }
  }

  static Future<void> _save(Map<String, DateTime> waiting) async {
    final prefs = await SharedPreferences.getInstance();
    if (waiting.isEmpty) {
      await prefs.remove(_prefsKey);
    } else {
      await prefs.setString(
        _prefsKey,
        jsonEncode(waiting.map((k, v) => MapEntry(k, v.toIso8601String()))),
      );
    }
  }
}

/// Runs the check in the background, with the app closed.
@pragma('vm:entry-point')
void tripReadyCallback() {
  Workmanager().executeTask((task, _) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      await AwesomeNotifications().initialize(null, []);
      const environment = String.fromEnvironment(
        'ENVIRONMENT',
        defaultValue: 'prod',
      );
      await dotenv.load(fileName: '.env.$environment');
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: FirebaseOptions(
            apiKey: dotenv.get('FIREBASE_API_KEY'),
            appId: dotenv.get('FIREBASE_APP_ID'),
            messagingSenderId: dotenv.get('FIREBASE_MESSAGING_SENDER_ID'),
            projectId: dotenv.get('FIREBASE_PROJECT_ID'),
          ),
        );
      }
      // Firebase brings back the signed-in user on its own; give it a moment.
      if (FirebaseAuth.instance.currentUser == null) {
        await FirebaseAuth.instance
            .authStateChanges()
            .firstWhere((u) => u != null)
            .timeout(const Duration(seconds: 10), onTimeout: () => null);
      }
      await TripReadyService.check();
    } catch (e, st) {
      AppLogger.error('Background trip ready check failed', e, st);
    }
    return true; // a failed check simply runs again next time
  });
}
