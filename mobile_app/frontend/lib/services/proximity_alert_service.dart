import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:vehnway/services/sensor_service.dart';
import 'package:vehnway/services/supabase/hexagon_defect_service.dart';

/// Emits confirmed road hazards when the vehicle comes within [alertRadiusMeters].
///
/// Start this service after SensorService.start() has been called. It reuses
/// SensorService.sensorStream; it does not create another GPS subscription.
class ProximityAlertService {
  ProximityAlertService({
    HexagonDefectService? hexagonDefectService,
    SensorService? sensorService,
    DateTime Function()? clock,
    this.searchRadiusMeters = 2000,
    this.alertRadiusMeters = 100,
    this.alertCooldown = const Duration(seconds: 15),
  }) : _hexagonDefectService = hexagonDefectService ?? HexagonDefectService(),
       _sensorService = sensorService ?? SensorService(),
       _clock = clock ?? DateTime.now;

  final HexagonDefectService _hexagonDefectService;
  final SensorService _sensorService;
  final DateTime Function() _clock;

  /// Radius used to fetch the candidate hazards for the current drive.
  final double searchRadiusMeters;

  /// Distance at which an eligible hazard can trigger an alert.
  final double alertRadiusMeters;

  /// Minimum time between two different hazard announcements.
  final Duration alertCooldown;

  final Distance _distance = const Distance();
  final StreamController<HazardAlert> _alertController =
      StreamController<HazardAlert>.broadcast();

  StreamSubscription<dynamic>? _gpsSubscription;
  List<RoadHazard> _alertableHazards = const [];
  List<RoadHazard> _mapDisplayHazards = const [];
  final Set<String> _alertedHazardIds = <String>{};

  DateTime? _lastAlertAt;
  bool _isRunning = false;

  Stream<HazardAlert> get alerts => _alertController.stream;
  bool get isRunning => _isRunning;
  int get monitoredReportCount => _mapDisplayHazards.length;
  List<RoadHazard> get monitoredHazards => _mapDisplayHazards;

  /// Loads confirmed hazards around the starting location and begins listening
  /// for GPS events. Call after SensorService.start().
  Future<void> start({
    required double latitude,
    required double longitude,
  }) async {
    if (_isRunning) return;

    _validateCoordinates(latitude, longitude);

    final hazards = await _hexagonDefectService.getNearbyHexagonDefects(
      latitude: latitude,
      longitude: longitude,
      radiusMeters: searchRadiusMeters,
    );

    final valid = hazards
        .where(
          (h) =>
              h.id.isNotEmpty && _isValidCoordinate(h.latitude, h.longitude),
        )
        .toList(growable: false);

    _mapDisplayHazards = List<RoadHazard>.unmodifiable(valid);
    _alertableHazards = List<RoadHazard>.unmodifiable(
      valid.where((h) => h.alertEligible),
    );

    _alertedHazardIds.clear();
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
    if (!_isRunning || _alertableHazards.isEmpty) return;

    final current = LatLng(latitude, longitude);
    final candidates = <({RoadHazard hazard, double distanceMeters})>[];

    for (final hazard in _alertableHazards) {
      if (_alertedHazardIds.contains(hazard.id)) continue;

      final meters = _distance.as(
        LengthUnit.Meter,
        current,
        LatLng(hazard.latitude, hazard.longitude),
      );

      if (meters <= alertRadiusMeters) {
        candidates.add((hazard: hazard, distanceMeters: meters));
      }
    }

    if (candidates.isEmpty) return;

    // Prefer the closest hazard if multiple hazards are inside the radius.
    candidates.sort(
      (a, b) => a.distanceMeters.compareTo(b.distanceMeters),
    );

    final now = _clock();
    if (_lastAlertAt != null &&
        now.difference(_lastAlertAt!) < alertCooldown) {
      return;
    }

    final candidate = candidates.first;
    _alertedHazardIds.add(candidate.hazard.id);
    _lastAlertAt = now;

    if (!_alertController.isClosed) {
      _alertController.add(
        HazardAlert(
          hazard: candidate.hazard,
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
    _alertableHazards = const [];
    _mapDisplayHazards = const [];
    _alertedHazardIds.clear();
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
    required this.hazard,
    required this.distanceMeters,
    required this.detectedAt,
  });

  final RoadHazard hazard;
  final double distanceMeters;
  final DateTime detectedAt;

  String get formattedDistance {
    if (distanceMeters < 1000) return '${distanceMeters.round()} m';
    return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
  }
}
