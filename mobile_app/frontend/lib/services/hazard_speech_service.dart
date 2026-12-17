import 'package:flutter_tts/flutter_tts.dart';
import 'package:vehnway/services/proximity_alert_service.dart';
import 'package:vehnway/utils/app_logger.dart';

/// Speaks concise road-hazard warnings without overlapping active speech.
class HazardSpeechService {
  HazardSpeechService({FlutterTts? tts}) : _tts = tts;

  FlutterTts? _tts;
  bool _isInitialized = false;
  bool _isSpeaking = false;
  bool _isDisposed = false;

  bool get isSpeaking => _isSpeaking;

  Future<void> initialize() async {
    if (_isDisposed || _isInitialized) return;

    try {
      final tts = _tts ??= FlutterTts();
      tts.setStartHandler(() => _isSpeaking = true);
      tts.setCompletionHandler(() => _isSpeaking = false);
      tts.setCancelHandler(() => _isSpeaking = false);
      tts.setErrorHandler((msg) {
        _isSpeaking = false;
        AppLogger.warning('TTS playback error: $msg');
      });

      await tts.setLanguage('en-US');
      await tts.setSpeechRate(0.5);
      await tts.setVolume(1.0);
      await tts.setPitch(1.0);
      await tts.awaitSpeakCompletion(true);

      _isInitialized = true;
    } catch (e, stack) {
      AppLogger.warning('Failed to initialize TTS for hazard alerts', e, stack);
    }
  }

  /// Speaks a hazard alert if TTS is available and not already speaking.
  Future<void> announceHazard(HazardAlert alert) async {
    if (_isDisposed || _isSpeaking) return;

    if (!_isInitialized) {
      await initialize();
    }
    if (_isDisposed || !_isInitialized || _tts == null || _isSpeaking) {
      return;
    }

    final meters = alert.distanceMeters.round();
    final message =
        'Road hazard ahead. ${alert.report.category.label}. $meters metres.';

    try {
      _isSpeaking = true;
      final result = await _tts!.speak(message);
      if (result != 1) {
        _isSpeaking = false;
      }
    } catch (e, stack) {
      _isSpeaking = false;
      AppLogger.warning('Failed to speak hazard alert', e, stack);
    }
  }

  /// Stops any active speech immediately.
  Future<void> stop() async {
    _isSpeaking = false;
    if (!_isInitialized || _tts == null) return;

    try {
      await _tts!.stop();
    } catch (e, stack) {
      AppLogger.warning('Failed to stop TTS playback', e, stack);
    }
  }

  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    await stop();
  }
}
