import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vehnway/Widgets/star_loader.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';

void main() {
  testWidgets('star turns, and stops cleanly when removed', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: StarLoader())),
    );
    final turns =
        tester
            .widget<RotationTransition>(
              find.descendant(
                of: find.byType(StarLoader),
                matching: find.byType(RotationTransition),
              ),
            )
            .turns;
    final before = turns.value;
    await tester.pump(const Duration(milliseconds: 500));
    expect(turns.value, isNot(before));
    expect(tester.getSize(find.byType(StarLoader)), const Size(32, 32));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('pulling down runs the refresh', (tester) async {
    final done = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StarRefreshIndicator(
            onRefresh: () {
              calls++;
              return done.future;
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [Text('Row')],
            ),
          ),
        ),
      ),
    );
    await tester.fling(find.text('Row'), const Offset(0, 400), 1000);
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(calls, 1);
    done.complete();
    await tester.pumpAndSettle();
  });
}
