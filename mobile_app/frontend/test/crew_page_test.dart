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

Map<String, dynamic> _weekJson(DateTime day) => {
  'week_start': _json['week_start'],
  'created_week': '2026-11-30',
  'this_week': _json['week_start'],
  'members': _json['members'],
  'totals': {'km': 84.2, 'trips': 12, 'avg_score': 84.6},
  'all_time': {'km': 410.0, 'trips': 61},
};

Widget _page() => MaterialApp(
  home: CrewPage(
    loader: () async => CrewStatus.fromResult(_json),
    weekLoader: (d) async => CrewWeek.fromMap(_weekJson(d)),
  ),
);

void main() {
  testWidgets(
    'the board ranks by average score, not by how much people drive',
    (tester) async {
      await tester.pumpWidget(_page());
      await tester.pumpAndSettle();
      expect(find.text('Night Owls'), findsOneWidget);
      expect(find.text('This week'), findsOneWidget);
      expect(find.text('90'), findsOneWidget);
      expect(find.text('81'), findsOneWidget);
      expect(find.text('No trips yet'), findsWidgets);
      expect(find.textContaining('Resets in 3 days'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('pragya')).dy,
        lessThan(tester.getTopLeft(find.text('arun')).dy),
      );
      expect(find.byIcon(Icons.emoji_events_rounded), findsOneWidget);
      // The rules live behind the info button, not on the page.
      expect(find.textContaining('average safety'), findsNothing);
    },
  );

  testWidgets('owner: members tab has requests, add someone and remove', (
    tester,
  ) async {
    await tester.pumpWidget(_page());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Members (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Wants to join'), findsOneWidget);
    expect(find.text('meera'), findsOneWidget);
    expect(find.text('Add someone'), findsOneWidget);
    expect(find.text('Owner'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Copy code'), 200);
    expect(find.byIcon(Icons.person_remove_rounded), findsNWidgets(2));
    expect(find.text('AB2C3D'), findsOneWidget);
  });

  testWidgets('stats: what the crew drove together', (tester) async {
    await tester.pumpWidget(_page());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    expect(find.text('Driven together'), findsOneWidget);
    expect(find.text('84.2'), findsOneWidget);
    expect(find.text('85'), findsOneWidget);
    expect(find.text('pragya'), findsOneWidget);
    expect(find.text('410 km · 61 trips'), findsOneWidget);
  });

  testWidgets('info button explains the rules', (tester) async {
    await tester.pumpWidget(_page());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('How crews work'));
    await tester.pumpAndSettle();
    expect(find.text('How crews work'), findsOneWidget);
    expect(find.text('Your score'), findsOneWidget);
  });

  testWidgets('an invite can be answered without a crew', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CrewPage(
          loader:
              () async => CrewStatus.fromResult({
                'pending': null,
                'invites': [
                  {
                    'crew_id': 'c9',
                    'crew_name': 'Road Runners',
                    'invited_by': 'arun',
                    'members': 3,
                  },
                ],
              }),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Invites'), findsOneWidget);
    expect(find.text('Road Runners'), findsOneWidget);
    expect(find.bySemanticsLabel('Join'), findsOneWidget);
    expect(find.text('Start a crew'), findsOneWidget);
  });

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
