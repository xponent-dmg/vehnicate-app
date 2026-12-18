import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:vehnway/Pages/wrapped/month_card.dart';
import 'package:vehnway/Pages/wrapped/wrapped_card.dart';
import 'package:vehnway/Pages/wrapped/wrapped_page.dart';
import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/models/month_summary.dart';
import 'package:vehnway/models/trip_summary.dart';

import 'sample_trips.dart';

TripSummary _trip({
  double km = 12,
  int hour = 10,
  int minutes = 25,
  int turns = 0,
  int? roughSpots,
  int? smoothness,
  List<LatLng> route = const [],
}) => TripSummary(
  start: DateTime(2026, 12, 1, hour),
  end: DateTime(2026, 12, 1, hour, minutes),
  distanceKm: km,
  topSpeedKmh: 50,
  harshBrakes: 1,
  sharpTurns: turns,
  roughSpots: roughSpots,
  smoothness: smoothness,
  route: route,
);

void main() {
  test('each trip gets the badge that fits', () {
    expect(_trip().badge, DriveBadge.everydayDriver);
    expect(_trip(km: 100, hour: 23).badge, DriveBadge.longHauler);
    expect(_trip(hour: 23).badge, DriveBadge.nightOwl);
    expect(_trip(hour: 3).badge, DriveBadge.nightOwl);
    expect(_trip(km: 7, minutes: 45).badge, DriveBadge.trafficSurvivor);
    expect(_trip(smoothness: 90).badge, DriveBadge.smoothOperator);
    expect(_trip(roughSpots: 12).badge, DriveBadge.potholeVeteran);
    expect(_trip(turns: 6).badge, DriveBadge.cornerCarver);
    expect(sampleTrips.map((t) => t.badge).toSet(), hasLength(4));
  });

  testWidgets('the picture is story sized, and gaps in the data are fine', (
    t,
  ) async {
    t.view.physicalSize = const Size(400, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const here = LatLng(13, 80);
    for (final route in [
      <LatLng>[],
      [here],
      [here, here],
      [here, const LatLng(13.1, 80)],
    ]) {
      final key = GlobalKey();
      await t.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: WrappedCard(trip: _trip(route: route)),
            ),
          ),
        ),
      );
      final box =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image =
          (await t.runAsync<ui.Image>(() => box.toImage(pixelRatio: 3)))!;
      expect([image.width, image.height], [1080, 1920]);
    }
    expect(find.text('Smoothness'), findsNothing);
    expect(find.text('Rough spots'), findsNothing);
  });

  testWidgets('swiping shows the next trip', (t) async {
    t.view.physicalSize = const Size(400, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: WrappedPage(
          cards: [
            for (final t in sampleTrips)
              (p) => WrappedCard(trip: t, progress: p),
          ],
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Smooth Operator'), findsOneWidget);
    await t.drag(find.byType(PageView), const Offset(-330, 0));
    await t.pumpAndSettle();
    expect(find.text('Long Hauler').hitTestable(), findsOneWidget);
  });

  Drive drive(DateTime start, {double km = 5, int minutes = 30}) => Drive(
    tripId: '$start',
    vehicleId: 1,
    startTime: start,
    endTime: start.add(Duration(minutes: minutes)),
    distance: km,
  );
  final now = DateTime(2026, 12, 16, 18);

  test('a month counts only its own drives, by Indian time', () {
    final month = MonthSummary.of([
      // 00:30 on 1 December in India.
      drive(DateTime.utc(2026, 11, 30, 19), km: 4),
      // 23:30 on 30 November in India.
      drive(DateTime.utc(2026, 11, 30, 18), km: 90),
      drive(DateTime.utc(2025, 12, 5), km: 90),
      drive(DateTime.utc(2026, 12, 5, 4), km: 10, minutes: 60),
      drive(DateTime.utc(2026, 12, 5, 9), km: 6),
    ], now);
    expect([month.drives, month.km, month.daysDriven], [3, 20.0, 2]);
    expect([month.longestKm, month.biggestDay], [10.0, 5]);
    expect(month.time, const Duration(hours: 2));
    expect(month.avgSpeedKmh, 10);
    expect([month.kmByDay.length, month.kmByDay.first], [31, 4.0]);
  });

  testWidgets('the banner opens this month, on a small phone with large text', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Future<void> show(List<Drive> drives) => t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.6),
          ),
          child: ListView(children: [MonthBanner(drives: drives, now: now)]),
        ),
      ),
    );

    await show([drive(DateTime.utc(2026, 11, 8))]);
    expect(find.text('Take a drive to start December'), findsOneWidget);
    await t.tap(find.text('Drive Wrapped'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Still parked'), findsOneWidget);
    expect(find.text('Start a drive'), findsOneWidget);
    expect(find.text('Share'), findsNothing);
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();

    await show([drive(DateTime.utc(2026, 12, 8), km: 0)]);
    expect(find.text('Your December card is on its way'), findsOneWidget);

    await show([drive(DateTime.utc(2026, 12, 8))]);
    expect(t.takeException(), isNull);
    await t.tap(find.text('Drive Wrapped'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('1 drive so far'), findsOneWidget);
  });
}
