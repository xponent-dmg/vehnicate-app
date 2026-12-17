import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vehnway/Pages/drive/drive_analyze_page.dart';
import 'package:vehnway/models/drive_model.dart';

Map<String, dynamic> _row({required bool processed}) => {
  'session_id': 's1',
  'vehicle_id': 1,
  'start_time': '2026-12-17T05:00:00',
  'end_time': '2026-12-17T05:20:00',
  'distance': 6.2,
  'aliv_processed': processed,
  'cv_processed': false,
};

void main() {
  test('a trip counts as processed only once the server marks it', () {
    expect(Drive.fromJson(_row(processed: false)).processed, isFalse);
    expect(Drive.fromJson(_row(processed: true)).processed, isTrue);
    final old =
        _row(processed: false)
          ..remove('aliv_processed')
          ..remove('cv_processed');
    expect(Drive.fromJson(old).processed, isTrue);
  });

  testWidgets('an unprocessed trip is locked and says so when tapped', (
    tester,
  ) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DriveTile(
            drive: Drive.fromJson(_row(processed: false)),
            carName: 'Taxi',
            onTap: () => opened = true,
          ),
        ),
      ),
    );
    expect(find.text('Processing'), findsOneWidget);
    expect(find.text('6.2'), findsNothing);
    await tester.tap(find.byType(DriveTile));
    await tester.pumpAndSettle();
    expect(opened, isFalse);
    expect(find.text('Still processing'), findsOneWidget);
  });
}
