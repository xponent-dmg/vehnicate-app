import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vehnway/models/road_report_model.dart';
import 'package:vehnway/services/proximity_alert_service.dart';
import 'package:vehnway/services/sensor_service.dart';
import 'package:vehnway/services/supabase/hexagon_defect_service.dart';
import 'package:vehnway/services/supabase/road_report_service.dart';

class MockRoadReportService extends Mock implements RoadReportService {}

class MockHexagonDefectService extends Mock implements HexagonDefectService {}

class MockSensorService extends Mock implements SensorService {}

RoadReport _buildReport({
  required String id,
  required double latitude,
  required double longitude,
  RoadReportStatus status = RoadReportStatus.confirmed,
  RoadReportCategory category = RoadReportCategory.pothole,
  RoadReportSeverity? severity = RoadReportSeverity.high,
}) {
  final now = DateTime.utc(2026, 1, 1);
  return RoadReport(
    id: id,
    userId: 'user-1',
    category: category,
    latitude: latitude,
    longitude: longitude,
    severity: severity,
    status: status,
    createdAt: now,
    updatedAt: now,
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
  late MockRoadReportService mockRoadReportService;
  late MockHexagonDefectService mockHexagonDefectService;
  late MockSensorService mockSensorService;
  late StreamController<dynamic> sensorController;
  late DateTime currentTime;
  late ProximityAlertService service;

  // Base origin: (13.000000, 77.600000)
  // ~55m north: (13.000500, 77.600000)
  // ~89m north: (13.000800, 77.600000)
  // ~222m north: (13.002000, 77.600000)
  const originLat = 13.000000;
  const originLon = 77.600000;

  setUp(() {
    mockRoadReportService = MockRoadReportService();
    mockHexagonDefectService = MockHexagonDefectService();
    mockSensorService = MockSensorService();
    sensorController = StreamController<dynamic>.broadcast();
    currentTime = DateTime.utc(2026, 1, 1, 12, 0, 0);

    when(
      () => mockSensorService.sensorStream,
    ).thenAnswer((_) => sensorController.stream);

    when(
      () => mockHexagonDefectService.getNearbyHexagonDefects(
        latitude: any(named: 'latitude'),
        longitude: any(named: 'longitude'),
        radiusMeters: any(named: 'radiusMeters'),
      ),
    ).thenAnswer((_) async => const []);

    service = ProximityAlertService(
      roadReportService: mockRoadReportService,
      hexagonDefectService: mockHexagonDefectService,
      sensorService: mockSensorService,
      clock: () => currentTime,
    );
  });

  tearDown(() async {
    await service.dispose();
    await sensorController.close();
  });

  void stubNearbyReports(List<RoadReport> reports) {
    when(
      () => mockRoadReportService.getNearbyReports(
        latitude: any(named: 'latitude'),
        longitude: any(named: 'longitude'),
        radiusMeters: any(named: 'radiusMeters'),
        statusFilter: any(named: 'statusFilter'),
      ),
    ).thenAnswer((_) async => reports);
  }

  group('ProximityAlertService', () {
    test('triggers alert for confirmed report inside 100 metres', () async {
      final report = _buildReport(
        id: 'rep-inside',
        latitude: 13.000500, // ~55 m from origin
        longitude: originLon,
      );
      stubNearbyReports([report]);

      final alerts = <HazardAlert>[];
      final sub = service.alerts.listen(alerts.add);

      await service.start(latitude: originLat, longitude: originLon);
      await pumpEventQueue();

      expect(alerts, hasLength(1));
      expect(alerts.first.report.id, 'rep-inside');
      expect(alerts.first.distanceMeters, lessThanOrEqualTo(100));

      await sub.cancel();
    });

    test(
      'does not trigger alert for confirmed report outside 100 metres',
      () async {
        final report = _buildReport(
          id: 'rep-outside',
          latitude: 13.002000, // ~222 m from origin
          longitude: originLon,
        );
        stubNearbyReports([report]);

        final alerts = <HazardAlert>[];
        final sub = service.alerts.listen(alerts.add);

        await service.start(latitude: originLat, longitude: originLon);
        sensorController.add(_gpsEvent(13.000100, originLon));
        await pumpEventQueue();

        expect(alerts, isEmpty);

        await sub.cancel();
      },
    );

    test('never triggers alert for pending report inside 100 metres', () async {
      final report = _buildReport(
        id: 'rep-pending',
        latitude: 13.000300,
        longitude: originLon,
        status: RoadReportStatus.pending,
      );
      stubNearbyReports([report]);

      final alerts = <HazardAlert>[];
      final sub = service.alerts.listen(alerts.add);

      await service.start(latitude: originLat, longitude: originLon);
      await pumpEventQueue();

      expect(service.monitoredReportCount, 0);
      expect(alerts, isEmpty);

      await sub.cancel();
    });

    test(
      'never triggers alert for rejected/disputed/resolved reports inside 100 metres',
      () async {
        stubNearbyReports([
          _buildReport(
            id: 'rep-disputed',
            latitude: 13.000300,
            longitude: originLon,
            status: RoadReportStatus.disputed,
          ),
          _buildReport(
            id: 'rep-resolved',
            latitude: 13.000400,
            longitude: originLon,
            status: RoadReportStatus.resolved,
          ),
          _buildReport(
            id: 'rep-archived',
            latitude: 13.000450,
            longitude: originLon,
            status: RoadReportStatus.archived,
          ),
        ]);

        final alerts = <HazardAlert>[];
        final sub = service.alerts.listen(alerts.add);

        await service.start(latitude: originLat, longitude: originLon);
        await pumpEventQueue();

        expect(service.monitoredReportCount, 0);
        expect(alerts, isEmpty);

        await sub.cancel();
      },
    );

    test('ignores invalid GPS coordinates gracefully', () async {
      final report = _buildReport(
        id: 'rep-valid',
        latitude: 13.000500,
        longitude: originLon,
      );
      stubNearbyReports([report]);

      final alerts = <HazardAlert>[];
      final sub = service.alerts.listen(alerts.add);

      // Start outside 100m
      await service.start(latitude: 13.005000, longitude: originLon);

      // Send invalid GPS events and non-GPS IMU events
      sensorController.add({'type': 'imu', 'ax': 0.1});
      sensorController.add(_gpsEvent(double.nan, originLon));
      sensorController.add(_gpsEvent(95.0, originLon));
      sensorController.add(_gpsEvent(originLat, 190.0));
      sensorController.add({
        'type': 'gps',
        'latitude': null,
        'longitude': 77.6,
      });
      await pumpEventQueue();

      expect(alerts, isEmpty);

      // Now send a valid GPS fix inside 100m
      sensorController.add(_gpsEvent(originLat, originLon));
      await pumpEventQueue();

      expect(alerts, hasLength(1));

      await sub.cancel();
    });

    test(
      'prevents duplicate alerts for the same report during a drive',
      () async {
        final report = _buildReport(
          id: 'rep-dup',
          latitude: 13.000500,
          longitude: originLon,
        );
        stubNearbyReports([report]);

        final alerts = <HazardAlert>[];
        final sub = service.alerts.listen(alerts.add);

        await service.start(latitude: originLat, longitude: originLon);
        await pumpEventQueue();

        // Advance past cooldown and emit more GPS updates inside 100m
        currentTime = currentTime.add(const Duration(seconds: 20));
        sensorController.add(_gpsEvent(13.000400, originLon));
        currentTime = currentTime.add(const Duration(seconds: 20));
        sensorController.add(_gpsEvent(13.000450, originLon));
        await pumpEventQueue();

        expect(alerts, hasLength(1));

        await sub.cancel();
      },
    );

    test(
      'enforces 15-second cooldown between distinct hazard announcements',
      () async {
        final first = _buildReport(
          id: 'rep-1',
          latitude: 13.000300, // ~33m
          longitude: originLon,
        );
        final second = _buildReport(
          id: 'rep-2',
          latitude: 13.000700, // ~78m
          longitude: originLon,
        );
        stubNearbyReports([first, second]);

        final alerts = <HazardAlert>[];
        final sub = service.alerts.listen(alerts.add);

        await service.start(latitude: originLat, longitude: originLon);
        await pumpEventQueue();
        expect(alerts.map((a) => a.report.id), ['rep-1']);

        // 10s later (< 15s cooldown): second hazard should NOT alert yet
        currentTime = currentTime.add(const Duration(seconds: 10));
        sensorController.add(_gpsEvent(13.000600, originLon));
        await pumpEventQueue();
        expect(alerts, hasLength(1));

        // 5s later (15s total): second hazard SHOULD alert now
        currentTime = currentTime.add(const Duration(seconds: 5));
        sensorController.add(_gpsEvent(13.000650, originLon));
        await pumpEventQueue();
        expect(alerts.map((a) => a.report.id), ['rep-1', 'rep-2']);

        await sub.cancel();
      },
    );

    test(
      'announces closest hazard first when multiple hazards are nearby',
      () async {
        final farther = _buildReport(
          id: 'rep-far',
          latitude: 13.000800, // ~89m
          longitude: originLon,
        );
        final closer = _buildReport(
          id: 'rep-close',
          latitude: 13.000200, // ~22m
          longitude: originLon,
        );
        stubNearbyReports([farther, closer]);

        final alerts = <HazardAlert>[];
        final sub = service.alerts.listen(alerts.add);

        await service.start(latitude: originLat, longitude: originLon);
        await pumpEventQueue();

        expect(alerts, hasLength(1));
        expect(alerts.first.report.id, 'rep-close');

        // After cooldown, farther hazard is still announced (not lost)
        currentTime = currentTime.add(const Duration(seconds: 16));
        sensorController.add(_gpsEvent(13.000500, originLon));
        await pumpEventQueue();

        expect(alerts.map((a) => a.report.id), ['rep-close', 'rep-far']);

        await sub.cancel();
      },
    );

    test('resets per-drive state on stop and restart', () async {
      final report = _buildReport(
        id: 'rep-reset',
        latitude: 13.000500,
        longitude: originLon,
      );
      stubNearbyReports([report]);

      final alerts = <HazardAlert>[];
      final sub = service.alerts.listen(alerts.add);

      await service.start(latitude: originLat, longitude: originLon);
      await pumpEventQueue();
      expect(alerts, hasLength(1));

      await service.stop();
      expect(service.isRunning, isFalse);
      expect(service.monitoredReportCount, 0);

      // Restarting a new drive allows the same report to alert again
      await service.start(latitude: originLat, longitude: originLon);
      await pumpEventQueue();
      expect(alerts, hasLength(2));

      await sub.cancel();
    });

    test('renders all confirmed hexagon defects on map but only alerts on alertEligible ones', () async {
      stubNearbyReports(const []);
      when(
        () => mockHexagonDefectService.getNearbyHexagonDefects(
          latitude: any(named: 'latitude'),
          longitude: any(named: 'longitude'),
          radiusMeters: any(named: 'radiusMeters'),
        ),
      ).thenAnswer(
        (_) async => [
          HexagonDefect(
            alertEligible: false,
            parameter: 0.2,
            report: _buildReport(
              id: 'hex-map-only',
              latitude: 13.000200,
              longitude: originLon,
            ),
          ),
          HexagonDefect(
            alertEligible: true,
            parameter: 0.8,
            report: _buildReport(
              id: 'hex-alertable',
              latitude: 13.000500,
              longitude: originLon,
            ),
          ),
        ],
      );

      final alerts = <HazardAlert>[];
      final sub = service.alerts.listen(alerts.add);

      await service.start(latitude: originLat, longitude: originLon);
      await pumpEventQueue();

      expect(service.monitoredReportCount, 2);
      expect(alerts, hasLength(1));
      expect(alerts.first.report.id, 'hex-alertable');

      await sub.cancel();
    });
  });
}
