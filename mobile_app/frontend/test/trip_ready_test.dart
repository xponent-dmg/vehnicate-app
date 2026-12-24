import 'package:flutter_test/flutter_test.dart';
import 'package:vehnway/services/trip_ready_service.dart';

void main() {
  test('a trip is ready once either server step has processed it', () {
    expect(TripReadyService.isProcessed({'aliv_processed': true}), isTrue);
    expect(TripReadyService.isProcessed({'cv_processed': true}), isTrue);
    expect(
      TripReadyService.isProcessed({
        'aliv_processed': false,
        'cv_processed': null,
      }),
      isFalse,
    );
  });

  test('the message names the distance and the start time', () {
    final now = DateTime(2026, 12, 18, 12);
    final today = TripReadyService.message({
      'distance': 12.44,
      'start_time': DateTime(2026, 12, 18, 8, 10).toUtc().toIso8601String(),
    }, now: now);
    expect(today.title, 'Your drive is ready');
    expect(today.body, startsWith('Your 12.4 km drive from 8:10 AM has'));

    final earlier = TripReadyService.message({
      'distance': 0,
      'start_time': DateTime(2026, 12, 16, 18, 5).toUtc().toIso8601String(),
    }, now: now);
    expect(earlier.body, startsWith('Your drive from 16 Dec, 6:05 PM has'));
  });
}
