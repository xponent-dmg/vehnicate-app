import 'package:vehnway/services/supabase/crew_service.dart';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/star_loader.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:h3_flutter/h3_flutter.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/dashboard/widgets/home_widgets.dart';
import 'package:vehnway/Pages/wrapped/wrapped_banner.dart';
import 'package:vehnway/Pages/wrapped/wrapped_card.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/car_avatar.dart';
import 'package:vehnway/config/config.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/models/trip_summary.dart';
import 'package:vehnway/models/vehicle_model.dart';
import 'package:vehnway/services/supabase/supabase_vehicle_service.dart';
import 'package:vehnway/services/supabase/trip_service.dart';
import 'package:vehnway/services/trip_summary_builder.dart';
import 'package:vehnway/utils/ist_date_time.dart';

/// One trip, laid out like the web dashboard's journey view: the route on a
/// map with the H3 cells and road events it passed, then speed, road-event
/// and IMU charts.
class DriveDetailsPage extends StatefulWidget {
  final Drive drive;

  const DriveDetailsPage({super.key, required this.drive});

  @override
  State<DriveDetailsPage> createState() => _DriveDetailsPageState();
}

class _DriveDetailsPageState extends State<DriveDetailsPage> {
  TripData? _data;
  TripSummary? _summary;
  bool _loading = true;
  Vehicle? _vehicle;
  final _mapKey = GlobalKey<_TripMapState>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = widget.drive;
    final provider = context.read<VehicleProvider>();
    _vehicle = provider.vehicles.where((v) => v.id == d.vehicleId).firstOrNull;
    final vehicleFuture =
        _vehicle != null
            ? Future.value(null)
            : SupabaseVehicleService()
                .getVehicleDetails(d.vehicleId)
                .catchError((_) => null);
    final data = await TripService().load(
      sessionId: d.tripId,
      vehicleId: d.vehicleId,
      start: d.startTime,
      end: d.endTime,
    );
    final vData = await vehicleFuture;
    if (!mounted) return;
    setState(() {
      _data = data;
      _summary = TripSummaryBuilder.build(
        gps: data.gps,
        start: d.startTime.add(data.shift).toIst(),
        end: d.endTime.add(data.shift).toIst(),
        savedKm: d.distance,
        // No events can also mean the trip hasn't been processed yet.
        roughSpots:
            data.events.isEmpty
                ? null
                : data.events.where((e) => e.severity >= _moderate).length,
        route: data.route,
      );
      if (vData != null) _vehicle = Vehicle.fromJson(vData);
      _loading = false;
    });
  }

  /// The crew this trip scores for: 1 km or more, ended this week (weeks
  /// start Monday, India time).
  static String? _countsFor(Drive d) {
    final crew = CrewService().current.value?.crew;
    if (crew == null || d.distance < 1) return null;
    final weekStart = crew.resetsAt.subtract(const Duration(days: 7));
    return d.endTime.isAfter(weekStart) && d.endTime.isBefore(crew.resetsAt)
        ? crew.name
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.drive;
    final shift = _data?.shift ?? Duration.zero;
    final tripStart = d.startTime.add(shift);
    final start = tripStart.toIst();
    final end = d.endTime.add(shift).toIst();
    final bottom = MediaQuery.paddingOf(context).bottom;
    final hours = d.duration.inMinutes / 60;
    final avgSpeed = hours > 0 ? d.distance / hours : 0.0;
    final events = _data?.events ?? const <TripEvent>[];
    final carName =
        _vehicle != null ? CarAvatarStore.instance.nameFor(_vehicle!) : null;

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 32),
          children: [
            Row(
              children: [
                _RoundButton(
                  icon: Icons.arrow_back_rounded,
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              DateFormat('EEE, d MMM yyyy').format(start),
              style: BrandText.display(size: 30),
            ),
            const SizedBox(height: 6),
            Text(
              [
                '${DateFormat('HH:mm').format(start)} – '
                    '${DateFormat('HH:mm').format(end)}',
                if (carName != null) carName,
                if (_vehicle != null && _vehicle!.registration.isNotEmpty)
                  _vehicle!.registration,
              ].join('  ·  '),
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
            if (_countsFor(d) case final crew?) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.groups_rounded,
                    size: 16,
                    color: AppColors.heroTeal,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Counts for $crew this week',
                    style: const TextStyle(
                      color: AppColors.heroTeal,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            _TripMapCard(mapKey: _mapKey, data: _data, loading: _loading),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.45,
              children: [
                StatTile(
                  icon: Icons.route_rounded,
                  label: 'Distance',
                  value: d.distance.toStringAsFixed(1),
                  unit: 'km',
                ),
                StatTile(
                  icon: Icons.schedule_rounded,
                  label: 'Duration',
                  value: _fmtDuration(d.duration),
                ),
                StatTile(
                  icon: Icons.speed_rounded,
                  label: 'Avg speed',
                  value: avgSpeed.toStringAsFixed(0),
                  unit: 'km/h',
                ),
                StatTile(
                  icon: Icons.warning_amber_rounded,
                  label: 'Road events',
                  value: _loading ? '–' : '${events.length}',
                ),
                StatTile(
                  icon: Icons.water_drop_outlined,
                  label: 'Liquid Ellar',
                  value: '${d.liquidEllar}',
                  iconColor: AppColors.heroTeal,
                ),
                StatTile(
                  icon: Icons.ac_unit_rounded,
                  label: 'Frozen Ellar',
                  value: '${d.frozenEllar}',
                  iconColor: AppColors.lightTeal,
                ),
              ],
            ),
            if (_summary case final summary?) ...[
              const SizedBox(height: 12),
              WrappedBanner(
                card: (p) => WrappedCard(trip: summary, progress: p),
                subtitle: 'Turn this trip into a card',
              ),
            ],
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: StarLoader()),
              ),
            if (_data != null) ...[
              if (_data!.speed.length > 2)
                _ChartCard(
                  title: 'Speed',
                  subtitle: 'km/h',
                  child: _SeriesChart(
                    series: _data!.speed,
                    colors: const [AppColors.heroTeal],
                    fill: true,
                    events: events,
                    start: tripStart,
                  ),
                ),
              if (events.isNotEmpty) ...[
                _ChartCard(
                  title: 'Road events',
                  subtitle: 'How rough each one was, across the trip',
                  child: _EventStrip(
                    events: events,
                    start: tripStart,
                    duration: d.duration,
                    onTap: (e) => _openEvent(e),
                  ),
                ),
              ],
              if (_data!.accel.length > 2)
                _ChartCard(
                  title: 'Acceleration',
                  subtitle: 'm/s²',
                  legend: const ['X', 'Y', 'Z'],
                  legendColors: _axisColors,
                  child: _SeriesChart(
                    series: _data!.accel,
                    colors: _axisColors,
                    events: events,
                    start: tripStart,
                  ),
                ),
              if (_data!.gyro.length > 2)
                _ChartCard(
                  title: 'Rotation',
                  subtitle: '°/s',
                  legend: const ['X', 'Y', 'Z'],
                  legendColors: _gyroColors,
                  child: _SeriesChart(
                    series: _data!.gyro,
                    colors: _gyroColors,
                    events: events,
                    start: tripStart,
                  ),
                ),
              if (events.isNotEmpty) ...[
                const SizedBox(height: 28),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'Roughest spots',
                    style: TextStyle(
                      color: AppColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                GlassCard(
                  radius: 22,
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, e)
                          in ([...events]..sort(
                            (a, b) => b.severity.compareTo(a.severity),
                          )).take(5).indexed) ...[
                        if (i > 0) Divider(height: 1, color: AppColors.border),
                        _EventRow(event: e, onTap: () => _openEvent(e)),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  void _openEvent(TripEvent e) {
    _mapKey.currentState?.focus(e.position);
    showEventSheet(context, e);
  }
}

const _axisColors = [Color(0xFFEF4444), Color(0xFF10B981), Color(0xFF3B82F6)];
const _gyroColors = [Color(0xFF2DD4BF), Color(0xFFFACC15), Color(0xFFF97316)];

String _fmtDuration(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60;
  return h > 0 ? '${h}h ${m}m' : '${d.inMinutes}m';
}

Color _sev(double p) => Color(severityArgb(p));

/// Road events below this are mild.
const _moderate = 0.3;

String _sevLabel(double p) =>
    p < _moderate
        ? 'Mild'
        : p < 0.6
        ? 'Moderate'
        : 'Rough';

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardFill,
      shape: CircleBorder(side: BorderSide(color: AppColors.border)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, size: 20, color: AppColors.text),
        ),
      ),
    );
  }
}

// ─── Map ────────────────────────────────────────────────────────────────────

class _TripMapCard extends StatelessWidget {
  const _TripMapCard({
    required this.mapKey,
    required this.data,
    required this.loading,
  });
  final GlobalKey<_TripMapState> mapKey;
  final TripData? data;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 340,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.cardBorder),
        color: AppColors.cardFill,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (data != null && data!.route.isNotEmpty)
            TripMap(key: mapKey, data: data!)
          else
            Center(
              child:
                  loading
                      ? const StarLoader()
                      : Text(
                        'No route recorded for this trip',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
            ),
          if (data != null && data!.route.isNotEmpty) ...[
            Positioned(
              top: 12,
              right: 12,
              child: _RoundButton(
                icon: Icons.open_in_full_rounded,
                onTap:
                    () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => _FullMapPage(data: data!),
                      ),
                    ),
              ),
            ),
            const Positioned(left: 12, bottom: 12, child: _SeverityLegend()),
          ],
        ],
      ),
    );
  }
}

class _FullMapPage extends StatelessWidget {
  const _FullMapPage({required this.data});
  final TripData data;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          TripMap(data: data),
          Positioned(
            top: 0,
            left: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _RoundButton(
                  icon: Icons.close_rounded,
                  onTap: () => Navigator.pop(context),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            bottom: 16 + MediaQuery.paddingOf(context).bottom,
            child: const _SeverityLegend(),
          ),
        ],
      ),
    );
  }
}

class _SeverityLegend extends StatelessWidget {
  const _SeverityLegend();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.cardFill.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Smooth',
            style: TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
          const SizedBox(width: 8),
          Container(
            width: 64,
            height: 6,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              gradient: LinearGradient(
                colors: [
                  for (final p in [0.0, 0.25, 0.4, 0.6, 1.0]) _sev(p),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Rough',
            style: TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class TripMap extends StatefulWidget {
  const TripMap({super.key, required this.data});
  final TripData data;

  @override
  State<TripMap> createState() => _TripMapState();
}

class _TripMapState extends State<TripMap> {
  final _controller = MapController();
  late final List<Polygon> _hexes = _buildHexes();
  final _hitNotifier = ValueNotifier<LayerHitResult<TripEvent>?>(null);

  static H3? _h3;

  List<Polygon> _buildHexes() {
    try {
      _h3 ??= const H3Factory().load() as H3;
    } catch (_) {
      return [];
    }
    final out = <Polygon>[];
    for (final c in widget.data.cells) {
      try {
        final idx = BigInt.parse(c, radix: 16);
        final pts = [
          for (final g in _h3!.cellToBoundary(idx)) LatLng(g.lat, g.lon),
        ];
        out.add(
          Polygon(
            points: pts,
            color: const Color(0xFF3B82F6).withValues(alpha: 0.16),
            borderColor: const Color(0xFF4A71B0).withValues(alpha: 0.6),
            borderStrokeWidth: 1.2,
          ),
        );
      } catch (_) {}
    }
    return out;
  }

  void focus(LatLng p) {
    try {
      _controller.move(p, math.max(_controller.camera.zoom, 16));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.data.route;
    final light = AppColors.isLight;
    final fit =
        route.length > 1
            ? CameraFit.coordinates(
              coordinates: route,
              padding: const EdgeInsets.fromLTRB(36, 56, 36, 56),
              maxZoom: 16,
            )
            : null;

    return FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: route.first,
        initialZoom: 14,
        initialCameraFit: fit,
        backgroundColor:
            light ? const Color(0xFFF2F2F5) : const Color(0xFF0B0B0E),
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate:
              'https://{s}.basemaps.cartocdn.com/${light ? 'light_all' : 'dark_all'}/{z}/{x}/{y}{r}.png?key=${Config.cartoBasemapsApiKey}',
          subdomains: const ['a', 'b', 'c', 'd'],
          retinaMode: RetinaMode.isHighDensity(context),
          userAgentPackageName: 'com.vehnway.app',
        ),
        if (_hexes.isNotEmpty) PolygonLayer(polygons: _hexes),
        PolylineLayer(
          polylines: [
            for (final part in widget.data.routeParts)
              Polyline(
                points: part,
                strokeWidth: 9,
                color: const Color(0xFF0A2A35).withValues(alpha: 0.55),
              ),
            for (final part in widget.data.routeParts)
              Polyline(
                points: part,
                strokeWidth: 4.5,
                color: AppColors.brandTealSoft,
              ),
          ],
        ),
        CircleLayer(
          circles: [
            for (final p in widget.data.cellPoints)
              CircleMarker(
                point: p.position,
                radius: 2.5,
                color: _sev(p.parameter).withValues(alpha: 0.85),
              ),
          ],
        ),
        GestureDetector(
          onTap: () {
            final hit = _hitNotifier.value;
            if (hit != null && hit.hitValues.isNotEmpty) {
              showEventSheet(context, hit.hitValues.first);
            }
          },
          child: CircleLayer<TripEvent>(
            hitNotifier: _hitNotifier,
            circles: [
              for (final e in widget.data.events)
                CircleMarker<TripEvent>(
                  point: e.position,
                  radius: 6,
                  color: _sev(e.severity),
                  borderColor: Colors.white,
                  borderStrokeWidth: 1.5,
                  hitValue: e,
                ),
            ],
          ),
        ),
        if (route.length > 1)
          MarkerLayer(
            markers: [
              _pin(route.first, const Color(0xFF22C55E), 'START'),
              _pin(route.last, const Color(0xFFEF4444), 'END'),
            ],
          ),
      ],
    );
  }

  Marker _pin(LatLng p, Color c, String label) => Marker(
    point: p,
    width: 56,
    height: 24,
    child: Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}

void showEventSheet(BuildContext context, TripEvent e) {
  final when = e.start?.toIst();
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.cardFill,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder:
        (_) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: _sev(e.severity),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${_sevLabel(e.severity)} bump',
                      style: BrandText.display(size: 22),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _kv(
                  'Time',
                  when != null ? DateFormat('HH:mm:ss').format(when) : '–',
                ),
                if (e.speedMps != null)
                  _kv(
                    'Speed',
                    '${(e.speedMps! * 3.6).toStringAsFixed(0)} km/h',
                  ),
                _kv('Direction', e.label),
                _kv('Severity', '${(e.severity * 100).round()} / 100'),
                for (final m in e.metrics.entries)
                  if (m.value != null) _kv(m.key, m.value!.toStringAsFixed(2)),
                _kv(
                  'Location',
                  '${e.position.latitude.toStringAsFixed(5)}, '
                      '${e.position.longitude.toStringAsFixed(5)}',
                ),
              ],
            ),
          ),
        ),
  );
}

Widget _kv(String k, String v) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 5),
  child: Row(
    children: [
      Expanded(child: Text(k, style: TextStyle(color: AppColors.textMuted))),
      Text(
        v,
        style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w500),
      ),
    ],
  ),
);

// ─── Charts ─────────────────────────────────────────────────────────────────

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.child,
    this.subtitle,
    this.legend,
    this.legendColors,
  });
  final String title;
  final String? subtitle;
  final Widget child;
  final List<String>? legend;
  final List<Color>? legendColors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GlassCard(
        radius: 22,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      subtitle!,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
                if (legend != null) ...[
                  const Spacer(),
                  for (var i = 0; i < legend!.length; i++) ...[
                    const SizedBox(width: 10),
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: legendColors![i],
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      legend![i],
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(height: 170, child: child),
          ],
        ),
      ),
    );
  }
}

String _clock(double secs, DateTime start) => DateFormat(
  'HH:mm',
).format(start.add(Duration(milliseconds: (secs * 1000).round())).toIst());

class _SeriesChart extends StatelessWidget {
  const _SeriesChart({
    required this.series,
    required this.colors,
    required this.events,
    required this.start,
    this.fill = false,
  });
  final List<TripSample> series;
  final List<Color> colors;
  final List<TripEvent> events;
  final DateTime start;
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final minX = series.first.t, maxX = series.last.t;
    final span = math.max(1.0, maxX - minX);
    final bands = <VerticalRangeAnnotation>[];
    // Only the roughest few, or long trips turn into a solid wash.
    final marked = ([...events]
      ..sort((a, b) => b.severity.compareTo(a.severity))).take(30);
    for (final e in marked) {
      if (e.start == null) continue;
      final x1 = e.start!.difference(start).inMilliseconds / 1000;
      final x2 =
          e.end != null
              ? e.end!.difference(start).inMilliseconds / 1000
              : x1 + 1;
      if (x2 < minX || x1 > maxX) continue;
      // Keep very short events visible.
      final w = math.max(x2 - x1, span / 250);
      bands.add(
        VerticalRangeAnnotation(
          x1: x1,
          x2: x1 + w,
          color: _sev(e.severity).withValues(alpha: 0.28),
        ),
      );
    }

    return LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        clipData: const FlClipData.all(),
        rangeAnnotations: RangeAnnotations(verticalRangeAnnotations: bands),
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine:
              (_) => FlLine(color: AppColors.border, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 34,
              getTitlesWidget:
                  (v, meta) =>
                      v == meta.max || v == meta.min
                          ? const SizedBox.shrink()
                          : Text(
                            v.abs() >= 10
                                ? v.toStringAsFixed(0)
                                : v.toStringAsFixed(1),
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 10,
                            ),
                          ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              interval: span / 3,
              getTitlesWidget:
                  (v, meta) =>
                      v == meta.max
                          ? const SizedBox.shrink()
                          : Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              _clock(v, start),
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 10,
                              ),
                            ),
                          ),
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.cardFill,
            getTooltipItems:
                (spots) => [
                  for (final s in spots)
                    LineTooltipItem(
                      s.barIndex == 0
                          ? '${_clock(s.x, start)}  ${s.y.toStringAsFixed(1)}'
                          : s.y.toStringAsFixed(1),
                      TextStyle(color: colors[s.barIndex], fontSize: 11),
                    ),
                ],
          ),
        ),
        lineBarsData: [
          for (var i = 0; i < colors.length; i++)
            LineChartBarData(
              spots: [for (final s in series) FlSpot(s.t, s.values[i])],
              color: colors[i],
              barWidth: fill ? 2 : 1.4,
              isCurved: true,
              curveSmoothness: 0.15,
              preventCurveOverShooting: true,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: fill,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    colors[i].withValues(alpha: 0.35),
                    colors[i].withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Each road event as a bar placed at its time in the trip; height and
/// colour show how rough it was.
class _EventStrip extends StatelessWidget {
  const _EventStrip({
    required this.events,
    required this.start,
    required this.duration,
    required this.onTap,
  });
  final List<TripEvent> events;
  final DateTime start;
  final Duration duration;
  final ValueChanged<TripEvent> onTap;

  @override
  Widget build(BuildContext context) {
    final total = math.max(1, duration.inMilliseconds);
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth, h = c.maxHeight - 22;
        double xOf(TripEvent e) {
          final ms = e.start?.difference(start).inMilliseconds ?? 0;
          return (ms / total).clamp(0.0, 1.0) * (w - 6);
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            TripEvent? best;
            var bestD = double.infinity;
            for (final e in events) {
              final dx = (xOf(e) - d.localPosition.dx).abs();
              if (dx < bestD) {
                bestD = dx;
                best = e;
              }
            }
            if (best != null && bestD < 24) onTap(best);
          },
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: h,
                child: Container(height: 1, color: AppColors.border),
              ),
              for (final e in events)
                Positioned(
                  left: xOf(e),
                  top: h - (0.15 + 0.85 * e.severity) * h,
                  child: Container(
                    width: 4,
                    height: (0.15 + 0.85 * e.severity) * h,
                    decoration: BoxDecoration(
                      color: _sev(e.severity),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < 4; i++)
                      Text(
                        DateFormat('HH:mm').format(
                          start
                              .add(
                                Duration(milliseconds: (total * i / 3).round()),
                              )
                              .toIst(),
                        ),
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.onTap});
  final TripEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final when = event.start?.toIst();
    final c = _sev(event.severity);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${_sevLabel(event.severity)} bump'
                '${event.speedMps != null ? ' at ${(event.speedMps! * 3.6).toStringAsFixed(0)} km/h' : ''}',
                style: TextStyle(color: AppColors.text, fontSize: 14),
              ),
            ),
            Text(
              when != null ? DateFormat('HH:mm').format(when) : '',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textMuted,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}
