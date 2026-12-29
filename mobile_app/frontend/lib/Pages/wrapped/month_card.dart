import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/dashboard/widgets/drive_starter.dart';
import 'package:vehnway/Pages/wrapped/wrapped_banner.dart';
import 'package:vehnway/Pages/wrapped/wrapped_card.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/car_avatar.dart';
import 'package:vehnway/Providers/imu_collection_controller.dart';
import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/models/month_summary.dart';
import 'package:vehnway/models/vehicle_model.dart';
import 'package:vehnway/utils/ist_date_time.dart';

/// Opens this month's card from the Drives list. Earlier months aren't shown.
class MonthBanner extends StatelessWidget {
  const MonthBanner({
    super.key,
    required this.drives,
    this.vehicle,
    this.now,
    this.padding = const EdgeInsets.only(top: 4, bottom: 14),
  });
  final List<Drive> drives;

  /// Space around the banner. The Drives summary sets its own.
  final EdgeInsets padding;

  /// The car shown when there are no drives yet.
  final Vehicle? vehicle;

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
      padding: padding,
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
                ? (progress) => ParkedCard(
                  today: month.today,
                  vehicle: vehicle,
                  progress: progress,
                )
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

  static const _colors = [Color(0xFF9BD8E6), Color(0xFF1F9DBA)];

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
  const ParkedCard({
    super.key,
    required this.today,
    this.vehicle,
    this.progress = 1,
  });
  final DateTime today;
  final Vehicle? vehicle;
  final double progress;

  static const _colors = [Color(0xFFA8C4CE), Color(0xFF2C7F96)];

  @override
  Widget build(BuildContext context) => WrappedLayout(
    progress: progress,
    colors: _colors,
    corner: DateFormat('MMMM yyyy').format(today),
    picture:
        (drawn) => Stack(
          children: [
            const Positioned.fill(child: CustomPaint(painter: _Ground())),
            Align(
              alignment: const Alignment(0, 0.9),
              child: Opacity(
                opacity: (drawn * 2).clamp(0, 1),
                child: Transform.scale(
                  scale: 0.9 + 0.1 * drawn,
                  alignment: Alignment.bottomCenter,
                  child: Image.asset(
                    vehicle == null
                        ? carAvatarOptions.first.asset
                        : CarAvatarStore.instance.optionFor(vehicle!).asset,
                    width: 236,
                    height: 142,
                    alignment: Alignment.bottomCenter,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              ),
            ),
            for (final (i, size) in const [20.0, 29.0, 40.0].indexed)
              Align(
                alignment: Alignment(0.42 + i * 0.16, -0.5 - i * 0.24),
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

/// Light on the ground under the car.
class _Ground extends CustomPainter {
  const _Ground();

  @override
  void paint(Canvas canvas, Size size) {
    final spot = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.87),
      width: size.width * 0.96,
      height: 54,
    );
    canvas.drawOval(
      spot,
      Paint()
        ..color = const Color(0x8C2C93AA)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20),
    );
  }

  @override
  bool shouldRepaint(_Ground old) => false;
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
