import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/drive/drive_analyze_page.dart';
import 'package:vehnway/Pages/drive/drive_details_page.dart';
import 'package:vehnway/Pages/insights/insights_page.dart';
import 'package:vehnway/Pages/wrapped/month_card.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Widgets/brand/bento.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/brand/sub_page.dart';
import 'package:vehnway/Widgets/car_avatar.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/utils/ist_date_time.dart';

/// The Drives tab: a summary. Wrapped and Insights up top, the latest trips,
/// then this week's numbers. "Show all" opens the full lists.
class DrivesHub extends StatefulWidget {
  const DrivesHub({super.key});

  @override
  State<DrivesHub> createState() => _DrivesHubState();
}

const double _cardHeight = 112;

class _DrivesHubState extends State<DrivesHub>
    with AutomaticKeepAliveClientMixin {
  final _pager = PageController();
  int _page = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  void _allTrips() {
    final key = GlobalKey<DriveAnalyzePageState>();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => SubPage(
              title: 'Trips',
              action: IconButton(
                tooltip: 'Filter',
                onPressed: () => key.currentState?.showFilterSheet(),
                icon: Icon(Icons.tune_rounded, color: AppColors.text),
              ),
              child: DriveAnalyzePage(key: key),
            ),
      ),
    );
  }

  void _insights() => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => const SubPage(title: 'Insights', child: InsightsPage()),
    ),
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final provider = context.watch<VehicleProvider>();
    final drives = provider.drives;
    final week = _Week.of(drives);
    return StarRefreshIndicator(
      onRefresh: provider.loadDrives,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          // Both cards are the same height; the room below is for the
          // Wrapped card's glow, so it isn't cut off.
          SizedBox(
            height: _cardHeight + 26,
            child: PageView(
              controller: _pager,
              onPageChanged: (i) => setState(() => _page = i),
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 22),
                  child: MonthBanner(
                    drives: drives,
                    vehicle: provider.selectedVehicle,
                    padding: EdgeInsets.zero,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 22),
                  child: _InsightsBanner(week: week, onTap: _insights),
                ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 2; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _page ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color:
                        i == _page ? AppColors.heroTeal : AppColors.cardBorder,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
          SectionHeader('Trips', onShowAll: drives.isEmpty ? null : _allTrips),
          if (drives.isEmpty)
            GlassCard(
              radius: 20,
              child: Text(
                provider.isLoading
                    ? 'Loading your trips…'
                    : 'No trips yet. Tap play to start one.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 14),
              ),
            )
          else
            for (final d in drives.take(3))
              DriveTile(
                drive: d,
                carName: _carName(provider, d),
                onTap:
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DriveDetailsPage(drive: d),
                      ),
                    ),
              ),
          SectionHeader('Insights', onShowAll: _insights),
          _WeekBento(week: week, onTap: _insights),
        ],
      ),
    );
  }

  String? _carName(VehicleProvider p, Drive d) {
    final v = p.vehicles.where((v) => v.id == d.vehicleId).firstOrNull;
    return v != null ? CarAvatarStore.instance.nameFor(v) : null;
  }
}

/// This week (from Monday, India time) and last week, for the summary.
class _Week {
  _Week(this.km, this.drives, this.time, this.lastKm, this.days);
  final double km;
  final int drives;
  final Duration time;
  final double lastKm;

  /// Kilometres for each day, Monday first.
  final List<double> days;

  static _Week of(List<Drive> all) {
    final now = DateTime.now().toIst();
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final lastMonday = monday.subtract(const Duration(days: 7));
    var km = 0.0, lastKm = 0.0, n = 0;
    var time = Duration.zero;
    final days = List<double>.filled(7, 0);
    for (final d in all) {
      final t = d.startTime.toIst();
      if (!t.isBefore(monday)) {
        km += d.distance;
        n++;
        time += d.duration;
        days[(t.weekday - 1).clamp(0, 6)] += d.distance;
      } else if (!t.isBefore(lastMonday)) {
        lastKm += d.distance;
      }
    }
    return _Week(km, n, time, lastKm, days);
  }
}

String _km(double km) => km < 10 ? km.toStringAsFixed(1) : '${km.round()}';

String _time(Duration d) =>
    d.inHours > 0 ? '${d.inHours}h ${d.inMinutes % 60}m' : '${d.inMinutes}m';

class _InsightsBanner extends StatelessWidget {
  const _InsightsBanner({required this.week, required this.onTap});
  final _Week week;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final String line;
    if (week.drives == 0) {
      line = 'No drives yet this week';
    } else if (week.lastKm == 0) {
      line = '${_km(week.km)} km over ${week.drives} drives this week';
    } else {
      final diff = week.km - week.lastKm;
      line =
          '${_km(diff.abs())} km ${diff >= 0 ? 'more' : 'less'} than last week';
    }
    return BentoTile(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(20, 18, 18, 18),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Insights', style: BrandText.display(size: 24)),
                const SizedBox(height: 4),
                Text(
                  line,
                  maxLines: 2,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 92,
            height: 56,
            child: _Bars(values: week.days, filled: false),
          ),
        ],
      ),
    );
  }
}

class _WeekBento extends StatelessWidget {
  const _WeekBento({required this.week, required this.onTap});
  final _Week week;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget small(IconData icon, String label, String value) => BentoTile(
      height: 95,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.heroTeal),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
              ),
            ],
          ),
          const Spacer(),
          Text(
            value,
            style: BrandText.metric(size: 30, weight: FontWeight.w400),
          ),
        ],
      ),
    );
    return Row(
      children: [
        Expanded(
          flex: 11,
          child: BentoTile(
            filled: true,
            height: 200,
            onTap: onTap,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This week',
                  style: TextStyle(color: BentoTile.soft(true), fontSize: 13),
                ),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      _km(week.km),
                      style: BrandText.metric(
                        size: 44,
                        weight: FontWeight.w400,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'km',
                      style: TextStyle(
                        color: BentoTile.soft(true),
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(child: _Bars(values: week.days, filled: true)),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final d in 'MTWTFSS'.split(''))
                      Text(
                        d,
                        style: TextStyle(
                          color: BentoTile.soft(true),
                          fontSize: 10.5,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 9,
          child: Column(
            children: [
              small(Icons.route_rounded, 'Drives', '${week.drives}'),
              const SizedBox(height: 10),
              small(Icons.schedule_rounded, 'Driving time', _time(week.time)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Little bar chart, one bar a day.
class _Bars extends StatelessWidget {
  const _Bars({required this.values, required this.filled});
  final List<double> values;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final top = values.fold<double>(0, (a, b) => b > a ? b : a);
    final on = filled ? Colors.white : AppColors.heroTeal;
    final off =
        filled ? Colors.white.withValues(alpha: 0.18) : AppColors.cardBorder;
    return LayoutBuilder(
      builder:
          (context, box) => Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final v in values)
                Container(
                  width: (box.maxWidth / values.length) * 0.55,
                  height:
                      top == 0 || v == 0
                          ? 4
                          : (box.maxHeight * v / top).clamp(6, box.maxHeight),
                  decoration: BoxDecoration(
                    color: v == 0 ? off : on,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
    );
  }
}
