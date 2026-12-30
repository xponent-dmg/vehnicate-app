import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

/// Shared "start a drive" flow (vehicle check, camera choice, permissions).
class DriveStarter {
  DriveStarter._();

  static Future<bool?> chooseCameraMode(BuildContext context) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.background,
          surfaceTintColor: Colors.transparent,
          title: Text('Start drive', style: TextStyle(color: AppColors.text)),
          content: Text(
            'Would you like to use the camera for this drive?',
            style: TextStyle(color: AppColors.ink.withValues(alpha: 0.7)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(
                'Without camera',
                style: TextStyle(color: AppColors.lightTeal),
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

  static Future<bool> requestDrivePermissions(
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

    // "Approximate" location only gives rough fixes with no speed: the trip
    // map and speeds come out wrong. Ask once per drive start to fix it.
    try {
      if (await Geolocator.getLocationAccuracy() ==
              LocationAccuracyStatus.reduced &&
          context.mounted) {
        final openSettings = await showDialog<bool>(
          context: context,
          builder:
              (dialogContext) => AlertDialog(
                title: const Text('Turn on precise location'),
                content: const Text(
                  'vehnWay only has your approximate location, so your trip '
                  'map and speeds will be rough. In Settings, open '
                  'Permissions, then Location, and turn on "Use precise '
                  'location".',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: const Text('Drive anyway'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: const Text('Open settings'),
                  ),
                ],
              ),
        );
        if (openSettings == true) {
          await openAppSettings();
          return false;
        }
      }
    } catch (_) {
      // Can't tell: start the drive.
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

  static Future<void> showLandscapeTransition(BuildContext context) async {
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
                      color: AppColors.lightTeal,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Switching to horizontal view',
                    style: TextStyle(color: AppColors.text),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  static Future<void> start(BuildContext context) async {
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

    final useCamera = await chooseCameraMode(context);
    if (useCamera == null || !context.mounted) {
      return;
    }

    if (!await requestDrivePermissions(context, useCamera: useCamera) ||
        !context.mounted) {
      return;
    }

    if (useCamera) {
      await showLandscapeTransition(context);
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
}
