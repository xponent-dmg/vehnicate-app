import 'package:vehnway/Pages/wrapped/month_card.dart';
import 'package:vehnway/Pages/drive/drive_details_page.dart';
import 'package:vehnway/Widgets/car_avatar.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/brand/brand_sheet.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/models/drive_model.dart';
import 'package:intl/intl.dart';
import 'package:vehnway/utils/ist_date_time.dart';
import 'package:shimmer/shimmer.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/Widgets/drive_filter_sheet.dart';
import 'package:vehnway/Widgets/glass_lite_container.dart';

// Constants and Theme (consistent with ProfilePage)
class DriveAnalyzeConstants {
  // Colors
  // static const Color primaryBackground = Color(0xFF01010D);
  static Color get cardBackground => AppColors.background;
  static const Color accentTeal = AppColors.mutedTeal;
  static const Color lightTeal = AppColors.vividTeal;
  static const Color darkTeal = AppColors.deepTealAccent;
  static const Color dividerColor = Color(0x33B0A4AD);
  static const Color successGreen = AppColors.success;
  static const Color warningRed = AppColors.danger;

  // Text Styles
  static TextStyle get titleStyle => TextStyle(
    color: AppColors.text,
    fontSize: 24,
    fontWeight: FontWeight.w700,
  );

  static TextStyle get subtitleStyle => TextStyle(
    color: AppColors.ink.withValues(alpha: 0.7),
    fontSize: 16,
    fontWeight: FontWeight.w500,
  );

  static TextStyle get carNameStyle => TextStyle(
    color: AppColors.text,
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );

  static TextStyle get dateStyle => TextStyle(
    color: AppColors.ink.withValues(alpha: 0.7),
    fontSize: 12,
    fontWeight: FontWeight.w500,
  );

  static TextStyle get metricStyle => TextStyle(
    color: AppColors.text,
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );

  static TextStyle get scoreStyle => TextStyle(
    color: AppColors.text,
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );

  // Dimensions
  static const double cardRadius = 24;
  static const double horizontalPadding = 24.0;
}

class DriveAnalyzePage extends StatefulWidget {
  const DriveAnalyzePage({super.key});

  @override
  State<DriveAnalyzePage> createState() => DriveAnalyzePageState();
}

class DriveAnalyzePageState extends State<DriveAnalyzePage> {
  // Filter state
  int? _filterVehicleId;
  DateTime? _filterDate;
  RangeValues _filterDuration = const RangeValues(
    0,
    600,
  ); // 10 hours max default
  RangeValues _filterDistance = const RangeValues(0, 2000); // in km
  TimeOfDay? _filterStartTime;
  TimeOfDay? _filterEndTime;

  void showFilterSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return DriveFilterSheet(
          initialVehicleId: _filterVehicleId,
          initialDate: _filterDate,
          initialDuration: _filterDuration,
          initialDistance: _filterDistance,
          initialStartTime: _filterStartTime,
          initialEndTime: _filterEndTime,
          onApply: ({vehicleId, date, duration, distance, startTime, endTime}) {
            setState(() {
              _filterVehicleId = vehicleId;
              _filterDate = date;
              _filterDuration = duration ?? _filterDuration;
              _filterDistance = distance ?? _filterDistance;
              _filterStartTime = startTime;
              _filterEndTime = endTime;
            });
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: Consumer<VehicleProvider>(
                builder: (context, vehicleProvider, child) {
                  final rawDrives = vehicleProvider.drives;

                  final drives =
                      rawDrives.where((drive) {
                        if (_filterVehicleId != null &&
                            drive.vehicleId != _filterVehicleId) {
                          return false;
                        }

                        final driveStartIst = drive.startTime.toIst();
                        final driveEndIst = drive.endTime.toIst();

                        if (_filterDate != null) {
                          if (driveStartIst.year != _filterDate!.year ||
                              driveStartIst.month != _filterDate!.month ||
                              driveStartIst.day != _filterDate!.day) {
                            return false;
                          }
                        }

                        final durationMins =
                            drive.duration.inMinutes.toDouble();
                        if (durationMins < _filterDuration.start ||
                            durationMins > _filterDuration.end) {
                          return false;
                        }

                        if (drive.distance < _filterDistance.start ||
                            drive.distance > _filterDistance.end) {
                          return false;
                        }

                        if (_filterStartTime != null) {
                          if (driveStartIst.hour < _filterStartTime!.hour ||
                              (driveStartIst.hour == _filterStartTime!.hour &&
                                  driveStartIst.minute <
                                      _filterStartTime!.minute)) {
                            return false;
                          }
                        }

                        if (_filterEndTime != null) {
                          if (driveEndIst.hour > _filterEndTime!.hour ||
                              (driveEndIst.hour == _filterEndTime!.hour &&
                                  driveEndIst.minute >
                                      _filterEndTime!.minute)) {
                            return false;
                          }
                        }

                        return true;
                      }).toList();

                  if (!vehicleProvider.isLoading && drives.isEmpty) {
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final bottomNavigationOffset =
                            MediaQuery.paddingOf(context).bottom;
                        final visibleHeight = (constraints.maxHeight -
                                bottomNavigationOffset)
                            .clamp(0.0, constraints.maxHeight);

                        return ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 24.0),
                          children: [
                            SizedBox(
                              height: visibleHeight,
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.route_rounded,
                                      color: AppColors.ink.withValues(
                                        alpha: 0.54,
                                      ),
                                      size: 42,
                                    ),
                                    SizedBox(height: 14),
                                    Text(
                                      'Start a drive to see your analytics',
                                      style: TextStyle(
                                        color: AppColors.text,
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                    SizedBox(height: 8),
                                    Text(
                                      'Your drive stats and trends will appear here.',
                                      style: TextStyle(
                                        color: AppColors.ink.withValues(
                                          alpha: 0.7,
                                        ),
                                        fontSize: 14,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  }

                  return StarRefreshIndicator(
                    onRefresh: () async {
                      await vehicleProvider.loadDrives();
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        20,
                        4,
                        20,
                        MediaQuery.paddingOf(context).bottom + 24,
                      ),
                      children:
                          vehicleProvider.isLoading && rawDrives.isEmpty
                              ? [
                                for (var i = 0; i < 4; i++)
                                  _buildShimmerCard(context),
                              ]
                              : [
                                MonthBanner(
                                  drives: rawDrives,
                                  vehicle: vehicleProvider.selectedVehicle,
                                ),
                                ..._groupedDrives(
                                  context,
                                  drives,
                                  vehicleProvider,
                                ),
                              ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Drives grouped by month, newest first, each month with a small
  /// summary line.
  List<Widget> _groupedDrives(
    BuildContext context,
    List<Drive> drives,
    VehicleProvider provider,
  ) {
    final out = <Widget>[];
    final byMonth = <String, List<Drive>>{};
    for (final d in drives) {
      final key = DateFormat('MMMM yyyy').format(d.startTime.toIst());
      byMonth.putIfAbsent(key, () => []).add(d);
    }
    for (final entry in byMonth.entries) {
      final km = entry.value.fold<double>(0, (a, d) => a + d.distance);
      out.add(
        Padding(
          padding: EdgeInsets.fromLTRB(4, out.isEmpty ? 4 : 22, 4, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  entry.key,
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${entry.value.length} drives · ${km.toStringAsFixed(0)} km',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
      );
      for (final d in entry.value) {
        final v =
            provider.vehicles.where((v) => v.id == d.vehicleId).firstOrNull;
        out.add(
          DriveTile(
            drive: d,
            carName: v != null ? CarAvatarStore.instance.nameFor(v) : null,
            onTap:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => DriveDetailsPage(drive: d)),
                ),
          ),
        );
      }
    }
    return out;
  }

  Widget _buildShimmerCard(BuildContext context) {
    return GlassLiteContainer(
      margin: const EdgeInsets.only(bottom: 20),
      height: 130,
      backgroundColor: AppColors.darkGreyBackground,
      borderRadius: BorderRadius.circular(24),
      child: Shimmer.fromColors(
        baseColor: ShimmerConstants.shimmerBase,
        highlightColor: ShimmerConstants.shimmerHighlight,
        direction: ShimmerDirection.ttb,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(width: 10, color: AppColors.primary),
              ),
              Padding(
                padding: const EdgeInsets.only(
                  left: 48.0,
                  top: 20.0,
                  right: 60.0,
                  bottom: 12.0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    Container(
                      width: 100,
                      height: 18,
                      decoration: BoxDecoration(
                        color: ShimmerConstants.shimmerBase,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 140,
                      height: 14,
                      decoration: BoxDecoration(
                        color: ShimmerConstants.shimmerBase,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Container(
                          width: 60,
                          height: 18,
                          decoration: BoxDecoration(
                            color: ShimmerConstants.shimmerBase,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Container(
                          width: 60,
                          height: 18,
                          decoration: BoxDecoration(
                            color: ShimmerConstants.shimmerBase,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Positioned(
                right: 25,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Icon(
                    Icons.arrow_right_rounded,
                    color: AppColors.textMuted,
                    size: 30,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One drive in a list.
class DriveTile extends StatelessWidget {
  const DriveTile({
    super.key,
    required this.drive,
    required this.carName,
    required this.onTap,
  });
  final Drive drive;
  final String? carName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final start = drive.startTime.toIst();
    final end = drive.endTime.toIst();
    final mins = drive.duration.inMinutes;
    final dur = mins >= 60 ? '${mins ~/ 60}h ${mins % 60}m' : '${mins}m';
    final hours = drive.duration.inSeconds / 3600;
    final avg = hours > 0 ? drive.distance / hours : 0.0;
    final locked = !drive.processed;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        radius: 22,
        onTap: locked ? () => showProcessingSheet(context) : onTap,
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 52,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: AppColors.heroTeal.withValues(alpha: 0.10),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    DateFormat('d').format(start),
                    style: BrandText.metric(size: 20, weight: FontWeight.w500),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('EEE').format(start).toUpperCase(),
                    style: const TextStyle(
                      color: AppColors.heroTeal,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${DateFormat('HH:mm').format(start)} – ${DateFormat('HH:mm').format(end)}',
                    style: TextStyle(
                      color: AppColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      dur,
                      if (!locked) '${avg.toStringAsFixed(0)} km/h avg',
                      if (carName != null) carName!,
                    ].join('  ·  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (locked)
              const _ProcessingPill()
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    drive.distance.toStringAsFixed(1),
                    style: BrandText.metric(size: 22, weight: FontWeight.w400),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'km',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// A trip the server hasn't worked through yet can't be opened.
Future<void> showProcessingSheet(BuildContext context) => showBrandSheet(
  context,
  icon: Icons.hourglass_top_rounded,
  title: 'Still processing',
  message:
      'We are still working through this drive\'s readings. Its route, score '
      'and Ellars will show up here once that is done, so check back later.',
  primaryLabel: 'Got it',
);

class _ProcessingPill extends StatelessWidget {
  const _ProcessingPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: AppColors.heroTeal.withValues(alpha: 0.10),
        border: Border.all(color: AppColors.heroTeal.withValues(alpha: 0.25)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_clock_rounded, size: 14, color: AppColors.heroTeal),
          SizedBox(width: 5),
          Text(
            'Processing',
            style: TextStyle(
              color: AppColors.heroTeal,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
