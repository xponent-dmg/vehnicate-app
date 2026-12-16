import 'dart:math' as math;

import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/utils/ist_date_time.dart';

/// This month's drives so far, for the monthly Drive Wrapped card.
class MonthSummary {
  const MonthSummary({
    required this.today,
    required this.drives,
    required this.time,
    required this.longestKm,
    required this.kmByDay,
  });

  /// [now] is in IST, like the dates in the Drives list.
  factory MonthSummary.of(Iterable<Drive> all, DateTime now) {
    final days = List.filled(DateTime(now.year, now.month + 1, 0).day, 0.0);
    var drives = 0, time = Duration.zero, longest = 0.0;
    for (final d in all) {
      final start = d.startTime.toIst();
      if (start.year != now.year || start.month != now.month) continue;
      drives++;
      time += d.duration;
      longest = math.max(longest, d.distance);
      days[start.day - 1] += d.distance;
    }
    return MonthSummary(
      today: now,
      drives: drives,
      time: time,
      longestKm: longest,
      kmByDay: days,
    );
  }

  final DateTime today;
  final int drives;
  final Duration time;
  final double longestKm;

  /// One entry for each day of the month.
  final List<double> kmByDay;

  double get km => kmByDay.fold(0, (sum, day) => sum + day);

  int get daysDriven => kmByDay.where((km) => km > 0).length;

  /// A new drive has no distance until the server has processed it.
  bool get hasCard => km >= 0.5;

  double get avgSpeedKmh {
    final hours = time.inSeconds / 3600;
    return hours > 0 ? km / hours : 0;
  }

  /// Day of the month with the most driving.
  int get biggestDay => kmByDay.indexOf(kmByDay.reduce(math.max)) + 1;
}
