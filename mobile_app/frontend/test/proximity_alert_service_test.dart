import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vehnway/services/proximity_alert_service.dart';
import 'package:vehnway/services/sensor_service.dart';
import 'package:vehnway/services/supabase/hexagon_defect_service.dart';

class MockHexagonDefectService extends Mock implements HexagonDefectService {}

class MockSensorService extends Mock implements SensorService {}

RoadHazard _buildHazard({
  required String id,
  required double latitude,
  required double longitude,
  bool alertEligible = true,
  double parameter = 0.7,
  RoadHazardSeverity severity = RoadHazardSeverity.high,
}) {
  return RoadHazard(
    id: id,
    latitude: latitude,
    longitude: longitude,
    parameter: parameter,
    severity: severity,
    alertEligible: alertEligible,
  );
}

Map<String, dynamic> _gpsEvent(double lat, double lon) => {
  'type': 'gps',
  'timestamp': DateTime.now().millisecondsSinceEpoch,
  'latitude': lat,
  'longitude': lon,
  'speed': 10.0,
  'bearing': 0.0,
};

void main() {
  late MockHexagonDefectService mockHexagonDefectService;
  late MockSensorService mockSensorService;
  late StreamController<dynamic> sensorController;
  late DateTime currentTime;
  late ProximityAlertService service;

  const originLat = 13.000000;
  const originLon = 77.600000;

  setUp(() {
    mockHexagonDefectService = MockHexagonDefectService();
    mockSensorService = MockSensorService();
    sensorController = StreamController<dynamic>.broadcast();
    currentTime = DateTime.utc(2026, 1, 1, 12, 0, 0);

    when(
      () => mockSensorService.sensorStream,
    ).thenAnswer((_) => sensorController.stream);

    service = ProximityAlertService(
      hexagonDefectService: mockHexagonDefectService,
      sensorService: mockSensorService,
      clock: () => currentTime,
    );
  });

  tearDown(() async {
    await service.dispose();
    await sensorController.close();
  });

  void stubNearbyHazards(List<RoadHazard> hazards) {
    when(
      () => mockHexagonDefectService.getNearbyHexagonDefects(
        latitude: any(named: 'latitude'),
        longitude: any(named: 'longitude'),
        radiusMeters: any(named: 'radiusMeters'),
      ),
    ).thenAnswer((_) async => hazards);
  }

  group('ProximityAlertService', () {
    test('triggers alert for eligible hazard inside 100 metres', () async {
      stubNearbyHazards([
        _buildHazard(id: 'hex-inside', latitude: 13.000500, longitude: originLon),
      ]);

      final alerts = <HazardAlert>[];
      final sub = service.alerts.listen(alerts.add);

      await service.start(latitude: originLat, longitude: originLon);
      await pumpEventQueue();

      expect(alerts, hasLength(1));
      expect(alerts.first.hazard.id, 'hex-inside');
      expect(alerts.first.distanceMeters, lessThanOrEqualTo(100));

      await sub.cancel();
    });

    test('does not trigger alert for hazard outside 100 metres', () async {
      stubNearbyHazards([
        _buildHazard(id: 'hex-outside', latitude: 13.002000, longitude: originLon),
      ]);

      final alerts = <HazardAlert>[];
      final sub = service.alerts.listen(alerts.add);

      await service.start(latitude: originLat, longitude: originLon);
      sensorController.add(_gpsEvent(13.000100, originLon));
      await pumpEventQueue();

      expect(alerts, isEmpty);

      await sub.cancel();
    });

    test('renders all confirmed hazards on map but only alerts on alertEligible ones', () async {
      stubNearbyHazards([
        _buildHazard(
          id: 'hex-map-only',
          latitude: 13.000200,
          longitude: originLon,
          alertEligible: false,
          parameter: 0.2,
        ),
        _buildHazard(
          id: 'hex-alertable',
          latitude: 13.000500,
          longitude: originLon,
          alertEligible: true,
          parameter: 0.8,
        ),
      ]);

      final alerts = <HazardAlert>[];
      final sub = service.alerts.listen(alerts.add);

      await service.start(latitude: originLat, longitude: originLon);
      await pumpEventQueue();

      expect(service.monitoredReportCount, 2);
      expect(alerts, hasLength(1));
      expect(alerts.first.hazard.id, 'hex-alertable');

      await sub.cancel();
    });

    test('ignores invalid GPS coordinates gracefully', () async {
      stubNearbyHazards([
        _buildHazard(id: 'hex-valid', latitude: 13.000500, longitude: originLon),
      ]);

      final alerts = <HazardAlert>[];
      final sub = service.alerts.listen(alerts.add);

      await service.start(latitude: 13.005000, longitude: originLon);

      sensorController.add({'type': 'imu', 'ax': 0.1});
      sensorController.add(_gpsEvent(double.nan, originLon));
      sensorController.add(_gpsEvent(95.0, originLon));
      sensorController.add(_gpsEvent(originLat, 190.0));
      sensorController.add({'type': 'gps', 'latitude': null, 'longitude': 77.6});
      await pumpEventQueue();

      expect(alerts, isEmpty);

      sensorController.add(_gpsEvent(originLat, originLon));
      await pumpEventQueue();

      expect(alerts, hasLength(1));

      await sub.cancel();
    });

    test('prevents duplicate alerts for the same hazard during a drive', () async {
      stubNearbyHazards([
        _buildHazard(id: 'hex-dup', latitude: 13.000500, longitude: originLon),
      ]);

      final alerts = <HazardAlert>[];
      final sub = service.alerts.listen(alerts.add);

      await service.start(latitude: originLat, longitude: originLon);
      await pumpEventQueue();

      currentTime = currentTime.add(const Duration(seconds: 20));
      sensorController.add(_gpsEvent(13.000400, originLon));
      currentTime = currentTime.add(const Duration(seconds: 20));
      sensorController.add(_gpsEvent(13.000450, originLon));
      await pumpEventQueue();

      expect(alerts, hasLength(1));

      await sub.cancel();
    });

    test('enforces 15-second cooldown between distinct hazard announcements', () async {
      stubNearbyHazards([
        _buildHazard(id: 'hex-1', latitude: 13.000300, longitude: originLon),
        _buildHazard(id: 'hex-2', latitude: 13.000700, longitude: originLon),
      ]);

      final alerts = <HazardAlert>[];
      final sub = service.alerts.listen(alerts.add);

      await service.start(latitude: originLat, longitude: originLon);
      await pumpEventQueue();
      expect(alerts.map((a) => a.hazard.id), ['hex-1']);

      currentTime = currentTime.add(const Duration(seconds: 10));
      sensorController.add(_gpsEvent(13.000600, originLon));
      await pumpEventQueue();
      expect(alerts, hasLength(1));

      currentTime = currentTime.add(const Duration(seconds: 5));
      sensorController.add(_gpsEvent(13.000650, originLon));
      await pumpEventQueue();
      expect(alerts.map((a) => a.hazard.id), ['hex-1', 'hex-2']);

      await sub.cancel();
    });

    test('announces closest hazard first when multiple hazards are nearby', () async {
      stubNearbyHazards([
        _buildHazard(id: 'hex-far', latitude: 13.000800, longitude: originLon),
        _buildHazard(id: 'hex-close', latitude: 13.000200, longitude: originLon),
      ]);

      final alerts = <HazardAlert>[];
      final sub = service.alerts.listen(alerts.add);

      await service.start(latitude: originLat, longitude: originLon);
      await pumpEventQueue();

      expect(alerts, hasLength(1));
      expect(alerts.first.hazard.id, 'hex-close');

      currentTime = currentTime.add(const Duration(seconds: 16));
      sensorController.add(_gpsEvent(13.000500, originLon));
      await pumpEventQueue();

      expect(alerts.map((a) => a.hazard.id), ['hex-close', 'hex-far']);

      await sub.cancel();
    });

    test('resets per-drive state on stop and restart', () async {
      stubNearbyHazards([
        _buildHazard(id: 'hex-reset', latitude: 13.000500, longitude: originLon),
      ]);

      final alerts = <HazardAlert>[];
      final sub = service.alerts.listen(alerts.add);

      await service.start(latitude: originLat, longitude: originLon);
      await pumpEventQueue();
      expect(alerts, hasLength(1));

      await service.stop();
      expect(service.isRunning, isFalse);
      expect(service.monitoredReportCount, 0);

      await service.start(latitude: originLat, longitude: originLon);
      await pumpEventQueue();
      expect(alerts, hasLength(2));

      await sub.cancel();
    });
  });
}
