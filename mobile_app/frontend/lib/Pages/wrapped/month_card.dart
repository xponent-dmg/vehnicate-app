import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/dashboard/widgets/drive_starter.dart';
import 'package:vehnway/Pages/wrapped/wrapped_banner.dart';
import 'package:vehnway/Pages/wrapped/wrapped_card.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Providers/imu_collection_controller.dart';
import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/models/month_summary.dart';
import 'package:vehnway/utils/ist_date_time.dart';

/// Opens this month's card from the Drives list. Earlier months aren't shown.
class MonthBanner extends StatelessWidget {
  const MonthBanner({super.key, required this.drives, this.now});
  final List<Drive> drives;

  /// Set in tests.
  final DateTime? now;

  void _startDrive(BuildContext context) {
    // Back to the list first, so the drive doesn't end on an old card.
    Navigator.pop(context);
    if (context.read<ImuCollectionController>().isCollecting) {
      Navigator.pushNamed(context, '/imu', arguments: false);
    } else {
      DriveStarter.start(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final month = MonthSummary.of(drives, now ?? DateTime.now().toIst());
    final name = DateFormat('MMMM').format(month.today);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 14),
      child: WrappedBanner(
        subtitle:
            month.hasCard
                ? 'See your $name so far'
                : month.drives == 0
                ? 'Take a drive to start $name'
                : 'Your $name card is on its way',
        card:
            month.hasCard
                ? (progress) => MonthCard(month: month, progress: progress)
                : month.drives == 0
                ? (progress) =>
                    ParkedCard(today: month.today, progress: progress)
                : null,
        onStartDrive: month.drives == 0 ? () => _startDrive(context) : null,
      ),
    );
  }
}

/// Drive Wrapped for the current month, with a bar for each day.
class MonthCard extends StatelessWidget {
  const MonthCard({super.key, required this.month, this.progress = 1});
  final MonthSummary month;
  final double progress;

  static const _colors = [Color(0xFFB98CFF), Color(0xFFF0569F)];

  @override
  Widget build(BuildContext context) {
    final days = month.kmByDay.length;
    return WrappedLayout(
      progress: progress,
      colors: _colors,
      corner: '${month.today.year}',
      picture:
          (drawn) => Column(
            children: [
              Expanded(
                child: SizedBox(
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _DayBars(month.kmByDay, month.today.day, drawn),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final day in [1, (days / 2).ceil(), days])
                    Text(
                      '$day',
                      style: const TextStyle(color: wrappedSoft, fontSize: 12),
                    ),
                ],
              ),
            ],
          ),
      icon: Icons.calendar_month_rounded,
      title: DateFormat('MMMM').format(month.today),
      subtitle:
          month.drives == 1
              ? '1 drive so far'
              : '${month.drives} drives so far',
      km: month.km,
      stats: [
        ('Time', wrappedDuration(month.time)),
        ('Average', '${month.avgSpeedKmh.round()} km/h'),
        ('Days driven', '${month.daysDriven}'),
        ('Longest drive', '${month.longestKm.toStringAsFixed(1)} km'),
        (
          'Biggest day',
          DateFormat('d MMM').format(
            DateTime(month.today.year, month.today.month, month.biggestDay),
          ),
        ),
      ],
    );
  }
}

/// For a month with no drives yet: the car is asleep.
class ParkedCard extends StatelessWidget {
  const ParkedCard({super.key, required this.today, this.progress = 1});
  final DateTime today;
  final double progress;

  static const _colors = [Color(0xFF8FA8FF), Color(0xFFB05CFF)];

  @override
  Widget build(BuildContext context) => WrappedLayout(
    progress: progress,
    colors: _colors,
    corner: DateFormat('MMMM yyyy').format(today),
    picture:
        (drawn) => Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: const _Road())),
            Align(
              alignment: Alignment(drawn - 1, 0.62),
              child: const Icon(
                Icons.directions_car_filled_rounded,
                size: 104,
                color: Colors.white,
                shadows: [Shadow(color: Color(0xFFB05CFF), blurRadius: 34)],
              ),
            ),
            for (final (i, size) in const [20.0, 29.0, 40.0].indexed)
              Align(
                alignment: Alignment(0.3 + i * 0.16, -0.12 - i * 0.36),
                child: Opacity(
                  // One after another, once the car has stopped.
                  opacity: ((drawn - 0.7 - i * 0.1) * 10).clamp(0, 1),
                  child: Text(
                    'z',
                    style: BrandText.display(size: size, color: _colors.first),
                  ),
                ),
              ),
          ],
        ),
    icon: Icons.local_parking_rounded,
    title: 'Still parked',
    subtitle:
        'No drives in ${DateFormat('MMMM').format(today)} yet. Wake me up!',
    km: 0,
    stats: [
      const ('Drives', '0'),
      const ('Time', '0 min'),
      ('Days parked', '${today.day}'),
    ],
  );
}

class _Road extends CustomPainter {
  const _Road();

  @override
  void paint(Canvas canvas, Size size) {
    final line =
        Paint()
          ..color = const Color(0x59FFFFFF)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round;
    for (var x = 2.0; x < size.width; x += 30) {
      canvas.drawLine(
        Offset(x, size.height * 0.88),
        Offset(min(x + 15, size.width), size.height * 0.88),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_Road old) => false;
}

class _DayBars extends CustomPainter {
  const _DayBars(this.kmByDay, this.today, this.drawn);
  final List<double> kmByDay;
  final int today;
  final double drawn;

  @override
  void paint(Canvas canvas, Size size) {
    final most = kmByDay.reduce(max);
    final step = size.width / kmByDay.length;
    final width = step * 0.58;
    final shader = const LinearGradient(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      colors: MonthCard._colors,
    ).createShader(Offset.zero & size);
    for (final (i, km) in kmByDay.indexed) {
      final left = i * step + (step - width) / 2;
      RRect bar(double height) => RRect.fromRectAndRadius(
        Rect.fromLTWH(left, size.height - height, width, height),
        Radius.circular(width / 2),
      );
      if (km <= 0 || most <= 0) {
        // Days still to come are fainter.
        canvas.drawRRect(
          bar(width),
          Paint()..color = Color(i < today ? 0x40FFFFFF : 0x1AFFFFFF),
        );
        continue;
      }
      final height = max(width, (size.height - 8) * km / most * drawn);
      canvas.drawRRect(
        bar(height),
        Paint()
          ..shader = shader
          ..color = const Color(0x99FFFFFF)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawRRect(bar(height), Paint()..shader = shader);
    }
  }

  @override
  bool shouldRepaint(_DayBars old) =>
      old.drawn != drawn || old.kmByDay != kmByDay || old.today != today;
}
