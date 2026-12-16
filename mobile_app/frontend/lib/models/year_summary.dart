import 'dart:math' as math;

import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/utils/ist_date_time.dart';

/// One year of drives by day, for the driving calendar.
class YearSummary {
  YearSummary._(this.year, this.today, this.byDay) {
    final km = [for (final day in byDay.values) kmOf(day)]..sort();
    _sortedKm = km;
  }

  /// [today] is in IST, like the dates in the Drives list.
  factory YearSummary.of(Iterable<Drive> all, int year, DateTime today) {
    final byDay = <DateTime, List<Drive>>{};
    for (final d in all) {
      final start = d.startTime.toIst();
      if (start.year != year) continue;
      final day = DateTime.utc(start.year, start.month, start.day);
      (byDay[day] ??= []).add(d);
    }
    for (final drives in byDay.values) {
      drives.sort((a, b) => a.startTime.compareTo(b.startTime));
    }
    return YearSummary._(
      year,
      DateTime.utc(today.year, today.month, today.day),
      byDay,
    );
  }

  final int year;
  final DateTime today;

  /// Days with at least one drive. Dates are UTC midnights, so that counting
  /// days never trips over a clock change.
  final Map<DateTime, List<Drive>> byDay;
  late final List<double> _sortedKm;

  static double kmOf(List<Drive> drives) =>
      drives.fold(0, (sum, d) => sum + d.distance);

  Iterable<Drive> get _all => byDay.values.expand((d) => d);

  int get drives => _all.length;
  int get daysDriven => byDay.length;
  double get km => _sortedKm.fold(0, (sum, km) => sum + km);
  Duration get time => _all.fold(Duration.zero, (sum, d) => sum + d.duration);
  double get longestKm =>
      _all.fold(0, (longest, d) => math.max(longest, d.distance));

  /// A new drive has no distance until the server has processed it.
  bool get hasCard => km >= 0.5;

  DateTime? get lastDay =>
      byDay.isEmpty ? null : byDay.keys.reduce((a, b) => a.isAfter(b) ? a : b);

  /// Most days in a row with a drive.
  int get longestStreak {
    var best = 0, run = 0;
    DateTime? previous;
    for (final day in byDay.keys.toList()..sort()) {
      run =
          previous != null && day.difference(previous).inDays == 1
              ? run + 1
              : 1;
      best = math.max(best, run);
      previous = day;
    }
    return best;
  }

  /// Month number with the most distance.
  int get biggestMonth {
    final months = List.filled(13, 0.0);
    byDay.forEach((day, drives) => months[day.month] += kmOf(drives));
    return months.indexOf(months.reduce(math.max));
  }

  /// 0 for no drive, then 1 to 4. Compared with this person's own days, so
  /// the colours work for short commutes and for long trips.
  int levelOf(DateTime day) {
    final drives = byDay[day];
    if (drives == null) return 0;
    final km = kmOf(drives);
    final upTo = _sortedKm.where((other) => other <= km).length;
    return (4 * upTo / _sortedKm.length).ceil();
  }
}
