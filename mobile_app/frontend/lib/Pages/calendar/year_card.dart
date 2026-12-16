import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:vehnway/Pages/calendar/year_grid.dart';
import 'package:vehnway/Pages/wrapped/wrapped_card.dart';
import 'package:vehnway/models/year_summary.dart';

String countOf(int n, String one) => n == 1 ? '1 $one' : '$n ${one}s';

/// The driving calendar as a picture to share. It shows which days someone
/// drove, but never where.
class YearCard extends StatelessWidget {
  const YearCard({super.key, required this.year, this.progress = 1});
  final YearSummary year;
  final double progress;

  @override
  Widget build(BuildContext context) => WrappedLayout(
    progress: progress,
    colors: const [Color(0xFFFF8CC6), Color(0xFF9A4DFF)],
    corner:
        year.year == year.today.year
            ? 'Until ${DateFormat('d MMM').format(year.today)}'
            : 'All year',
    picture:
        (drawn) => Align(
          alignment: Alignment.topCenter,
          child: YearGrid(year: year, colors: GridColors.dark, shown: drawn),
        ),
    icon: Icons.calendar_month_rounded,
    title: '${year.year}',
    subtitle:
        '${countOf(year.drives, 'drive')} on ${countOf(year.daysDriven, 'day')}',
    km: year.km,
    stats: [
      ('Time', wrappedDuration(year.time)),
      ('Longest streak', countOf(year.longestStreak, 'day')),
      ('Longest drive', '${year.longestKm.toStringAsFixed(1)} km'),
      (
        'Biggest month',
        DateFormat('MMMM').format(DateTime(year.year, year.biggestMonth)),
      ),
    ],
  );
}
