import 'dart:async';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// Owns the Android foreground notification for a running trip.
///
/// Sensor acquisition stays in [ImuCollectionController]; this task exists so
/// Android keeps the active drive visible to the user while the app is not on
/// the collector page.
class ForegroundCollectionService {
  static const _serviceId = 1201;
  static const stopActionId = 'stop_imu_collection';
  static const restoreActionId = 'restore_imu_notification';
  static const _notificationTitle = 'Trip is recording';
  static const _notificationText = 'Tap End trip when you finish driving.';
  static const _notificationButtons = [
    NotificationButton(id: stopActionId, text: 'End trip'),
  ];

  static void initialize() {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'vehnway_trip_running',
        channelName: 'Trip recording',
        channelDescription: 'Shown while a trip is recording.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(15000),
        autoRunOnBoot: false,
        // Keeps readings and the parked-car check running with the screen off.
        allowWakeLock: true,
        allowWifiLock: false,
      ),
    );
  }

  static Future<bool> ensureNotificationPermission() async {
    final permission =
        await FlutterForegroundTask.checkNotificationPermission();
    if (permission == NotificationPermission.granted) return true;

    return await FlutterForegroundTask.requestNotificationPermission() ==
        NotificationPermission.granted;
  }

  static Future<bool> start() async {
    if (await FlutterForegroundTask.isRunningService) return true;

    final result = await FlutterForegroundTask.startService(
      serviceId: _serviceId,
      serviceTypes: const [
        // Not dataSync: Android 15 stops those after 6 hours.
        ForegroundServiceTypes.location,
      ],
      notificationTitle: _notificationTitle,
      notificationText: _notificationText,
      notificationButtons: _notificationButtons,
      callback: startImuForegroundTask,
    );
    return result is ServiceRequestSuccess;
  }

  static Future<void> stop() async {
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }

  /// Android normally prevents dismissal for ongoing notifications. This is a
  /// fallback for device-specific notification UIs that still allow a swipe.
  static Future<void> restoreNotification() async {
    if (!await FlutterForegroundTask.isRunningService) return;

    await FlutterForegroundTask.updateService(
      notificationTitle: _notificationTitle,
      notificationText: _notificationText,
      notificationButtons: _notificationButtons,
    );
  }
}

@pragma('vm:entry-point')
void startImuForegroundTask() {
  FlutterForegroundTask.setTaskHandler(_ImuForegroundTaskHandler());
}

class _ImuForegroundTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    // Android restarted the service after the app itself was killed. The
    // recorder lives in the app, so nothing is recording: don't show a
    // notification that says otherwise. The trip's end is saved next launch.
    if (starter == TaskStarter.system) {
      await FlutterForegroundTask.stopService();
    }
  }

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isBackground) async {}

  @override
  void onNotificationButtonPressed(String id) {
    if (id == ForegroundCollectionService.stopActionId) {
      FlutterForegroundTask.sendDataToMain(
        ForegroundCollectionService.stopActionId,
      );
    }
  }

  @override
  void onNotificationDismissed() {
    // The main isolate owns the service API configuration. Ask it to rebuild
    // the ongoing notification as well as attempting the local restoration.
    FlutterForegroundTask.sendDataToMain(
      ForegroundCollectionService.restoreActionId,
    );
    unawaited(ForegroundCollectionService.restoreNotification());
  }

  @override
  void onNotificationPressed() => FlutterForegroundTask.launchApp();
}
