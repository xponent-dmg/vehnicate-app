import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/models/year_summary.dart';

/// Colours for no drive, then for little to a lot of driving.
class GridColors {
  const GridColors(this.empty, this.levels, this.label, this.selected);
  final Color empty;
  final List<Color> levels;
  final Color label;
  final Color selected;

  static const dark = GridColors(
    Color(0x1FFFFFFF),
    [
      Color(0xFF5A2A8C),
      Color(0xFF9A3BC0),
      Color(0xFFE0529F),
      Color(0xFFFF9CCB),
    ],
    Color(0xB8FFFFFF),
    Colors.white,
  );

  static GridColors of(BuildContext context) =>
      AppColors.isLight
          ? const GridColors(
            Color(0x14000000),
            [
              Color(0xFFF2BFDD),
              Color(0xFFE779B4),
              Color(0xFFB63AA0),
              Color(0xFF6A1B9A),
            ],
            Color(0xFF6B6B76),
            Color(0xFF111114),
          )
          : dark;

  Color level(int level) => level == 0 ? empty : levels[level - 1];
}

/// A square for each day, a column for each week, like GitHub's. The year is
/// split in two halves, so it fits a phone without scrolling.
class YearGrid extends StatelessWidget {
  const YearGrid({
    super.key,
    required this.year,
    required this.colors,
    this.selected,
    this.onDay,
    this.onDayAgain,
    this.shown = 1,
  });
  final YearSummary year;
  final GridColors colors;
  final DateTime? selected;
  final ValueChanged<DateTime>? onDay;

  /// The selected day was tapped again.
  final VoidCallback? onDayAgain;

  /// How much to draw, from 0 to 1, left to right.
  final double shown;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [_half(1), const SizedBox(height: 10), _half(7)],
  );

  Widget _half(int firstMonth) => LayoutBuilder(
    builder: (context, box) {
      final half = _Half(year.year, firstMonth, box.maxWidth);
      void pick(Offset at) {
        final day = half.dayAt(at);
        if (day != null && !day.isAfter(year.today)) onDay?.call(day);
      }

      final grid = SizedBox(
        width: box.maxWidth,
        height: half.height,
        child: Stack(
          children: [
            for (var m = firstMonth; m < firstMonth + 6; m++)
              Positioned(
                left: half.place(DateTime.utc(year.year, m, 1), top: true).dx,
                child: Text(
                  DateFormat('MMM').format(DateTime(year.year, m)),
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(color: colors.label, fontSize: 10.5),
                ),
              ),
            Positioned.fill(
              child: CustomPaint(
                painter: _GridPainter(half, year, colors, selected, shown),
              ),
            ),
          ],
        ),
      );
      if (onDay == null) return grid;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final day = half.dayAt(d.localPosition);
          if (day != null && day == selected && onDayAgain != null) {
            onDayAgain!();
          } else {
            pick(d.localPosition);
          }
        },
        // Squares are small, so sliding a finger across them works too.
        onHorizontalDragUpdate: (d) => pick(d.localPosition),
        child: grid,
      );
    },
  );
}

/// Where each day of six months goes.
class _Half {
  _Half(this.year, int firstMonth, double width)
    : first = DateTime.utc(year, firstMonth, 1),
      last = DateTime.utc(year, firstMonth + 6, 0),
      // Six months touch 27 weeks, or 28 if July starts on a Saturday.
      step =
          width /
          (DateTime.utc(year, 7, 1).weekday == DateTime.saturday ? 28 : 27);

  static const _labels = 16.0;
  final int year;
  final DateTime first;
  final DateTime last;

  /// Width of a week, the same in both halves.
  final double step;

  double get height => _labels + step * 7;

  // Weeks start on Sunday.
  int get _offset => first.weekday % 7;

  Offset place(DateTime day, {bool top = false}) {
    final i = day.difference(first).inDays + _offset;
    // A month's name goes over its first whole week.
    final week = top ? (i / 7).ceil() : i ~/ 7;
    return Offset(week * step, _labels + (i % 7) * step);
  }

  DateTime? dayAt(Offset at) {
    final week = (at.dx / step).floor();
    final weekday = ((at.dy - _labels) / step).floor();
    if (weekday < 0 || weekday > 6 || week < 0) return null;
    final day = first.add(Duration(days: week * 7 + weekday - _offset));
    return day.isBefore(first) || day.isAfter(last) ? null : day;
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter(
    this.half,
    this.summary,
    this.colors,
    this.selected,
    this.shown,
  );
  final _Half half;
  final YearSummary summary;
  final GridColors colors;
  final DateTime? selected;
  final double shown;

  @override
  void paint(Canvas canvas, Size size) {
    final side = half.step * 0.82;
    for (
      var day = half.first;
      !day.isAfter(half.last);
      day = day.add(const Duration(days: 1))
    ) {
      final at = half.place(day);
      final square = RRect.fromRectAndRadius(
        at & Size.square(side),
        Radius.circular(side * 0.28),
      );
      final level = at.dx <= size.width * shown ? summary.levelOf(day) : 0;
      var color = colors.level(level);
      // Days still to come are fainter.
      if (day.isAfter(summary.today)) {
        color = color.withValues(alpha: color.a * 0.45);
      }
      canvas.drawRRect(square, Paint()..color = color);
      if (day == selected) {
        canvas.drawRRect(
          square.inflate(1),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8
            ..color = colors.selected,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.summary != summary ||
      old.selected != selected ||
      old.shown != shown ||
      old.colors != colors ||
      old.half.step != half.step;
}
