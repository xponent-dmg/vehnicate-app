import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/car_avatar.dart';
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
  const StartCard({
    super.key,
    required this.onSwap,
    required this.onAddVehicle,
  });

  final VoidCallback onSwap;
  final VoidCallback onAddVehicle;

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
    final collecting = context.watch<ImuCollectionController>().isCollecting;
    final vp = context.watch<VehicleProvider>();
    final vehicle = vp.selectedVehicle;

    return GlassCard(
      glow: true,
      radius: 24,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Vehicle showcase ────────────────────────────────────────────
          SizedBox(
            height: 170,
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0.45, 0.2),
                        radius: 0.9,
                        colors: [
                          AppColors.brandPurpleSoft.withValues(alpha: 0.28),
                          AppColors.brandPink.withValues(alpha: 0.06),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                if (vehicle != null)
                  Positioned(
                    right: 14,
                    bottom: 0,
                    width: 140,
                    height: 120,
                    child: GestureDetector(
                      onTap: () => showCarAvatarPicker(context, vehicle),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: Hero(
                              tag: 'vehicle_image_${vehicle.id}',
                              child: CarAvatar(vehicle: vehicle),
                            ),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 4,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.brandPink,
                                border: Border.all(
                                  color: Colors.black,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.edit_rounded,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  left: 20,
                  top: 18,
                  right: 20,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child:
                            vp.isLoading
                                ? const SizedBox(height: 44)
                                : vehicle == null
                                ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'No vehicle yet',
                                      style: BrandText.display(size: 22),
                                    ),
                                    const SizedBox(height: 4),
                                    const Text(
                                      'Add one to start tracking drives',
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                )
                                : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      vehicle.model,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: BrandText.display(size: 22),
                                    ),
                                    const SizedBox(height: 6),
                                    _PlateChip(vehicle.formattedRegistration),
                                  ],
                                ),
                      ),
                      if (vehicle != null && vp.vehicles.length > 1)
                        _RoundIcon(
                          icon: Icons.swap_horiz_rounded,
                          onTap: widget.onSwap,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // ── Action ─────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child:
                vehicle == null && !vp.isLoading
                    ? BrandButton(
                      label: 'Add vehicle',
                      icon: Icons.add_rounded,
                      onPressed: widget.onAddVehicle,
                    )
                    : collecting
                    ? BrandButton(
                      label: 'Drive in progress · open',
                      icon: Icons.sensors_rounded,
                      secondary: true,
                      onPressed:
                          () => Navigator.pushNamed(
                            context,
                            '/imu',
                            arguments: false,
                          ),
                    )
                    : BrandButton(
                      label: 'Start drive',
                      icon: Icons.play_arrow_rounded,
                      onPressed: () => _startDrive(context),
                    ),
          ),
        ],
      ),
    );
  }
}

class _PlateChip extends StatelessWidget {
  const _PlateChip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.borderStrong),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.textBody,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 1,
        ),
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.4),
      shape: const CircleBorder(
        side: BorderSide(color: AppColors.borderStrong),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, color: AppColors.textBody, size: 20),
        ),
      ),
    );
  }
}
