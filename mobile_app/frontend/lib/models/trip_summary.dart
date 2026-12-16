import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// The numbers a Drive Wrapped card shows for one finished trip.
class TripSummary {
  const TripSummary({
    required this.start,
    required this.end,
    required this.distanceKm,
    required this.route,
    this.topSpeedKmh,
    this.harshBrakes,
    this.sharpTurns,
    this.roughSpots,
    this.smoothness,
  });

  /// Local times.
  final DateTime start;
  final DateTime end;
  final double distanceKm;
  final List<LatLng> route;

  /// These three are null when the trip has no GPS readings to judge from.
  final double? topSpeedKmh;
  final int? harshBrakes;
  final int? sharpTurns;

  /// Road events that were more than mild. Null until the trip is processed.
  final int? roughSpots;

  /// 0 to 100. Null when the trip was too short to judge.
  final int? smoothness;

  Duration get duration => end.difference(start);

  /// Stops included.
  double get avgSpeedKmh {
    final hours = duration.inSeconds / 3600;
    return hours > 0 ? distanceKm / hours : 0;
  }

  DriveBadge get badge => DriveBadge.of(this);
}

/// The trip's personality, with the colours its card glows in.
enum DriveBadge {
  longHauler('Long Hauler', Icons.landscape_rounded, [
    Color(0xFFFFB86B),
    Color(0xFFF0567F),
  ]),
  nightOwl('Night Owl', Icons.nightlight_round, [
    Color(0xFF7DB2FF),
    Color(0xFF9A5CFF),
  ]),
  trafficSurvivor('Traffic Survivor', Icons.traffic_rounded, [
    Color(0xFFFFD166),
    Color(0xFFFF6B6B),
  ]),
  smoothOperator('Smooth Operator', Icons.waves_rounded, [
    Color(0xFF6BE7C1),
    Color(0xFF4F9DFF),
  ]),
  potholeVeteran('Pothole Veteran', Icons.terrain_rounded, [
    Color(0xFFFF9E64),
    Color(0xFFD6459B),
  ]),
  cornerCarver('Corner Carver', Icons.turn_right_rounded, [
    Color(0xFFFF7AC6),
    Color(0xFF8A5CFF),
  ]),
  everydayDriver('Everyday Driver', Icons.directions_car_filled_rounded, [
    Color(0xFFA866FA),
    Color(0xFFE55D9F),
  ]);

  const DriveBadge(this.label, this.icon, this.colors);
  final String label;
  final IconData icon;
  final List<Color> colors;

  /// The first one that fits, rarest first.
  static DriveBadge of(TripSummary t) {
    final hour = t.start.hour;
    if (t.distanceKm >= 100) return longHauler;
    if (hour >= 22 || hour < 4) return nightOwl;
    if (t.duration.inMinutes >= 30 && t.avgSpeedKmh < 16) {
      return trafficSurvivor;
    }
    if ((t.smoothness ?? 0) >= 90) return smoothOperator;
    if ((t.roughSpots ?? 0) >= 12) return potholeVeteran;
    if ((t.sharpTurns ?? 0) >= 6) return cornerCarver;
    return everydayDriver;
  }

  /// Why the trip got this badge.
  String reason(TripSummary t) {
    final minutes = t.duration.inMinutes;
    return switch (this) {
      longHauler => '${t.distanceKm.round()} km in one trip',
      nightOwl => 'On the road after dark',
      trafficSurvivor => '$minutes minutes at ${t.avgSpeedKmh.round()} km/h',
      smoothOperator =>
        t.harshBrakes == 0
            ? 'Not one harsh brake'
            : '${t.smoothness} out of 100 for smoothness',
      potholeVeteran => '${t.roughSpots} rough spots and still going',
      cornerCarver => '${t.sharpTurns} sharp turns',
      everydayDriver => '$minutes minutes behind the wheel',
    };
  }
}
