import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'package:uuid/uuid.dart';
import 'package:vehnway/core/constants/app_config.dart';
import 'package:vehnway/services/foreground_collection_service.dart';
import 'package:vehnway/services/pip_service.dart';
import 'package:vehnway/services/sensor_service.dart';
import 'package:vehnway/services/trip_alerts.dart';
import 'package:vehnway/services/trip_ready_service.dart';
import 'package:vehnway/services/trip_end_store.dart';
import 'package:vehnway/services/trip_watch.dart';
import 'package:vehnway/utils/app_logger.dart';

/// Owns the running trip. It outlives the drive screen, so leaving the screen
/// and coming back never loses track of which trip is recording.
class ImuCollectionController extends ChangeNotifier
    with WidgetsBindingObserver {
  ImuCollectionController() {
    FlutterForegroundTask.addTaskDataCallback(_onForegroundTaskData);
    WidgetsBinding.instance.addObserver(this);
    PipService.ensureListening();
    PipService.onEndTrip = () => unawaited(stop());
    try {
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
        if (user != null) {
          unawaited(saveMissingEnds());
          unawaited(TripReadyService.check());
        }
      });
    } catch (e, st) {
      AppLogger.error('Trip controller could not watch sign-in', e, st);
    }
  }

  final SensorService _sensorService = SensorService();
  final TripEndStore _ends = TripEndStore();

  StreamSubscription<User?>? _authSub;
  StreamSubscription<dynamic>? _gpsSub;
  Timer? _watchTimer;
  TripWatch? _watch;

  bool _isCollecting = false;
  bool _isStarting = false;
  bool _isStopping = false;
  bool _savingEnds = false;
  int _processedCount = 0;
  int _uploadedCount = 0;
  DateTime _lastCountNotify = DateTime.fromMillisecondsSinceEpoch(0);
  String _sessionId = '';
  String _userId = '';

  bool get isCollecting => _isCollecting;
  bool get isStopping => _isStopping;
  int get processedCount => _processedCount;
  int get uploadedCount => _uploadedCount;

  /// When the running trip started, or null.
  DateTime? get startedAt => _watch?.startedAt;

  /// Latest GPS speed in km/h, or null before the first fix.
  double? get speedKmh => _speedKmh;

  /// Distance driven so far, from the GPS fixes.
  double get distanceKm => _distanceM / 1000;

  /// Length and distance of the trip that just ended, for the floating
  /// window's "Trip saved".
  ({Duration time, double km})? get lastTrip => _lastTrip;
  ({Duration time, double km})? _lastTrip;

  double? _speedKmh;
  double _distanceM = 0;
  ({DateTime at, double lat, double lon})? _lastFix;
  DateTime _lastGpsNotify = DateTime.fromMillisecondsSinceEpoch(0);
  String get sessionId => _sessionId;

  SupabaseClient get _supabase => Supabase.instance.client;

  /// Starts a trip. Throws if it can't be started.
  Future<void> start({
    required String vehicleId,
    required bool useCamera,
  }) async {
    if (_isCollecting || _isStarting || _isStopping) return;
    _isStarting = true;
    var foregroundStarted = false;
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('User not logged in');

      // The trip records without it, but then nothing shows that it's running.
      await ForegroundCollectionService.ensureNotificationPermission();

      // Before the session row, so a failure here leaves no open trip behind.
      foregroundStarted = await ForegroundCollectionService.start();
      if (!foregroundStarted) {
        throw Exception('Unable to keep recording in the background');
      }

      final startedAt = DateTime.now().toUtc();
      final sessionId = const Uuid().v4();
      _userId = user.uid;
      _sessionId = sessionId;

      // Stored first: if the insert reaches the server but the app dies before
      // hearing back, the trip can still be closed.
      await _ends.put(sessionId, _userId, startedAt);
      await _supabase.from(AppConfig.tableSessions).insert({
        'session_id': sessionId,
        'user_id': user.uid,
        'vehicle_id': vehicleId,
        'start_time': startedAt.toIso8601String(),
        'status': 'active',
        'distance': 0.0,
        'imu_only': !useCamera,
      });

      _processedCount = 0;
      _uploadedCount = 0;
      _speedKmh = null;
      _distanceM = 0;
      _lastFix = null;
      _watch = TripWatch(startedAt);
      _gpsSub = _sensorService.sensorStream.listen(_onSensor, onError: (_) {});
      await _sensorService.start(
        sessionId: sessionId,
        onDataCountUpdate: _onCounts,
      );
      _watchTimer = Timer.periodic(
        const Duration(seconds: 20),
        (_) => _checkTrip(),
      );
      _isCollecting = true;
      // Camera trips can't record in the background, so no floating window.
      if (!useCamera) unawaited(PipService.setTripActive(true));
    } catch (_) {
      if (foregroundStarted) await ForegroundCollectionService.stop();
      _reset();
      rethrow;
    } finally {
      _isStarting = false;
      notifyListeners();
    }
  }

  /// Ends the trip. If the end time can't be saved now it is kept on the phone
  /// and sent later; returns whether it was saved.
  Future<bool> stop() async {
    if (!_isCollecting || _isStopping) return true;
    _isStopping = true;
    notifyListeners();

    final sessionId = _sessionId;
    final now = DateTime.now().toUtc();
    final end = _watch?.endTime(now) ?? now;
    var saved = false;
    _watchTimer?.cancel();
    unawaited(PipService.setTripActive(false));
    final started = _watch?.startedAt;
    _lastTrip = (
      time: started == null ? Duration.zero : now.difference(started),
      km: distanceKm,
    );
    try {
      await _ends.put(sessionId, _userId, end);
      // Tell the driver when the server has processed this trip.
      unawaited(TripReadyService.watch(sessionId, end));
      // Offline, the last upload can hang; it must not hold up the ending.
      await _sensorService.stop().timeout(
        const Duration(seconds: 30),
        onTimeout: () {},
      );
      saved = await _saveEnd(sessionId, _userId, end);
    } catch (e, st) {
      AppLogger.error('Failed to end trip cleanly', e, st);
    } finally {
      await ForegroundCollectionService.stop();
      await TripAlerts.clear();
      _reset();
      _isCollecting = false;
      _isStopping = false;
      notifyListeners();
    }
    return saved;
  }

  /// Closes trips from this phone whose end time never reached the server.
  Future<void> saveMissingEnds() async {
    if (_savingEnds) return;
    _savingEnds = true;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      for (final MapEntry(key: id, value: trip)
          in (await _ends.load()).entries) {
        if (id == _sessionId || trip.userId != uid) continue;
        await _saveEnd(id, uid, trip.end);
      }
    } catch (e, st) {
      AppLogger.error('Could not save missing trip ends', e, st);
    } finally {
      _savingEnds = false;
    }
  }

  Future<bool> _saveEnd(String sessionId, String userId, DateTime end) async {
    try {
      await _supabase
          .from(AppConfig.tableSessions)
          .update({
            'end_time': end.toUtc().toIso8601String(),
            'status': 'completed',
          })
          .eq('session_id', sessionId)
          .eq('user_id', userId)
          .isFilter('end_time', null)
          .timeout(const Duration(seconds: 20));
      await _ends.remove(sessionId);
      return true;
    } catch (e, st) {
      AppLogger.error('Trip end not saved yet, will retry', e, st);
      return false;
    }
  }

  void _onSensor(dynamic event) {
    if (event is! Map || event['type'] != 'gps') return;
    final at = DateTime.fromMillisecondsSinceEpoch(
      event['timestamp'] as int,
      isUtc: true,
    );
    final lat = (event['latitude'] as num).toDouble();
    final lon = (event['longitude'] as num).toDouble();
    _watch?.addFix(at, lat, lon);

    final speed = (event['speed'] as num?)?.toDouble();
    if (speed != null && speed >= 0) _speedKmh = speed * 3.6;
    final last = _lastFix;
    if (last != null) {
      final metres = _metres(last.lat, last.lon, lat, lon);
      final seconds = at.difference(last.at).inMilliseconds / 1000;
      // Skips jumps no car could make (a bad first reading, a GPS glitch).
      if (seconds > 0 && metres / seconds < 70) _distanceM += metres;
    }
    _lastFix = (at: at, lat: lat, lon: lon);

    final now = DateTime.now();
    if (now.difference(_lastGpsNotify) >= const Duration(seconds: 1)) {
      _lastGpsNotify = now;
      notifyListeners();
    }
  }

  static double _metres(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLon = rad(lon2 - lon1);
    final h =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.pow(math.sin(dLon / 2), 2);
    return 2 * r * math.asin(math.sqrt(h.toDouble()));
  }

  Future<void> _checkTrip() async {
    final watch = _watch;
    if (watch == null || !_isCollecting || _isStopping) return;
    final now = DateTime.now().toUtc();
    final action = watch.check(now);
    if (action == TripWatchAction.end) {
      final parked = watch.hasLocation;
      await stop();
      await TripAlerts.ended(parked: parked);
      return;
    }
    // If the app is killed, this is the end time the trip will get.
    await _ends.put(_sessionId, _userId, watch.endTime(now));
    if (action == TripWatchAction.remindStill) await TripAlerts.still();
    if (action == TripWatchAction.remindLong) {
      await TripAlerts.long(now.difference(watch.startedAt).inHours);
    }
  }

  // Readings arrive 50 times a second; the screens don't need that.
  void _onCounts(int processed, int uploaded) {
    final uploadedChanged = uploaded != _uploadedCount;
    _processedCount = processed;
    _uploadedCount = uploaded;
    final now = DateTime.now();
    if (!uploadedChanged &&
        now.difference(_lastCountNotify) < const Duration(milliseconds: 500)) {
      return;
    }
    _lastCountNotify = now;
    notifyListeners();
  }

  void _reset() {
    _watchTimer?.cancel();
    _watchTimer = null;
    unawaited(_gpsSub?.cancel());
    _gpsSub = null;
    _watch = null;
    _speedKmh = null;
    _distanceM = 0;
    _lastFix = null;
    _sessionId = '';
    _userId = '';
  }

  void _onForegroundTaskData(Object data) {
    if (data == ForegroundCollectionService.stopActionId) {
      unawaited(stop());
    } else if (data == ForegroundCollectionService.restoreActionId &&
        _isCollecting) {
      unawaited(ForegroundCollectionService.restoreNotification());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(saveMissingEnds());
      unawaited(TripReadyService.check());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FlutterForegroundTask.removeTaskDataCallback(_onForegroundTaskData);
    unawaited(_authSub?.cancel());
    _reset();
    _sensorService.dispose();
    super.dispose();
  }
}
