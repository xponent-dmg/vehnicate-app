import 'dart:ui';

import 'package:custom_refresh_indicator/custom_refresh_indicator.dart';
import 'package:flutter/material.dart';
import 'package:vehnway/Pages/drive/drive_analyze_page.dart';
import 'package:vehnway/Widgets/glass_lite_container.dart';
import 'package:vehnway/Widgets/star_loader.dart';

/// A reusable pull-to-refresh wrapper.
///
/// Behaviour:
/// - The scrollable child does NOT move.
/// - A 4-pointed curved star (astroid) slides down from above the top edge
///   as the user pulls, fading in proportionally.
/// - While loading, the star spins continuously via [RotationTransition].
///
/// Usage:
/// ```dart
/// StarRefreshIndicator(
///   onRefresh: () async { ... },
///   child: ListView(...),
/// )
/// ```
class StarRefreshIndicator extends StatefulWidget {
  const StarRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<StarRefreshIndicator> createState() => _StarRefreshIndicatorState();
}

class _StarRefreshIndicatorState extends State<StarRefreshIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotationController;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000), // Slower rotation
    );
  }

  @override
  void dispose() {
    _rotationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final starColor = Theme.of(context).primaryColor;

    return CustomRefreshIndicator(
      onRefresh: widget.onRefresh,
      onStateChanged: (change) {
        // Start spinning as soon as the user begins pulling
        if (change.currentState == IndicatorState.dragging ||
            change.currentState == IndicatorState.armed ||
            change.currentState == IndicatorState.loading) {
          if (!_rotationController.isAnimating) {
            _rotationController.repeat();
          }
        } else if (change.currentState == IndicatorState.finalizing ||
            change.currentState == IndicatorState.idle) {
          // Let it spin through the exit animation, then stop
          _rotationController.stop();
          _rotationController.reset();
        }
      },
      builder: (context, child, controller) {
        return Stack(
          children: [
            // Child stays put — no translation
            child,

            // Star: slides in from above + fades, driven solely by [controller]
            AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                final progress = controller.value.clamp(0.0, 1.0);
                if (progress == 0) return const SizedBox.shrink();

                // Slides from above the screen → 36 px from top
                final topOffset = lerpDouble(-30.0, 72.0, progress)!;

                return Positioned(
                  top: topOffset,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Opacity(
                      opacity: progress,
                      child: GlassLiteContainer(
                        padding: const EdgeInsets.all(12),
                        borderRadius: BorderRadius.circular(100),
                        blurSigma: 8.0,
                        backgroundColor: DriveAnalyzeConstants.cardBackground,
                        child: RotationTransition(
                          turns: _rotationController,
                          child: CustomPaint(
                            size: const Size(24, 24),
                            painter: AstroidStarPainter(color: starColor),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
      child: widget.child,
    );
  }
}
