import 'dart:io';

import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:vehnway/Widgets/brand/brand_sheet.dart';
import 'package:vehnway/utils/app_logger.dart';

/// Asks Google Play whether a newer version is out and offers it.
///
/// Only works for a copy installed from the Play Store; on test and preview
/// builds Play says no, and nothing is shown.
class AppUpdateService {
  static bool _checked = false;

  /// Checks once per app start.
  static Future<void> checkOnce(BuildContext context) async {
    if (_checked || !Platform.isAndroid) return;
    _checked = true;
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.installStatus == InstallStatus.downloaded) {
        if (context.mounted) await _offerRestart(context);
        return;
      }
      if (info.updateAvailability != UpdateAvailability.updateAvailable) {
        return;
      }

      // Priority 4 or 5 (set when releasing) means the old version must go.
      if (info.updatePriority >= 4 && info.immediateUpdateAllowed) {
        await InAppUpdate.performImmediateUpdate();
        return;
      }
      if (!info.flexibleUpdateAllowed || !context.mounted) return;

      final yes = await showBrandSheet(
        context,
        icon: Icons.system_update_rounded,
        title: 'New version available',
        message:
            'A newer vehnWay is on Google Play. It downloads while you keep '
            'using the app.',
        primaryLabel: 'Update',
        secondaryLabel: 'Later',
      );
      if (!yes) return;
      final result = await InAppUpdate.startFlexibleUpdate();
      if (result == AppUpdateResult.success && context.mounted) {
        await _offerRestart(context);
      }
    } catch (e) {
      // Not installed from Play, no Play services, or offline.
      AppLogger.info('Update check skipped: $e');
    }
  }

  static Future<void> _offerRestart(BuildContext context) async {
    final yes = await showBrandSheet(
      context,
      icon: Icons.restart_alt_rounded,
      title: 'Update ready',
      message: 'Restart vehnWay to finish updating. It takes a few seconds.',
      primaryLabel: 'Restart',
      secondaryLabel: 'Later',
    );
    if (yes) await InAppUpdate.completeFlexibleUpdate();
  }
}
