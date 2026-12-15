import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/dashboard/widgets/home_widgets.dart';
import 'package:vehnway/Pages/insights/insights_widgets.dart';
import 'package:vehnway/Pages/insights/leaderboard_section.dart';
import 'package:vehnway/Pages/insights/road_map_page.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/services/supabase/insights_service.dart';
import 'package:vehnway/utils/ist_date_time.dart';

enum _Section { overview, rewards, roads, leaderboard }

/// Insights tab: analytics over time, rewards, road map and leaderboard,
/// all for the signed-in user's own vehicles.
class InsightsPage extends StatefulWidget {
  const InsightsPage({super.key});

  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends State<InsightsPage>
    with AutomaticKeepAliveClientMixin {
  _Section _section = _Section.overview;
  List<Drive>? _trips;
  String _loadedFor = '';

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ids = context.watch<VehicleProvider>().vehicles.map((v) => v.id);
    final key = ids.join(',');
    if (key != _loadedFor) {
      _loadedFor = key;
      _load();
    }
  }

  Future<void> _load() async {
    final ids = context.read<VehicleProvider>().vehicles.map((v) => v.id);
    final trips = await InsightsService().tripsForVehicles(ids.toList());
    if (mounted) setState(() => _trips = trips);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: PillSelector<_Section>(
            options: const [
              (_Section.overview, 'Overview'),
              (_Section.rewards, 'Rewards'),
              (_Section.roads, 'Roads'),
              (_Section.leaderboard, 'Leaderboard'),
            ],
            selected: _section,
            onChanged: (s) => setState(() => _section = s),
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: KeyedSubtree(key: ValueKey(_section), child: _body()),
          ),
        ),
      ],
    );
  }

  Widget _body() {
    if (_section == _Section.leaderboard) return const LeaderboardSection();
    if (_section == _Section.roads) return const _RoadsSection();
    final trips = _trips;
    if (trips == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      color: AppColors.brandPink,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
        children: [
          if (_section == _Section.overview) _Overview(trips: trips),
          if (_section == _Section.rewards) _Rewards(trips: trips),
        ],
      ),
    );
  }
}

// ─── Overview ────────────────────────────────────────────────────────────────

enum _Range { week, month, quarter, year }

enum _Metric { hours, distance, drives }

class _Bucket {
  _Bucket(this.start, this.label);
  final DateTime start;
  final String label;
  double hours = 0, km = 0, drives = 0;
}

List<_Bucket> _bucketize(List<Drive> trips, _Range range) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final buckets = <_Bucket>[];
  switch (range) {
    case _Range.week:
    case _Range.month:
      final n = range == _Range.week ? 7 : 30;
      for (var i = n - 1; i >= 0; i--) {
        final d = today.subtract(Duration(days: i));
        buckets.add(
          _Bucket(
            d,
            range == _Range.week
                ? DateFormat('E').format(d).substring(0, 1)
                : DateFormat('d MMM').format(d),
          ),
        );
      }
    case _Range.quarter:
      final monday = today.subtract(Duration(days: today.weekday - 1));
      for (var i = 12; i >= 0; i--) {
        final d = monday.subtract(Duration(days: 7 * i));
        buckets.add(_Bucket(d, DateFormat('d MMM').format(d)));
      }
    case _Range.year:
      for (var i = 11; i >= 0; i--) {
        final d = DateTime(today.year, today.month - i);
        buckets.add(_Bucket(d, DateFormat('MMM').format(d)));
      }
  }
  for (final t in trips) {
    final s = t.startTime.toIst();
    for (var i = buckets.length - 1; i >= 0; i--) {
      if (!s.isBefore(buckets[i].start)) {
        final b = buckets[i];
        b.hours += t.duration.inSeconds / 3600;
        b.km += t.distance;
        b.drives += 1;
        break;
      }
    }
  }
  return buckets;
}

class _Overview extends StatefulWidget {
  const _Overview({required this.trips});
  final List<Drive> trips;

  @override
  State<_Overview> createState() => _OverviewState();
}

class _OverviewState extends State<_Overview> {
  _Range _range = _Range.week;
  _Metric _metric = _Metric.distance;

  @override
  Widget build(BuildContext context) {
    final trips = widget.trips;
    final buckets = _bucketize(trips, _range);
    final from = buckets.first.start;
    final inRange =
        trips.where((t) => !t.startTime.toIst().isBefore(from)).toList();

    final values = [
      for (final b in buckets)
        switch (_metric) {
          _Metric.hours => b.hours,
          _Metric.distance => b.km,
          _Metric.drives => b.drives,
        },
    ];
    final total = values.fold<double>(0, (a, v) => a + v);
    final (String totalText, String unit) = switch (_metric) {
      _Metric.hours => (
        formatDuration(Duration(seconds: (total * 3600).round())),
        '',
      ),
      _Metric.distance => (total.toStringAsFixed(1), 'km'),
      _Metric.drives => (total.toStringAsFixed(0), 'drives'),
    };

    final rangeTime = inRange.fold<Duration>(
      Duration.zero,
      (a, t) => a + t.duration,
    );
    final rangeEllars = inRange.fold<int>(
      0,
      (a, t) => a + t.liquidEllar + t.frozenEllar,
    );
    final rangeDefects = inRange.fold<int>(0, (a, t) => a + t.roadDefects);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        PillSelector<_Range>(
          options: const [
            (_Range.week, '7D'),
            (_Range.month, '1M'),
            (_Range.quarter, '3M'),
            (_Range.year, '1Y'),
          ],
          selected: _range,
          onChanged: (r) => setState(() => _range = r),
        ),
        const SizedBox(height: 10),
        // ── Activity chart ──────────────────────────────────────────
        GlassCard(
          radius: 22,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.bar_chart_rounded,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 7),
                  const Text(
                    'Activity',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                  const Spacer(),
                  _MetricToggle(
                    selected: _metric,
                    onChanged: (m) => setState(() => _metric = m),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(totalText, style: BrandText.metric(size: 40)),
                  if (unit.isNotEmpty) ...[
                    const SizedBox(width: 5),
                    Text(
                      unit,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              PillBarChart(values: values, height: 96),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final i in _labelIndexes(buckets.length))
                    Text(
                      buckets[i].label,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: StatTile(
                icon: Icons.schedule_rounded,
                label: 'Driving time',
                value: formatDuration(rangeTime),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatTile(
                icon: Icons.directions_car_filled_outlined,
                label: 'Drives',
                value: '${inRange.length}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: StatTile(
                icon: Icons.toll_rounded,
                iconColor: AppColors.heroPink,
                label: 'Ellars earned',
                value: '$rangeEllars',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatTile(
                icon: Icons.warning_amber_rounded,
                iconColor: const Color(0xFFFACC15),
                label: 'Road defects',
                value: '$rangeDefects',
              ),
            ),
          ],
        ),
        const InsightHeading('Driving habits'),
        _Habits(trips: trips),
      ],
    );
  }

  List<int> _labelIndexes(int n) {
    if (n <= 7) return List.generate(n, (i) => i);
    return [0, n ~/ 3, (2 * n) ~/ 3, n - 1];
  }
}

class _MetricToggle extends StatelessWidget {
  const _MetricToggle({required this.selected, required this.onChanged});
  final _Metric selected;
  final ValueChanged<_Metric> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget item(_Metric m, String label) {
      final active = m == selected;
      return GestureDetector(
        onTap: () => onChanged(m),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: active ? AppColors.heroPink : AppColors.textMuted,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        item(_Metric.distance, 'Km'),
        item(_Metric.hours, 'Hours'),
        item(_Metric.drives, 'Drives'),
      ],
    );
  }
}

class _Habits extends StatelessWidget {
  const _Habits({required this.trips});
  final List<Drive> trips;

  @override
  Widget build(BuildContext context) {
    if (trips.isEmpty) {
      return const GlassCard(
        radius: 20,
        padding: EdgeInsets.all(18),
        child: Text(
          'Your habits show up here after your first drive.',
          style: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
        ),
      );
    }
    final totalTime = trips.fold<Duration>(
      Duration.zero,
      (a, t) => a + t.duration,
    );
    final totalKm = trips.fold<double>(0, (a, t) => a + t.distance);
    final longest = trips.reduce((a, b) => a.distance >= b.distance ? a : b);
    final byDay = <int, int>{};
    for (final t in trips) {
      final wd = t.startTime.toIst().weekday;
      byDay[wd] = (byDay[wd] ?? 0) + 1;
    }
    final topDay =
        byDay.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    final dayName = DateFormat('EEEE').format(DateTime(2024, 1, topDay));

    return GlassCard(
      radius: 22,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          InsightRow(
            icon: Icons.timer_outlined,
            label: 'Average drive',
            value: formatDuration(
              Duration(seconds: totalTime.inSeconds ~/ trips.length),
            ),
          ),
          InsightRow(
            icon: Icons.straighten_rounded,
            label: 'Average distance',
            value: '${(totalKm / trips.length).toStringAsFixed(1)} km',
          ),
          InsightRow(
            icon: Icons.emoji_events_outlined,
            label: 'Longest drive',
            value: '${longest.distance.toStringAsFixed(1)} km',
          ),
          InsightRow(
            icon: Icons.calendar_today_rounded,
            label: 'Most active day',
            value: dayName,
          ),
        ],
      ),
    );
  }
}

// ─── Rewards ─────────────────────────────────────────────────────────────────

enum _TrendRange { d7, d30, d90, all }

class _Rewards extends StatefulWidget {
  const _Rewards({required this.trips});
  final List<Drive> trips;

  @override
  State<_Rewards> createState() => _RewardsState();
}

class _RewardsState extends State<_Rewards> {
  _TrendRange _range = _TrendRange.d30;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>().currentUser;
    final rps = user?.rpsScore;

    final days = switch (_range) {
      _TrendRange.d7 => 7,
      _TrendRange.d30 => 30,
      _TrendRange.d90 => 90,
      _TrendRange.all => null,
    };
    final cutoff =
        days == null ? null : DateTime.now().subtract(Duration(days: days));
    final trend =
        widget.trips
            .where((t) => cutoff == null || t.startTime.isAfter(cutoff))
            .toList()
            .reversed
            .toList();
    final liquidSpots = <FlSpot>[const FlSpot(0, 0)];
    final frozenSpots = <FlSpot>[const FlSpot(0, 0)];
    var l = 0.0, f = 0.0;
    for (var i = 0; i < trend.length; i++) {
      l += trend[i].liquidEllar;
      f += trend[i].frozenEllar;
      liquidSpots.add(FlSpot(i + 1.0, l));
      frozenSpots.add(FlSpot(i + 1.0, f));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        // ── RPS score ───────────────────────────────────────────────
        GlassCard(
          radius: 24,
          glow: true,
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.speed_rounded,
                    size: 16,
                    color: AppColors.heroPink,
                  ),
                  SizedBox(width: 7),
                  Text(
                    'RPS score',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              rps == null
                  ? Text(
                    'Not yet',
                    style: BrandText.metric(
                      size: 40,
                      color: AppColors.textMuted,
                    ),
                  )
                  : ShaderMask(
                    shaderCallback: AppGradients.heroText.createShader,
                    child: Text(
                      '$rps',
                      style: BrandText.metric(size: 64, color: Colors.white),
                    ),
                  ),
              const SizedBox(height: 6),
              Text(
                rps == null
                    ? 'Your score appears once your drives are processed.'
                    : 'Based on your processed drives.',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: StatTile(
                icon: Icons.water_drop_outlined,
                iconColor: AppColors.heroPink,
                label: 'Liquid Ellar',
                value: '${user?.liquidEllar ?? 0}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatTile(
                icon: Icons.ac_unit_rounded,
                iconColor: AppColors.lightPurple,
                label: 'Frozen Ellar',
                value: '${user?.frozenEllar ?? 0}',
              ),
            ),
          ],
        ),
        const InsightHeading('Ellars over time'),
        PillSelector<_TrendRange>(
          options: const [
            (_TrendRange.d7, '7D'),
            (_TrendRange.d30, '30D'),
            (_TrendRange.d90, '90D'),
            (_TrendRange.all, 'All'),
          ],
          selected: _range,
          onChanged: (r) => setState(() => _range = r),
        ),
        const SizedBox(height: 10),
        GlassCard(
          radius: 22,
          padding: const EdgeInsets.fromLTRB(12, 18, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 170,
                child:
                    trend.isEmpty
                        ? const Center(
                          child: Text(
                            'No drives in this period.',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        )
                        : LineChart(
                          LineChartData(
                            minY: 0,
                            gridData: FlGridData(
                              drawVerticalLine: false,
                              getDrawingHorizontalLine:
                                  (_) => FlLine(
                                    color: Colors.white.withValues(alpha: 0.05),
                                    strokeWidth: 1,
                                  ),
                            ),
                            borderData: FlBorderData(show: false),
                            titlesData: const FlTitlesData(show: false),
                            lineTouchData: const LineTouchData(enabled: false),
                            lineBarsData: [
                              _line(liquidSpots, AppColors.heroPink),
                              _line(frozenSpots, AppColors.lightPurple),
                            ],
                          ),
                        ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const SizedBox(width: 4),
                  _LegendDot(color: AppColors.heroPink, label: 'Liquid'),
                  const SizedBox(width: 16),
                  _LegendDot(color: AppColors.lightPurple, label: 'Frozen'),
                  const Spacer(),
                  Text(
                    '${trend.length} drives',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  LineChartBarData _line(List<FlSpot> spots, Color color) => LineChartBarData(
    spots: spots,
    isCurved: true,
    preventCurveOverShooting: true,
    color: color,
    barWidth: 2.5,
    dotData: const FlDotData(show: false),
    belowBarData: BarAreaData(
      show: true,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: 0.25), color.withValues(alpha: 0)],
      ),
    ),
  );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
      ),
    ],
  );
}

// ─── Roads ───────────────────────────────────────────────────────────────────

class _RoadsSection extends StatelessWidget {
  const _RoadsSection();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
      children: [
        GlassCard(
          radius: 24,
          padding: EdgeInsets.zero,
          onTap:
              () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const RoadMapPage())),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(
                height: 260,
                child: IgnorePointer(child: RoadMapView(preview: true)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Road quality map',
                            style: BrandText.display(size: 22),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Bumps and potholes found by everyone driving with vehnWay.',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppGradients.cta,
                      ),
                      child: const Icon(
                        Icons.open_in_full_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const GlassCard(
          radius: 20,
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'How to read it',
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              SizedBox(height: 10),
              BumpLegend(),
              SizedBox(height: 10),
              Text(
                'Each dot is a stretch of road about 170 m across. Zoom in to load the dots for that area, and tap one for details.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
