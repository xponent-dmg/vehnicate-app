import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:vehnway/Pages/insights/insights_widgets.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/config/config.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/services/supabase/insights_service.dart';

/// Full-screen public road quality map.
class RoadMapPage extends StatelessWidget {
  const RoadMapPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: RoadMapView()),
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 170,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xE6000000), Color(0x00000000)],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    _CircleBtn(
                      icon: Icons.arrow_back_rounded,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 12),
                    Text('Road quality', style: BrandText.display(size: 24)),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24 + MediaQuery.of(context).padding.bottom,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                color: const Color(0xEE16161A),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: const BumpLegend(),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xEE16161A),
    shape: const CircleBorder(side: BorderSide(color: AppColors.cardBorder)),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(11),
        child: Icon(icon, color: AppColors.text, size: 22),
      ),
    ),
  );
}

/// "Least bumpy → most bumpy" gradient bar.
class BumpLegend extends StatelessWidget {
  const BumpLegend({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 8,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            gradient: LinearGradient(
              colors: [for (var i = 0; i <= 6; i++) bumpColor(i / 6)],
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Smooth',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            Text(
              'Very bumpy',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ],
    );
  }
}

/// Dark map with road-quality dots loaded for the visible area.
class RoadMapView extends StatefulWidget {
  const RoadMapView({super.key, this.preview = false});
  final bool preview;

  @override
  State<RoadMapView> createState() => _RoadMapViewState();
}

class _RoadMapViewState extends State<RoadMapView> {
  static const _fallback = LatLng(13.0405, 80.2337); // Chennai
  static const _minZoom = 12.0;

  final _map = MapController();
  final LayerHitNotifier<RoadCell> _hit = ValueNotifier(null);
  LatLng? _center;
  List<RoadCell> _cells = const [];
  bool _loading = false;
  bool _tooFar = false;
  Timer? _debounce;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _hit.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    LatLng center = _fallback;
    try {
      final pos = await Geolocator.getLastKnownPosition();
      if (pos != null) center = LatLng(pos.latitude, pos.longitude);
    } catch (_) {}
    if (!mounted) return;
    setState(() => _center = center);
  }

  void _scheduleLoad() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _load);
  }

  Future<void> _load() async {
    final cam = _map.camera;
    if (cam.zoom < _minZoom) {
      setState(() {
        _tooFar = true;
        _cells = const [];
      });
      return;
    }
    final b = cam.visibleBounds;
    final id = ++_requestId;
    setState(() {
      _tooFar = false;
      _loading = true;
    });
    final cells = await InsightsService().roadCells(
      south: b.south,
      west: b.west,
      north: b.north,
      east: b.east,
    );
    if (!mounted || id != _requestId) return;
    setState(() {
      _cells = cells;
      _loading = false;
    });
  }

  void _showCell(RoadCell c) {
    final pct = (c.intensity.clamp(0, 1) * 100).round();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF16161A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder:
          (_) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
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
                          color: bumpColor(c.intensity),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _describe(c.intensity),
                        style: BrandText.display(size: 24),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  InsightRow(
                    icon: Icons.waves_rounded,
                    label: 'Intensity',
                    value: '$pct / 100',
                  ),
                  InsightRow(
                    icon: Icons.repeat_rounded,
                    label: 'Times driven over',
                    value: '${c.passes}',
                  ),
                  if (c.confidence > 0)
                    InsightRow(
                      icon: Icons.verified_outlined,
                      label: 'Confidence',
                      value: '${c.confidence.round()}%',
                    ),
                  if (c.lastConfirmed != null)
                    InsightRow(
                      icon: Icons.history_rounded,
                      label: 'Last confirmed',
                      value: DateFormat(
                        'd MMM yyyy',
                      ).format(c.lastConfirmed!.toLocal()),
                    ),
                ],
              ),
            ),
          ),
    );
  }

  String _describe(double t) {
    if (t < 0.25) return 'Smooth';
    if (t < 0.5) return 'A little bumpy';
    if (t < 0.75) return 'Bumpy';
    return 'Very bumpy';
  }

  @override
  Widget build(BuildContext context) {
    final center = _center;
    if (center == null) {
      return const ColoredBox(
        color: Color(0xFF0B0B0E),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Stack(
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: center,
            initialZoom: widget.preview ? 13.5 : 14,
            minZoom: 4,
            maxZoom: 18,
            backgroundColor: const Color(0xFF0B0B0E),
            interactionOptions: InteractionOptions(
              flags:
                  widget.preview
                      ? InteractiveFlag.none
                      : InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onMapReady: _load,
            onPositionChanged: (_, __) => _scheduleLoad(),
          ),
          children: [
            TileLayer(
              urlTemplate:
                  'https://basemaps.cartocdn.com/rastertiles/dark_all/{z}/{x}/{y}.png?key=${Config.cartoBasemapsApiKey}',
              userAgentPackageName: 'com.vehnway.app',
            ),
            GestureDetector(
              onTap: () {
                final hit = _hit.value;
                if (widget.preview || hit == null) return;
                _showCell(hit.hitValues.first);
              },
              child: CircleLayer<RoadCell>(
                hitNotifier: _hit,
                circles: [
                  for (final c in _cells)
                    CircleMarker<RoadCell>(
                      point: LatLng(c.lat, c.lon),
                      radius: 6,
                      color: bumpColor(c.intensity),
                      borderColor: Colors.black.withValues(alpha: 0.55),
                      borderStrokeWidth: 1.5,
                      hitValue: c,
                    ),
                ],
              ),
            ),
          ],
        ),
        if (!widget.preview && (_loading || _tooFar))
          Positioned(
            top: MediaQuery.of(context).padding.top + 76,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xEE16161A),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Text(
                  _tooFar ? 'Zoom in to see road dots' : 'Loading roads…',
                  style: const TextStyle(
                    color: AppColors.textBody,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
