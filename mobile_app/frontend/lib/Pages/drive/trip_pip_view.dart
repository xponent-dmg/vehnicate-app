import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Providers/imu_collection_controller.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

/// What the floating window shows during a trip: driving time, speed and
/// distance. Android scales the window, so everything sits in a FittedBox.
class TripPipView extends StatefulWidget {
  const TripPipView({super.key});

  @override
  State<TripPipView> createState() => _TripPipViewState();
}

class _TripPipViewState extends State<TripPipView> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  static String _clock(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  @override
  Widget build(BuildContext context) {
    final trip = context.watch<ImuCollectionController>();
    final started = trip.startedAt;
    final recording = trip.isCollecting && started != null;
    final last = trip.lastTrip;
    final elapsed =
        recording
            ? DateTime.now().toUtc().difference(started)
            : (last?.time ?? Duration.zero);
    final speed = trip.speedKmh;
    final km = recording ? trip.distanceKm : (last?.km ?? 0);

    return Material(
      color: AppColors.darkBackground,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topRight,
            radius: 1.3,
            colors: [
              AppColors.brandTeal.withValues(alpha: 0.35),
              AppColors.darkBackground,
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: FittedBox(
            child: SizedBox(
              width: 240,
              height: 160,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color:
                              recording
                                  ? AppColors.liveGreen
                                  : AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        recording
                            ? (trip.isStopping ? 'Saving trip' : 'Recording')
                            : 'Trip saved',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      Text('vehnWay', style: BrandText.display(size: 15)),
                    ],
                  ),
                  const Spacer(),
                  Text(_clock(elapsed), style: BrandText.metric(size: 52)),
                  const Spacer(),
                  Row(
                    children: [
                      if (recording) ...[
                        _stat(
                          speed != null ? speed.round().toString() : '–',
                          'km/h',
                        ),
                        const SizedBox(width: 22),
                      ],
                      _stat(km.toStringAsFixed(km < 10 ? 2 : 1), 'km'),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stat(String value, String unit) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Text(value, style: BrandText.metric(size: 26)),
      const SizedBox(width: 4),
      Text(unit, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
    ],
  );
}
