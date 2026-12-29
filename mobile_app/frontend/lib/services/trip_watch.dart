import 'package:geolocator/geolocator.dart';

enum TripWatchAction { none, remindStill, remindLong, end }

/// Decides when a running trip was probably forgotten.
///
/// Uses position, not speed: without a signal (an underground garage) the
/// last fix keeps repeating, along with whatever speed the car had then.
class TripWatch {
  TripWatch(this.startedAt) : _lastMovedAt = startedAt;

  static const remindStillAfter = Duration(minutes: 10);
  static const endStillAfter = Duration(minutes: 30);
  static const remindLongEvery = Duration(hours: 3);

  /// Trips that never get a location can't be judged by movement.
  static const endWithoutLocationAfter = Duration(hours: 6);

  /// GPS wanders while parked, so moving means staying this far away...
  static const _moveMeters = 100.0;

  /// ...for this many different fixes in a row.
  static const _fixesToMove = 3;

  final DateTime startedAt;
  DateTime _lastMovedAt;
  double? _anchorLat, _anchorLon, _lastLat, _lastLon;
  int _farFixes = 0;
  bool _stillReminded = false;
  int _longReminders = 0;

  bool get hasLocation => _anchorLat != null;

  void addFix(DateTime time, double lat, double lon) {
    if (_anchorLat == null) {
      _anchorLat = lat;
      _anchorLon = lon;
      _lastLat = lat;
      _lastLon = lon;
      _lastMovedAt = time;
      return;
    }
    if (lat == _lastLat && lon == _lastLon) return; // repeated fix
    _lastLat = lat;
    _lastLon = lon;

    final far =
        Geolocator.distanceBetween(_anchorLat!, _anchorLon!, lat, lon) >
        _moveMeters;
    _farFixes = far ? _farFixes + 1 : 0;
    if (_farFixes < _fixesToMove) return;

    _anchorLat = lat;
    _anchorLon = lon;
    _farFixes = 0;
    _lastMovedAt = time;
    _stillReminded = false;
  }

  /// What to do now. Each reminder is returned once.
  TripWatchAction check(DateTime now) {
    final still = now.difference(_lastMovedAt);
    final running = now.difference(startedAt);

    if (hasLocation) {
      if (still >= endStillAfter) return TripWatchAction.end;
      if (still >= remindStillAfter && !_stillReminded) {
        _stillReminded = true;
        return TripWatchAction.remindStill;
      }
    } else if (running >= endWithoutLocationAfter) {
      return TripWatchAction.end;
    }

    final due = running.inSeconds ~/ remindLongEvery.inSeconds;
    if (due > _longReminders) {
      _longReminders = due;
      return TripWatchAction.remindLong;
    }
    return TripWatchAction.none;
  }

  /// When the trip really ended: the time the car parked if it has been still
  /// for a while, otherwise [now].
  DateTime endTime(DateTime now) =>
      hasLocation && now.difference(_lastMovedAt) >= remindStillAfter
          ? _lastMovedAt
          : now;
}
