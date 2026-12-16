import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:vehnway/Pages/wrapped/sample_trips.dart';
import 'package:vehnway/Pages/wrapped/wrapped_banner.dart';
import 'package:vehnway/Pages/wrapped/wrapped_card.dart';
import 'package:vehnway/Pages/wrapped/wrapped_page.dart';
import 'package:vehnway/models/trip_summary.dart';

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
    await t.pumpWidget(MaterialApp(home: WrappedPage(trips: sampleTrips)));
    await t.pumpAndSettle();
    expect(find.text('Smooth Operator'), findsOneWidget);
    await t.drag(find.byType(PageView), const Offset(-330, 0));
    await t.pumpAndSettle();
    expect(find.text('Long Hauler').hitTestable(), findsOneWidget);
  });

  testWidgets('the banner fits a small phone with large text', (t) async {
    t.view.physicalSize = const Size(320, 600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: ListView(
            children: [
              WrappedBanner(
                trips: sampleTrips,
                subtitle: 'See this trip as a card to share',
              ),
            ],
          ),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    await t.tap(find.text('Drive Wrapped'));
    await t.pumpAndSettle();
    expect(find.byType(WrappedPage), findsOneWidget);
  });
}
