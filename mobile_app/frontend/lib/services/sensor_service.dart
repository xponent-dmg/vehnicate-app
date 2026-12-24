import 'dart:async';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vehnway/core/constants/app_config.dart';
import 'package:vehnway/utils/app_logger.dart';
import '../models/sensor_data.dart';
import '../Widgets/custom_snackbar.dart';

class SensorService {
  static final SensorService _instance = SensorService._internal();

  factory SensorService() => _instance;

  SensorService._internal({SupabaseClient? supabaseClient})
    : _supabase = supabaseClient ?? Supabase.instance.client;

  static const EventChannel _eventChannel = EventChannel('vehnway/sensors');
  final SupabaseClient _supabase;

  StreamSubscription? _subscription;
  final StreamController<dynamic> _controller =
      StreamController<dynamic>.broadcast();

  // --- Robust Buffer Management ---
  final List<Map<String, dynamic>> _imuBuffer = [];
  final List<Map<String, dynamic>> _gpsBuffer = [];
  // Room for ~10 minutes of IMU (50 a second) without a connection. The
  // newest readings are kept when it is full.
  final int _maxBufferSize = 30000;

  /// Rows per insert. One huge insert after a long time offline would time
  /// out every retry, and nothing would ever be sent again.
  static const _chunk = 1000;

  /// A request that never answers (network switch, dead connection) must not
  /// hold the upload lock for the rest of the trip.
  static const _requestTimeout = Duration(seconds: 30);
  bool _isUploading = false; // The "Lock"

  Timer? _uploadTimer;
  int _processedCount = 0;
  int _uploadedCount = 0;
  bool _isCollecting = false;
  String? _sessionId;

  bool get isCollecting => _isCollecting;
  int get processedCount => _processedCount;
  int get uploadedCount => _uploadedCount;
  Stream<dynamic> get sensorStream => _controller.stream;
  Function(int processed, int uploaded)? onDataCountUpdate;

  void setDataCountCallback(Function(int processed, int uploaded)? callback) {
    onDataCountUpdate = callback;
    callback?.call(_processedCount, _uploadedCount);
  }

  Future<void> start({
    BuildContext? context,
    required String sessionId,
    Function(int processed, int uploaded)? onDataCountUpdate,
  }) async {
    if (_isCollecting) {
      setDataCountCallback(onDataCountUpdate);
      return;
    }

    _sessionId = sessionId;
    _isCollecting = true;
    _processedCount = 0; // Reset counters on new session
    _uploadedCount = 0;
    this.onDataCountUpdate = onDataCountUpdate;

    _subscription = _eventChannel.receiveBroadcastStream().listen((
      dynamic event,
    ) {
      try {
        final map = event as Map<dynamic, dynamic>;
        _controller.add(map);

        if (map['type'] == 'imu') {
          final imuData = ImuData.fromMap(map);
          if (_imuBuffer.length < _maxBufferSize) {
            _imuBuffer.add(_imuRow(imuData));
            _processedCount++;
            this.onDataCountUpdate?.call(_processedCount, _uploadedCount);
          } else {
            // Full: drop the oldest, keep the new reading.
            _imuBuffer.removeAt(0);
            _imuBuffer.add(_imuRow(imuData));
            AppLogger.warning(
              'SensorService: IMU Buffer overflow, discarding oldest data',
            );
          }
        } else if (map['type'] == 'gps') {
          final gpsData = GpsData.fromMap(map);
          if (_gpsBuffer.length < _maxBufferSize) {
            _gpsBuffer.add(_gpsRow(gpsData));
          } else {
            _gpsBuffer.removeAt(0);
            _gpsBuffer.add(_gpsRow(gpsData));
            AppLogger.warning(
              'SensorService: GPS Buffer overflow, discarding oldest data',
            );
          }
        }
      } catch (e, stack) {
        AppLogger.error('Error processing sensor event', e, stack);
        _controller.addError(e);
      }
    });

    // Periodic Upload Loop
    _uploadTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      _attemptUpload(context);
    });

    AppLogger.info('SensorService started for session $_sessionId');
  }

  Map<String, dynamic> _imuRow(ImuData d) => {
    'session_id': _sessionId,
    'timestamp_ms': d.timestamp,
    'accel_x': d.ax,
    'accel_y': d.ay,
    'accel_z': d.az,
    'gyro_x': d.gx,
    'gyro_y': d.gy,
    'gyro_z': d.gz,
    'user_accel_x': d.Ax,
    'user_accel_y': d.Ay,
    'user_accel_z': d.Az,
  };

  Map<String, dynamic> _gpsRow(GpsData d) => {
    'session_id': _sessionId,
    'timestamp_ms': d.timestamp,
    'latitude': d.latitude,
    'longitude': d.longitude,
    'speed': d.speed,
    'bearing': d.bearing,
  };

  Future<void> _attemptUpload(BuildContext? context) async {
    if (_isUploading || (_imuBuffer.isEmpty && _gpsBuffer.isEmpty)) return;

    _isUploading = true;
    var imuSent = 0, gpsSent = 0;
    try {
      // GPS first: it is small, and the trip's route depends on it.
      gpsSent = await _send(AppConfig.tableGpsData, _gpsBuffer);
      imuSent = await _send(AppConfig.tableImuData, _imuBuffer);
      onDataCountUpdate?.call(_processedCount, _uploadedCount);
      AppLogger.info(
        'Synced $imuSent IMU records and $gpsSent GPS records to Supabase',
      );
    } catch (e, stack) {
      AppLogger.warning(
        'Sensor upload stopped after $imuSent IMU, $gpsSent GPS; '
        '${_imuBuffer.length} IMU and ${_gpsBuffer.length} GPS wait for the '
        'next try',
        e,
      );
      FirebaseCrashlytics.instance.recordError(
        e,
        stack,
        reason: 'Sensor data transmission failed',
      );
      if (context?.mounted ?? false) {
        CustomSnackBar.showWarning(
          context!,
          'Connection weak. Retrying Sync...',
        );
      }
    } finally {
      _isUploading = false;
    }
  }

  /// Sends [buffer] in chunks, oldest first, removing each chunk once the
  /// server has it. Throws on the first chunk that fails; the rest stays in
  /// the buffer, so nothing is lost and nothing is sent twice.
  Future<int> _send(String table, List<Map<String, dynamic>> buffer) async {
    var sent = 0;
    while (buffer.isNotEmpty) {
      final n = buffer.length < _chunk ? buffer.length : _chunk;
      final rows = buffer.sublist(0, n);
      await _supabase.from(table).insert(rows).timeout(_requestTimeout);
      // New readings are only ever added at the end, so the first n rows
      // are still the ones just sent.
      buffer.removeRange(0, n);
      sent += n;
      if (identical(buffer, _imuBuffer)) _uploadedCount += n;
    }
    return sent;
  }

  Future<void> stop([BuildContext? context]) async {
    _subscription?.cancel();
    _uploadTimer?.cancel();
    _isCollecting = false;

    // Let an upload that's under way finish, so the flush isn't skipped.
    // Each request gives up after 30 s, so this ends.
    for (var i = 0; i < 400 && _isUploading; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }

    // Final Flush
    if (_imuBuffer.isNotEmpty || _gpsBuffer.isNotEmpty) {
      await _attemptUpload(context);
    }

    if (context?.mounted ?? false) {
      CustomSnackBar.showWarning(context!, 'Collection stopped');
    }
  }

  void dispose() {
    _subscription?.cancel();
    _uploadTimer?.cancel();
    _controller.close();
  }
}
