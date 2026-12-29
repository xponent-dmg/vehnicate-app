import 'package:vehnway/models/event_model.dart';
import 'package:vehnway/utils/ist_date_time.dart';

// Drive Model matching Supabase 'trips' table
class Drive {
  final String tripId;
  final int vehicleId;
  final DateTime startTime;
  final DateTime endTime;
  final double distance;
  // Score is not in the trips table, but kept optional if needed later or calculated
  final double? score;
  final int liquidEllar;
  final int frozenEllar;
  final int roadDefects;

  /// False until the server has worked through the trip's readings.
  final bool processed;

  // Data points fetched separately from 'datatransmission'
  final List<SensorDataPoint>? sensorData;
  final List<DriveEvent>? events;

  const Drive({
    required this.tripId,
    required this.vehicleId,
    required this.startTime,
    required this.endTime,
    required this.distance,
    this.score,
    this.sensorData,
    this.events,
    this.liquidEllar = 0,
    this.frozenEllar = 0,
    this.roadDefects = 0,
    this.processed = true,
  });

  factory Drive.fromJson(Map<String, dynamic> json) {
    // Unfinished trips have no end_time yet; treat them as zero-length.
    final start = parseUtc(json['start_time']);
    final rawEnd = json['end_time'];
    return Drive(
      tripId: json['session_id'] as String,
      vehicleId: (json['vehicle_id'] as num?)?.toInt() ?? 0,
      startTime: start,
      endTime:
          rawEnd == null || rawEnd.toString().isEmpty
              ? start
              : parseUtc(rawEnd),
      // Handle double or int for distance
      distance: (json['distance'] as num?)?.toDouble() ?? 0.0,
      liquidEllar: (json['liquid_ellar'] as num?)?.toInt() ?? 0,
      frozenEllar: (json['frozen_ellar'] as num?)?.toInt() ?? 0,
      roadDefects: (json['road_defects'] as num?)?.toInt() ?? 0,
      // Rows from before these columns existed count as processed.
      processed:
          !(json.containsKey('aliv_processed') ||
              json.containsKey('cv_processed')) ||
          json['aliv_processed'] == true ||
          json['cv_processed'] == true,
    );
  }

  /// Parses rows one by one and drops any that are malformed, so a single
  /// bad trip can't blank out the whole list.
  static List<Drive> listFromJson(Iterable<Map<String, dynamic>> rows) {
    final out = <Drive>[];
    for (final r in rows) {
      try {
        out.add(Drive.fromJson(r));
      } catch (_) {}
    }
    return out;
  }

  Duration get duration => endTime.difference(startTime);

  Drive copyWith({
    List<SensorDataPoint>? sensorData,
    List<DriveEvent>? events,
  }) {
    return Drive(
      tripId: tripId,
      vehicleId: vehicleId,
      startTime: startTime,
      endTime: endTime,
      distance: distance,
      score: score,
      liquidEllar: liquidEllar,
      frozenEllar: frozenEllar,
      roadDefects: roadDefects,
      processed: processed,
      sensorData: sensorData ?? this.sensorData,
      events: events ?? this.events,
    );
  }
}

// Sensor Data Point matching 'datatransmission' table
class SensorDataPoint {
  final DateTime timeSent;
  final double accelX;
  final double accelY;
  final double accelZ;
  final double gyroX;
  final double gyroY;
  final double gyroZ;
  final double latitude;
  final double longitude;
  final double speed;
  final double bearing;

  const SensorDataPoint({
    required this.timeSent,
    required this.accelX,
    required this.accelY,
    required this.accelZ,
    required this.gyroX,
    required this.gyroY,
    required this.gyroZ,
    required this.latitude,
    required this.longitude,
    required this.speed,
    required this.bearing,
  });

  factory SensorDataPoint.fromJson(Map<String, dynamic> json) {
    return SensorDataPoint(
      timeSent: parseUtc(json['timesent']),
      accelX: (json['accelx'] as num?)?.toDouble() ?? 0.0,
      accelY: (json['accely'] as num?)?.toDouble() ?? 0.0,
      accelZ: (json['accelz'] as num?)?.toDouble() ?? 0.0,
      gyroX: (json['gyrox'] as num?)?.toDouble() ?? 0.0,
      gyroY: (json['gyroy'] as num?)?.toDouble() ?? 0.0,
      gyroZ: (json['gyroz'] as num?)?.toDouble() ?? 0.0,
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      speed: (json['speed'] as num?)?.toDouble() ?? 0.0,
      bearing: (json['bearing'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
