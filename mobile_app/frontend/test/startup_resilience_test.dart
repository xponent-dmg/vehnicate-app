import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vehnway/Pages/onboarding/initialization_error_page.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/main.dart';
import 'package:vehnway/services/cache_service.dart';

void main() {
  group('CacheService unopened-box safety', () {
    test('getters and setters safely degrade when Hive boxes are not open', () async {
      final cache = CacheService();

      expect(cache.getUserDetail('uid-1'), isNull);
      expect(cache.getVehicles('uid-1'), isEmpty);
      expect(cache.getTrips(42), isEmpty);

      await cache.setUserDetail('uid-1', {'name': 'Test'});
      await cache.setVehicles('uid-1', [
        {'id': 1},
      ]);
      await cache.setTrips(42, [
        {'id': 99},
      ]);
      await cache.clearAuthCache();
    });
  });

  group('UserProvider displayName', () {
    test('does not fall back to Guest when currentUser is null', () {
      final provider = UserProvider(listenToAuth: false);
      expect(provider.currentUser, isNull);
      expect(provider.displayName, isEmpty);
    });
  });

  group('InitializationErrorPage & BootstrapApp', () {
    testWidgets('renders failedStep and invokes onRetry when tapped', (
      tester,
    ) async {
      var retryCount = 0;
      final completer = Completer<void>();

      await tester.pumpWidget(
        MaterialApp(
          home: InitializationErrorPage(
            failedStep: 'Backend Connection',
            dismissNativeSplash: false,
            onRetry: () {
              retryCount++;
              return completer.future;
            },
          ),
        ),
      );

      expect(find.text('Unable to start vehnWay'), findsOneWidget);
      expect(find.textContaining('Backend Connection'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pump();

      expect(retryCount, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      completer.complete();
      await tester.pump();
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('BootstrapApp shows InitializationErrorPage on failure', (
      tester,
    ) async {
      var retried = false;

      await tester.pumpWidget(
        BootstrapApp(
          initialResult: const InitResult.failure(
            failedStep: 'Firebase',
            error: 'timeout',
            stackTrace: StackTrace.empty,
          ),
          initializeServices: () async {
            retried = true;
            return const InitResult.failure(
              failedStep: 'Firebase',
              error: 'timeout',
              stackTrace: StackTrace.empty,
            );
          },
        ),
      );

      await tester.pump();
      expect(find.text('Unable to start vehnWay'), findsOneWidget);
      expect(find.textContaining('Firebase'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(retried, isTrue);
    });
  });
}
