import 'package:flutter_test/flutter_test.dart';
import 'package:vehnway/services/trip_watch.dart';

void main() {
  final t0 = DateTime.utc(2026, 1, 1, 9);
  DateTime at(int min, [int s = 0]) =>
      t0.add(Duration(minutes: min, seconds: s));

  // About 11 m north per step.
  void drive(TripWatch w, int fromMin, int toMin) {
    for (var s = fromMin * 60; s < toMin * 60; s++) {
      w.addFix(at(0, s), 12.9 + s * 0.0001, 77.6);
    }
  }

  test('driving is never ended or reminded as parked', () {
    final w = TripWatch(t0);
    for (var m = 0; m < 170; m++) {
      drive(w, m, m + 1);
      expect(w.check(at(m + 1)), TripWatchAction.none);
    }
    expect(w.endTime(at(170)), at(170));
  });

  test('parked: reminds once, then ends at the time the car stopped', () {
    final w = TripWatch(t0);
    drive(w, 0, 20);
    final lat = 12.9 + (20 * 60 - 1) * 0.0001;
    var reminders = 0;
    DateTime? ended;
    for (var s = 20 * 60; s < 70 * 60; s += 20) {
      // Parked GPS wander of up to ~30 m.
      w.addFix(at(0, s), lat + (s % 3 - 1) * 0.0003, 77.6);
      final a = w.check(at(0, s));
      if (a == TripWatchAction.remindStill) reminders++;
      if (a == TripWatchAction.end) {
        ended = at(0, s);
        break;
      }
    }
    expect(reminders, 1);
    expect(ended!.difference(at(49)).inMinutes, inInclusiveRange(0, 1));
    expect(w.endTime(ended).difference(at(20)).inSeconds.abs(), lessThan(30));
  });

  test('one stray GPS jump does not count as moving', () {
    final w = TripWatch(t0)..addFix(t0, 12.9, 77.6);
    w.addFix(at(15), 12.91, 77.6);
    w.addFix(at(15, 1), 12.9, 77.6001);
    expect(w.check(at(30)), TripWatchAction.end);
  });

  test('repeated last fix in a garage counts as parked', () {
    final w = TripWatch(t0);
    drive(w, 0, 5);
    final lat = 12.9 + (5 * 60 - 1) * 0.0001;
    for (var m = 5; m < 36; m++) {
      w.addFix(at(m), lat, 77.6);
    }
    expect(w.check(at(36)), TripWatchAction.end);
  });

  test('driving on after a stop allows a new reminder', () {
    final w = TripWatch(t0);
    drive(w, 0, 5);
    expect(w.check(at(16)), TripWatchAction.remindStill);
    drive(w, 16, 20);
    expect(w.check(at(20)), TripWatchAction.none);
    expect(w.check(at(31)), TripWatchAction.remindStill);
  });

  test('long drives get a check-in every 3 hours and keep recording', () {
    final w = TripWatch(t0);
    drive(w, 0, 180);
    expect(w.check(at(180)), TripWatchAction.remindLong);
    expect(w.check(at(180, 20)), TripWatchAction.none);
    drive(w, 180, 360);
    expect(w.check(at(360)), TripWatchAction.remindLong);
  });

  test('without any location, only ends after 6 hours', () {
    final w = TripWatch(t0);
    expect(w.check(at(60)), TripWatchAction.none);
    expect(w.check(at(180)), TripWatchAction.remindLong);
    expect(w.check(at(360)), TripWatchAction.end);
  });
}
