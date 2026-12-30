import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vehnway/utils/app_logger.dart';

/// Bridge to the Android home screen widget that starts a drive.
class StartDriveWidget {
  StartDriveWidget._();

  static const _channel = MethodChannel('vehnway/widget');

  /// True from a widget tap until Home picks it up and starts the drive flow.
  static final ValueNotifier<bool> requested = ValueNotifier(false);

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> init() async {
    if (!isSupported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'startDrive') await _consume();
    });
    await _consume();
  }

  static Future<void> _consume() async {
    try {
      if (await _channel.invokeMethod<bool>('consumeStartDrive') ?? false) {
        requested.value = true;
      }
    } catch (e, st) {
      AppLogger.error('Start-drive widget check failed', e, st);
    }
  }

  /// Shows the system "add to home screen" prompt. Returns false when the
  /// launcher doesn't support it.
  static Future<bool> requestPin() async {
    try {
      return await _channel.invokeMethod<bool>('requestPin') ?? false;
    } catch (e, st) {
      AppLogger.error('Adding the widget failed', e, st);
      return false;
    }
  }
}
