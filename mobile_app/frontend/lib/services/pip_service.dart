import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vehnway/utils/app_logger.dart';

/// The small floating window shown while a trip (without camera) records and
/// the user leaves the app. Android draws the window; [inPip] tells the app to
/// show its compact trip view inside it.
class PipService {
  static const _channel = MethodChannel('vehnway/pip');
  static final ValueNotifier<bool> inPip = ValueNotifier(false);

  /// Called when End trip is pressed on the floating window.
  static VoidCallback? onEndTrip;

  static bool _ready = false;

  static void _init() {
    if (_ready) return;
    _ready = true;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'pipChanged':
          inPip.value = call.arguments == true;
        case 'endTrip':
          onEndTrip?.call();
      }
    });
  }

  /// Lets leaving the app shrink it into the floating window, or stops that.
  static Future<void> setTripActive(bool active) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    _init();
    try {
      await _channel.invokeMethod('setTripActive', active);
    } catch (e) {
      AppLogger.warning('Floating window not available: $e');
    }
  }

  /// Listens for the window changing size from the start.
  static void ensureListening() {
    if (defaultTargetPlatform == TargetPlatform.android) _init();
  }
}
