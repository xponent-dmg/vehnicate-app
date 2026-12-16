import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/calendar/driving_calendar_page.dart';
import 'package:vehnway/Pages/calendar/year_card.dart';
import 'package:vehnway/Pages/calendar/year_grid.dart';
import 'package:vehnway/Pages/drive/drive_analyze_page.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/models/vehicle_model.dart';
import 'package:vehnway/models/year_summary.dart';

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  _Vehicles(this.drives);
  @override
  final List<Drive> drives;
  @override
  bool get isLoading => false;
  @override
  List<Vehicle> get vehicles => [];
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

Drive _drive(DateTime start, {double km = 5}) => Drive(
  tripId: '$start',
  vehicleId: 1,
  startTime: start,
  endTime: start.add(const Duration(minutes: 30)),
  distance: km,
);

final _today = DateTime(2026, 12, 16, 18);

YearSummary _year(List<Drive> drives, [int year = 2026]) =>
    YearSummary.of(drives, year, _today);

void main() {
  test('days, streaks and months, by Indian time', () {
    final y = _year([
      // 00:30 on 1 January 2026 in India.
      _drive(DateTime.utc(2025, 12, 31, 19), km: 1),
      _drive(DateTime.utc(2025, 12, 31, 18), km: 99),
      // Three days in a row, across a month's end, one with two drives.
      _drive(DateTime.utc(2026, 2, 28, 6), km: 10),
      _drive(DateTime.utc(2026, 3, 1, 6), km: 20),
      _drive(DateTime.utc(2026, 3, 1, 9), km: 5),
      _drive(DateTime.utc(2026, 3, 2, 6), km: 40),
    ]);
    expect([y.drives, y.daysDriven, y.km], [5, 4, 76.0]);
    expect([y.longestStreak, y.biggestMonth, y.longestKm], [3, 3, 40.0]);
    expect(y.levelOf(DateTime.utc(2026, 1, 1)), 1);
    expect(y.levelOf(DateTime.utc(2026, 3, 1)), 3);
    expect(y.levelOf(DateTime.utc(2026, 3, 2)), 4);
    expect(y.levelOf(DateTime.utc(2026, 3, 3)), 0);
  });

  test('a drive still being processed counts as a day, not as a card', () {
    final y = _year([_drive(DateTime.utc(2026, 12, 8, 6), km: 0)]);
    expect(y.levelOf(DateTime.utc(2026, 12, 8)), greaterThan(0));
    expect(y.hasCard, isFalse);
    expect(_year([]).longestStreak, 0);
  });

  Future<void> open(WidgetTester t, List<Drive> drives) async {
    t.view.physicalSize = const Size(412, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    // The test font is far wider than the real one.
    t.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      ChangeNotifierProvider<VehicleProvider>(
        create: (_) => _Vehicles(drives),
        child: MaterialApp(home: DrivingCalendarPage(now: _today)),
      ),
    );
  }

  testWidgets('every day of any year fits and can be tapped', (t) async {
    for (var year = 2024; year <= 2034; year++) {
      final picked = <DateTime>{};
      await t.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 324,
              child: YearGrid(
                year: YearSummary.of([], year, DateTime(2040)),
                colors: GridColors.dark,
                onDay: picked.add,
              ),
            ),
          ),
        ),
      );
      final step = 324 / (year == 2028 || year == 2034 ? 28 : 27);
      for (final half in t.widgetList(find.byType(GestureDetector))) {
        final box = t.getRect(find.byWidget(half));
        for (var x = box.left + step / 2; x < box.right; x += step) {
          for (var y = box.top + 16 + step / 2; y < box.bottom; y += step) {
            await t.tapAt(Offset(x, y));
          }
        }
      }
      final days = DateTime.utc(year + 1).difference(DateTime.utc(year)).inDays;
      expect(picked, hasLength(days), reason: '$year');
    }
  });

  testWidgets(
    'only the calendar until a day is tapped, other years and a card',
    (t) async {
      await open(t, [
        _drive(DateTime.utc(2026, 11, 7, 6), km: 41.2),
        _drive(DateTime.utc(2026, 11, 8, 6), km: 112.6),
        _drive(DateTime.utc(2025, 5, 2, 6), km: 12),
      ]);
      expect(find.byType(DriveTile), findsNothing);
      // 8 November is a Sunday, 19 weeks after the one that holds 1 July.
      final half = t.getRect(
        find
            .descendant(
              of: find.byType(YearGrid),
              matching: find.byType(GestureDetector),
            )
            .last,
      );
      final step = half.width / 27;
      final day = half.topLeft + Offset(step * 19.4, 16 + step * 0.4);
      await t.tapAt(day);
      await t.pump();
      expect(find.text('Sunday, 8 November'), findsOneWidget);
      expect(find.byType(DriveTile), findsOneWidget);
      await t.tapAt(day);
      await t.pump();
      expect(find.byType(DriveTile), findsNothing);
      await t.tap(find.byTooltip('Next year'));
      await t.pump();
      expect(find.text('2026'), findsOneWidget);
      await t.tap(find.byTooltip('Previous year'));
      await t.pump();
      expect(find.text('2025'), findsOneWidget);
      await t.tap(find.byTooltip('Next year'));
      await t.pump();
      await t.tap(find.text('Share as a card'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(YearCard), findsOneWidget);
      expect(find.text('2 drives on 2 days'), findsOneWidget);
    },
  );

  testWidgets('no drives at all', (t) async {
    await open(t, []);
    expect(find.text('No drives yet'), findsOneWidget);
    expect(find.text('Share as a card'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
