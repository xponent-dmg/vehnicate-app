import 'dart:async';
import 'dart:ui';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Providers/connectivity_provider.dart';
import 'package:vehnway/Providers/imu_collection_controller.dart';
import 'package:vehnway/Providers/road_report_provider.dart';
import 'package:vehnway/Pages/onboarding/initialization_error_page.dart';
import 'package:vehnway/app.dart';
import 'package:vehnway/services/cache_service.dart';
import 'package:vehnway/services/daily_reminder_service.dart';
import 'package:vehnway/services/foreground_collection_service.dart';
import 'package:vehnway/services/supabase/supabase_core_service.dart';
import 'package:vehnway/utils/app_logger.dart';

/// Result of running critical and degradable startup initializations.
class InitResult {
  final bool success;
  final String? failedStep;
  final Object? error;
  final StackTrace? stackTrace;
  final bool firebaseInitialized;

  const InitResult.success({required this.firebaseInitialized})
    : success = true,
      failedStep = null,
      error = null,
      stackTrace = null;

  const InitResult.failure({
    required this.failedStep,
    required this.error,
    required this.stackTrace,
    this.firebaseInitialized = false,
  }) : success = false;
}

Future<void> main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  _registerGlobalErrorHandlers();
  final initResult = await _initializeServices();

  runApp(
    BootstrapApp(
      initialResult: initResult,
      initializeServices: _initializeServices,
    ),
  );
}

void _registerGlobalErrorHandlers() {
  FlutterError.onError = (errorDetails) {
    AppLogger.error(
      'Unhandled Flutter Error',
      errorDetails.exception,
      errorDetails.stack,
    );
    if (Firebase.apps.isNotEmpty) {
      FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
    }
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogger.error('Unhandled Global Error', error, stack);
    if (Firebase.apps.isNotEmpty) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    }
    return true;
  };
}

class BootstrapApp extends StatefulWidget {
  final InitResult initialResult;
  final Future<InitResult> Function() initializeServices;

  const BootstrapApp({
    super.key,
    required this.initialResult,
    required this.initializeServices,
  });

  @override
  State<BootstrapApp> createState() => _BootstrapAppState();
}

class _BootstrapAppState extends State<BootstrapApp> {
  late InitResult _result;

  @override
  void initState() {
    super.initState();
    _result = widget.initialResult;
  }

  Future<void> _retry() async {
    final nextResult = await widget.initializeServices();
    if (mounted) {
      setState(() => _result = nextResult);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_result.success) {
      return MaterialApp(
        title: 'vehnWay',
        debugShowCheckedModeBanner: false,
        home: InitializationErrorPage(
          failedStep: _result.failedStep,
          onRetry: _retry,
        ),
      );
    }

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ConnectivityProvider()),
        ChangeNotifierProvider(create: (_) => UserProvider()),
        ChangeNotifierProvider(create: (_) => VehicleProvider()),
        ChangeNotifierProvider(create: (_) => ImuCollectionController()),
        ChangeNotifierProvider(create: (_) => RoadReportProvider()),
      ],
      child: const App(),
    );
  }
}

Future<InitResult> _initializeServices() async {
  // ── Non-critical / degradable services ───────────────────────────────────
  try {
    ForegroundCollectionService.initialize();
  } catch (error, stackTrace) {
    AppLogger.error(
      'Non-critical: ForegroundCollectionService init failed',
      error,
      stackTrace,
    );
  }

  await DailyReminderService.initialize();

  try {
    await Hive.initFlutter();
    await CacheService().init();
  } catch (error, stackTrace) {
    AppLogger.error(
      'Non-critical: Local cache init failed; continuing without cache',
      error,
      stackTrace,
    );
  }

  // ── Critical: Environment configuration ──────────────────────────────────
  try {
    const environment = String.fromEnvironment(
      'ENVIRONMENT',
      defaultValue: 'prod',
    );
    AppLogger.info('Active Environment: $environment');
    await dotenv.load(fileName: '.env.$environment');
    _validateEnv();
  } catch (error, stackTrace) {
    AppLogger.error('Environment initialization failed', error, stackTrace);
    return InitResult.failure(
      failedStep: 'Environment Configuration',
      error: error,
      stackTrace: stackTrace,
    );
  }

  // ── Critical: Firebase ───────────────────────────────────────────────────
  try {
    if (Firebase.apps.isEmpty) {
      try {
        await Firebase.initializeApp(
          options: FirebaseOptions(
            apiKey: dotenv.get('FIREBASE_API_KEY'),
            appId: dotenv.get('FIREBASE_APP_ID'),
            messagingSenderId: dotenv.get('FIREBASE_MESSAGING_SENDER_ID'),
            projectId: dotenv.get('FIREBASE_PROJECT_ID'),
          ),
        ).timeout(
          const Duration(seconds: 15),
          onTimeout:
              () => throw TimeoutException('Firebase initialization timed out'),
        );
      } on FirebaseException catch (e) {
        if (e.code != 'duplicate-app') rethrow;
      }
    }
  } catch (error, stackTrace) {
    AppLogger.error('Firebase initialization failed', error, stackTrace);
    return InitResult.failure(
      failedStep: 'Firebase',
      error: error,
      stackTrace: stackTrace,
    );
  }

  // ── Critical: Supabase ───────────────────────────────────────────────────
  try {
    await SupabaseCoreService.init().timeout(
      const Duration(seconds: 15),
      onTimeout:
          () => throw TimeoutException('Supabase initialization timed out'),
    );
  } catch (error, stackTrace) {
    AppLogger.error('Supabase initialization failed', error, stackTrace);
    if (Firebase.apps.isNotEmpty) {
      FirebaseCrashlytics.instance.recordError(
        error,
        stackTrace,
        reason: 'Supabase initialization failed',
      );
    }
    return InitResult.failure(
      failedStep: 'Backend Connection',
      error: error,
      stackTrace: stackTrace,
      firebaseInitialized: true,
    );
  }

  AppLogger.info('App initialized successfully');
  return const InitResult.success(firebaseInitialized: true);
}

void _validateEnv() {
  const criticalKeys = [
    'FIREBASE_API_KEY',
    'FIREBASE_APP_ID',
    'FIREBASE_MESSAGING_SENDER_ID',
    'FIREBASE_PROJECT_ID',
    'SUPABASE_URL',
    'SUPABASE_ANON_KEY',
  ];

  final missingKeys =
      criticalKeys.where((key) => !dotenv.env.containsKey(key)).toList();
  if (missingKeys.isNotEmpty) {
    throw Exception(
      'Missing critical environment variables: ${missingKeys.join(', ')}',
    );
  }
}
