import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/calendar/year_card.dart';
import 'package:vehnway/Pages/calendar/year_grid.dart';
import 'package:vehnway/Pages/drive/drive_analyze_page.dart';
import 'package:vehnway/Pages/drive/drive_details_page.dart';
import 'package:vehnway/Pages/wrapped/wrapped_page.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/car_avatar.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/models/year_summary.dart';
import 'package:vehnway/utils/ist_date_time.dart';

/// The days someone drove, a year at a time. Only the calendar, until a day
/// is tapped. Tapping it again hides its drives.
class DrivingCalendarPage extends StatefulWidget {
  const DrivingCalendarPage({super.key, this.now});

  /// Set in tests.
  final DateTime? now;

  @override
  State<DrivingCalendarPage> createState() => _DrivingCalendarPageState();
}

class _DrivingCalendarPageState extends State<DrivingCalendarPage> {
  late final DateTime _today = widget.now ?? DateTime.now().toIst();
  late int _year = _today.year;
  DateTime? _picked;

  void _go(int years) => setState(() {
    _year += years;
    _picked = null;
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VehicleProvider>();
    final all = provider.drives;
    final year = YearSummary.of(all, _year, _today);
    final firstYear = all.fold(
      _today.year,
      (first, d) =>
          d.startTime.toIst().year < first ? d.startTime.toIst().year : first,
    );
    final day = _picked;
    final colors = GridColors.of(context);

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: BrandBackground(
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              MediaQuery.paddingOf(context).bottom + 28,
            ),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.arrow_back_rounded, color: AppColors.text),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Driving calendar',
                      style: BrandText.display(size: 24),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              GlassCard(
                radius: 24,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$_year',
                            style: BrandText.metric(size: 26),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Previous year',
                          onPressed: _year > firstYear ? () => _go(-1) : null,
                          icon: const Icon(Icons.chevron_left_rounded),
                          color: AppColors.text,
                          disabledColor: AppColors.borderStrong,
                        ),
                        IconButton(
                          tooltip: 'Next year',
                          onPressed: _year < _today.year ? () => _go(1) : null,
                          icon: const Icon(Icons.chevron_right_rounded),
                          color: AppColors.text,
                          disabledColor: AppColors.borderStrong,
                        ),
                      ],
                    ),
                    Text(
                      year.drives == 0
                          ? 'No drives yet'
                          : '${countOf(year.drives, 'drive')} on '
                              '${countOf(year.daysDriven, 'day')}  ·  '
                              '${year.km.toStringAsFixed(0)} km',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 16),
                    YearGrid(
                      year: year,
                      colors: colors,
                      selected: day,
                      onDay: (d) => setState(() => _picked = d),
                      onDayAgain: () => setState(() => _picked = null),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text('Less', style: _legend),
                        const SizedBox(width: 6),
                        for (var level = 0; level <= 4; level++)
                          Container(
                            width: 11,
                            height: 11,
                            margin: const EdgeInsets.symmetric(horizontal: 1.5),
                            decoration: BoxDecoration(
                              color: colors.level(level),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        const SizedBox(width: 6),
                        Text('More', style: _legend),
                      ],
                    ),
                  ],
                ),
              ),
              if (year.hasCard) ...[
                const SizedBox(height: 14),
                BrandButton(
                  label: 'Share as a card',
                  icon: Icons.ios_share_rounded,
                  onPressed:
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (_) => WrappedPage(
                                cards: [
                                  (p) => YearCard(year: year, progress: p),
                                ],
                              ),
                        ),
                      ),
                ),
              ],
              if (day != null) ..._day(day, year.byDay[day] ?? [], provider),
            ],
          ),
        ),
      ),
    );
  }

  TextStyle get _legend => TextStyle(color: AppColors.textMuted, fontSize: 11);

  List<Widget> _day(DateTime day, List<Drive> drives, VehicleProvider cars) => [
    Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
      child: Text(
        DateFormat('EEEE, d MMMM').format(day),
        style: TextStyle(
          color: AppColors.text,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    if (drives.isEmpty)
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          'No drives this day',
          style: TextStyle(color: AppColors.textMuted, fontSize: 13),
        ),
      ),
    for (final d in drives)
      DriveTile(
        drive: d,
        carName: switch (cars.vehicles
            .where((v) => v.id == d.vehicleId)
            .firstOrNull) {
          final car? => CarAvatarStore.instance.nameFor(car),
          null => null,
        },
        onTap:
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => DriveDetailsPage(drive: d)),
            ),
      ),
  ];
}
