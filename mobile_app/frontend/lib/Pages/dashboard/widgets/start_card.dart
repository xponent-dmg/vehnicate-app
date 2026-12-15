import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Providers/imu_collection_controller.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

class StartCard extends StatefulWidget {
  const StartCard({super.key});

  @override
  State<StartCard> createState() => _StartCardState();
}

class _StartCardState extends State<StartCard> {
  bool _isCollecting = false;
  Timer? _serviceStateTimer;

  @override
  void initState() {
    super.initState();
    _refreshServiceState();
    _serviceStateTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _refreshServiceState(),
    );
  }

  Future<void> _refreshServiceState() async {
    final isRunning = await FlutterForegroundTask.isRunningService;
    if (mounted && isRunning != _isCollecting) {
      setState(() => _isCollecting = isRunning);
    }
  }

  @override
  void dispose() {
    _serviceStateTimer?.cancel();
    super.dispose();
  }

  Future<bool?> _chooseCameraMode(BuildContext context) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.background,
          surfaceTintColor: Colors.transparent,
          title: const Text(
            'Start drive',
            style: TextStyle(color: Colors.white),
          ),
          content: const Text(
            'Would you like to use the camera for this drive?',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(
                'Without camera',
                style: TextStyle(color: AppColors.lightPurple),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('With camera'),
            ),
          ],
        );
      },
    );
  }

  Future<bool> _requestDrivePermissions(
    BuildContext context, {
    required bool useCamera,
  }) async {
    final locationStatus = await Permission.location.request();
    if (!locationStatus.isGranted && !locationStatus.isLimited) {
      if (context.mounted) {
        CustomSnackBar.showError(
          context,
          'Location permission is required to start a drive.',
        );
      }
      return false;
    }

    if (useCamera) {
      final cameraStatus = await Permission.camera.request();
      if (!cameraStatus.isGranted && !cameraStatus.isLimited) {
        if (context.mounted) {
          CustomSnackBar.showError(
            context,
            'Camera permission is required for this drive.',
          );
        }
        return false;
      }
    }

    return true;
  }

  Future<void> _showLandscapeTransition(BuildContext context) async {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);

    if (!context.mounted) return;

    Future<void>.delayed(const Duration(milliseconds: 1200), () {
      if (context.mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    });

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 900),
          builder: (context, value, child) {
            return AlertDialog(
              backgroundColor: AppColors.darkBackground,
              surfaceTintColor: Colors.transparent,
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.rotate(
                    angle: value * 1.5708,
                    child: const Icon(
                      Icons.screen_rotation_rounded,
                      size: 54,
                      color: AppColors.lightPurple,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Switching to horizontal view',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _startDrive(BuildContext context) async {
    final vehicleProvider = Provider.of<VehicleProvider>(
      context,
      listen: false,
    );
    if (vehicleProvider.vehicleId == null) {
      CustomSnackBar.showWarning(
        context,
        "Please select or add a vehicle before starting your drive.",
      );
      return;
    }

    final useCamera = await _chooseCameraMode(context);
    if (useCamera == null || !context.mounted) {
      return;
    }

    if (!await _requestDrivePermissions(context, useCamera: useCamera) ||
        !context.mounted) {
      return;
    }

    if (useCamera) {
      await _showLandscapeTransition(context);
      if (!context.mounted) {
        return;
      }
    }

    Navigator.pushNamed(
      context,
      "/loading",
      arguments: {
        "duration": const Duration(seconds: 3),
        "onComplete": () {
          Navigator.pushReplacementNamed(context, "/imu", arguments: useCamera);
        },
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final imuCollection = context.watch<ImuCollectionController>();
    final collecting = imuCollection.isCollecting;

    return GlassCard(
      glow: true,
      radius: 22,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              EyebrowPill(
                collecting ? 'Recording drive' : 'Ready when you are',
                dotColor:
                    collecting ? AppColors.liveGreen : const Color(0xFFDD4C98),
              ),
              const Spacer(),
              Material(
                color: Colors.black.withValues(alpha: 0.4),
                shape: const CircleBorder(
                  side: BorderSide(color: AppColors.borderStrong),
                ),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.pushNamed(context, "/map-webview"),
                  onLongPress: () => Navigator.pushNamed(context, "/map"),
                  child: const Padding(
                    padding: EdgeInsets.all(10),
                    child: Icon(
                      Icons.map_outlined,
                      color: AppColors.lightPurple,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            collecting ? 'Drive in progress' : 'Every road,',
            style: BrandText.display(size: 26),
          ),
          if (!collecting)
            GradientText(
              'mapped as you drive.',
              style: BrandText.display(size: 26),
            ),
          const SizedBox(height: 8),
          Text(
            collecting
                ? 'Sensors are capturing road data in the background.'
                : 'Start a drive to score your trip and flag potholes and speed breakers.',
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 13.5,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          collecting
              ? BrandButton(
                label: 'View live drive',
                icon: Icons.sensors_rounded,
                secondary: true,
                onPressed:
                    () =>
                        Navigator.pushNamed(context, '/imu', arguments: false),
              )
              : BrandButton(
                label: 'Start drive',
                icon: Icons.play_arrow_rounded,
                onPressed: () => _startDrive(context),
              ),
        ],
      ),
    );
  }
}
