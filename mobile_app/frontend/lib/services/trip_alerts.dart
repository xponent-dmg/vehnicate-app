import 'package:flutter/material.dart';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:vehnway/utils/app_logger.dart';

/// Notifications about a trip that looks forgotten.
class TripAlerts {
  static const _channelKey = 'vehnway_trip_alerts';
  static const _id = 1700;

  static Future<void> still() => _show(
    'Are you still driving?',
    'Your car has been still for 10 minutes. The trip will end by itself if '
        'it stays parked. To end it now, tap End trip on the recording '
        'notification.',
  );

  static Future<void> long(int hours) => _show(
    'Your trip is still recording',
    'It has been running for $hours hours. If you have finished driving, tap '
        'End trip on the recording notification.',
  );

  static Future<void> ended({required bool parked}) => _show(
    'Trip ended',
    parked
        ? 'Your car was parked for 30 minutes, so the trip was ended and saved '
            'up to when you stopped.'
        : 'The trip ran for a long time without a location, so it was ended.',
  );

  static Future<void> clear() async {
    try {
      await AwesomeNotifications().cancel(_id);
    } catch (_) {}
  }

  static Future<void> _show(String title, String body) async {
    try {
      final notifications = AwesomeNotifications();
      await notifications.setChannel(
        NotificationChannel(
          channelKey: _channelKey,
          channelName: 'Trip alerts',
          channelDescription:
              'Reminds you about a trip that is still recording.',
          importance: NotificationImportance.High,
          defaultColor: const Color(0xFF2A9DB7), // app teal
        ),
      );
      await notifications.createNotification(
        content: NotificationContent(
          id: _id,
          channelKey: _channelKey,
          title: title,
          body: body,
          notificationLayout: NotificationLayout.BigText,
        ),
      );
    } catch (e, st) {
      AppLogger.error('Could not show trip alert', e, st);
    }
  }
}
