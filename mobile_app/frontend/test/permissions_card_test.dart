import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vehnway/Pages/onboarding/permissions_page.dart';

void main() {
  testWidgets('the Home permissions card shows every item, none cut off', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: PermissionsWidget(compact: true)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final t in ['Location', 'Camera']) {
      expect(find.text(t), findsOneWidget);
    }
  });
}
