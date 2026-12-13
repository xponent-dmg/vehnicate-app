import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:vehnway/models/road_report_model.dart';
import 'package:vehnway/services/sensor_service.dart';
import 'package:vehnway/services/supabase/road_report_service.dart';

/// Emits confirmed road hazards when the vehicle comes within [alertRadiusMeters].
///
/// Start this service after SensorService.start() has been called. It reuses
/// SensorService.sensorStream; it does not create another GPS subscription.
class ProximityAlertService {
  ProximityAlertService({
    RoadReportService? roadReportService,
    SensorService? sensorService,
    this.searchRadiusMeters = 2000,
    this.alertRadiusMeters = 100,
    this.alertCooldown = const Duration(seconds: 15),
  })  : _roadReportService = roadReportService ?? RoadReportService(),
        _sensorService = sensorService ?? SensorService();

  final RoadReportService _roadReportService;
  final SensorService _sensorService;

  /// Radius used to fetch the candidate reports for the current drive.
  final double searchRadiusMeters;

  /// Distance at which a confirmed report can trigger an alert.
  final double alertRadiusMeters;

  /// Minimum time between two different hazard announcements.
  final Duration alertCooldown;

  final Distance _distance = const Distance();
  final StreamController<HazardAlert> _alertController =
      StreamController<HazardAlert>.broadcast();

  StreamSubscription<dynamic>? _gpsSubscription;
  List<RoadReport> _confirmedReports = const [];
  final Set<String> _alertedReportIds = <String>{};

  DateTime? _lastAlertAt;
  bool _isRunning = false;

  Stream<HazardAlert> get alerts => _alertController.stream;
  bool get isRunning => _isRunning;
  int get monitoredReportCount => _confirmedReports.length;

  /// Loads confirmed reports around the starting location and begins listening
  /// for GPS events. Call after SensorService.start().
  ///
  /// Calling start again while running is a no-op.
  Future<void> start({
    required double latitude,
    required double longitude,
  }) async {
    if (_isRunning) return;

    _validateCoordinates(latitude, longitude);

    final reports = await _roadReportService.getNearbyReports(
      latitude: latitude,
      longitude: longitude,
      radiusMeters: searchRadiusMeters,
      statusFilter: RoadReportStatus.confirmed.value,
    );

    // Enforce the status locally too; do not rely solely on the RPC filter.
    _confirmedReports = reports
        .where((report) =>
            report.status == RoadReportStatus.confirmed &&
            report.id.isNotEmpty &&
            _isValidCoordinate(report.latitude, report.longitude))
        .toList(growable: false);

    _alertedReportIds.clear();
    _lastAlertAt = null;
    _isRunning = true;

    _gpsSubscription = _sensorService.sensorStream.listen(
      _handleSensorEvent,
      onError: (Object error, StackTrace stackTrace) {
        if (!_alertController.isClosed) {
          _alertController.addError(error, stackTrace);
        }
      },
    );

    // Check the starting position as well, in case the vehicle starts inside
    // the alert radius of a known hazard.
    _processLocation(latitude, longitude);
  }

  void _handleSensorEvent(dynamic event) {
    if (!_isRunning || event is! Map) return;
    if (event['type'] != 'gps') return;

    final latitude = _asDouble(event['latitude']);
    final longitude = _asDouble(event['longitude']);

    if (latitude == null ||
        longitude == null ||
        !_isValidCoordinate(latitude, longitude)) {
      return;
    }

    _processLocation(latitude, longitude);
  }

  void _processLocation(double latitude, double longitude) {
    if (!_isRunning || _confirmedReports.isEmpty) return;

    final current = LatLng(latitude, longitude);
    final candidates = <({RoadReport report, double distanceMeters})>[];

    for (final report in _confirmedReports) {
      if (_alertedReportIds.contains(report.id)) continue;

      final meters = _distance.as(
        LengthUnit.Meter,
        current,
        LatLng(report.latitude, report.longitude),
      );

      if (meters <= alertRadiusMeters) {
        candidates.add((report: report, distanceMeters: meters));
      }
    }

    if (candidates.isEmpty) return;

    // Prefer the closest hazard if multiple hazards are inside the radius.
    candidates.sort(
      (a, b) => a.distanceMeters.compareTo(b.distanceMeters),
    );

    final now = DateTime.now();
    if (_lastAlertAt != null &&
        now.difference(_lastAlertAt!) < alertCooldown) {
      // Leave the report unmarked. It can alert after the cooldown expires
      // if it is still within range on a later GPS update.
      return;
    }

    final candidate = candidates.first;
    _alertedReportIds.add(candidate.report.id);
    _lastAlertAt = now;

    if (!_alertController.isClosed) {
      _alertController.add(
        HazardAlert(
          report: candidate.report,
          distanceMeters: candidate.distanceMeters,
          detectedAt: now,
        ),
      );
    }
  }

  /// Stops monitoring and resets per-drive duplicate/cooldown state.
  Future<void> stop() async {
    _isRunning = false;
    await _gpsSubscription?.cancel();
    _gpsSubscription = null;
    _confirmedReports = const [];
    _alertedReportIds.clear();
    _lastAlertAt = null;
  }

  /// Call only when this service instance will never be used again.
  Future<void> dispose() async {
    await stop();
    await _alertController.close();
  }

  static double? _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  static bool _isValidCoordinate(double latitude, double longitude) {
    return latitude.isFinite &&
        longitude.isFinite &&
        latitude >= -90 &&
        latitude <= 90 &&
        longitude >= -180 &&
        longitude <= 180;
  }

  static void _validateCoordinates(double latitude, double longitude) {
    if (!_isValidCoordinate(latitude, longitude)) {
      throw ArgumentError('Starting latitude/longitude are invalid.');
    }
  }
}

/// A single proximity event. Audio and UI layers can subscribe to these.
class HazardAlert {
  const HazardAlert({
    required this.report,
    required this.distanceMeters,
    required this.detectedAt,
  });

  final RoadReport report;
  final double distanceMeters;
  final DateTime detectedAt;

  String get formattedDistance {
    if (distanceMeters < 1000) return '${distanceMeters.round()} m';
    return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
  }
}
