import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vehnway/Pages/crews/crew_page.dart';
import 'package:vehnway/models/crew_model.dart';

// Shaped like my_crew() in supabase/crews/1_crews.sql.
final _json = {
  'id': 'c1',
  'name': 'Night Owls',
  'invite_code': 'AB2C3D',
  'my_role': 'owner',
  'week_start': '2026-12-14',
  'resets_at':
      DateTime.now()
          .add(const Duration(days: 3, hours: 1))
          .toUtc()
          .toIso8601String(),
  'requests': [
    {'user_id': 'd', 'username': 'meera', 'avatar': null},
  ],
  'members': [
    {
      'user_id': 'a',
      'username': 'pragya',
      'avatar': null,
      'role': 'owner',
      'is_me': true,
      'trips': 3,
      'score': 90.0,
      'rank': 1,
      'crowned': false,
    },
    {
      'user_id': 'b',
      'username': 'arun',
      'avatar': null,
      'role': 'member',
      'is_me': false,
      'trips': 9,
      'score': 81.3,
      'rank': 2,
      'crowned': true,
    },
    {
      'user_id': 'c',
      'username': 'divya',
      'avatar': null,
      'role': 'member',
      'is_me': false,
      'trips': 0,
      'score': null,
      'rank': null,
      'crowned': false,
    },
  ],
};

void main() {
  testWidgets(
    'the board ranks by average score, not by how much people drive',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: CrewPage(loader: () async => CrewStatus.fromResult(_json)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Night Owls'), findsOneWidget);
      expect(find.text('90'), findsOneWidget);
      expect(find.text('81'), findsOneWidget);
      expect(find.text('No trips yet'), findsOneWidget);
      expect(find.text('Wants to join'), findsOneWidget);
      expect(find.text('meera'), findsOneWidget);
      expect(find.text('Copy code'), findsOneWidget);
      expect(find.text('AB2C3D'), findsOneWidget);
      expect(find.textContaining('Resets in 3 days'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('pragya')).dy,
        lessThan(tester.getTopLeft(find.text('arun')).dy),
      );
      expect(find.byIcon(Icons.emoji_events_rounded), findsOneWidget);
    },
  );

  testWidgets('no crew: start or join', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: CrewPage(loader: () async => const CrewStatus())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Start a crew'), findsOneWidget);
    expect(find.text('Join with a code'), findsOneWidget);
    await tester.tap(find.text('Join with a code'));
    await tester.pumpAndSettle();
    expect(find.text('Join a crew'), findsOneWidget);
  });

  testWidgets('after asking to join, it waits for the owner', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CrewPage(
          loader:
              () async => CrewStatus.fromResult({
                'pending': {'crew_name': 'Night Owls'},
              }),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Request sent'), findsOneWidget);
    expect(find.textContaining('owner of Night Owls'), findsOneWidget);
    expect(find.text('Cancel request'), findsOneWidget);
  });
}
