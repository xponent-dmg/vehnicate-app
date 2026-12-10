import 'package:vehnway/Pages/bazaar/bazaar_page.dart';
import 'package:vehnway/Pages/bazaar/partner_webview_page.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/Pages/onboarding/onboarding_page.dart';
import 'package:vehnway/Pages/onboarding/permissions_page.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/dashboard/dashboard.dart';
import 'package:vehnway/Pages/drive/drive_analyze_page.dart';
import 'package:vehnway/Pages/drive/drive_details_page.dart';
import 'package:vehnway/Pages/navigation/map_webview_page.dart';
import 'package:vehnway/Pages/vehicle/garage.dart';
import 'package:vehnway/Pages/auth/login_page.dart';
import 'package:vehnway/Pages/profile/profile_page.dart';
import 'package:vehnway/Pages/profile/feedback_page.dart';
import 'package:vehnway/Pages/onboarding/loading_page.dart';
import 'package:vehnway/Pages/onboarding/splash_page.dart';
import 'package:vehnway/Pages/onboarding/offline_page.dart';
import 'package:vehnway/Pages/auth/signup_page.dart';
import 'package:vehnway/Pages/auth/email_verification_page.dart';
import 'package:vehnway/Pages/drive/imu_collector_screen.dart';
import 'package:vehnway/Pages/auth/user_details_page.dart';
import 'package:vehnway/Pages/vehicle/vehicle_details.dart';
import 'package:vehnway/Pages/reports/reports_map_page.dart';
import 'package:vehnway/Pages/reports/create_report_page.dart';
import 'package:vehnway/Pages/reports/report_details_page.dart';
import 'package:vehnway/Pages/reports/my_contributions_page.dart';
import 'package:vehnway/Providers/connectivity_provider.dart';
import 'package:vehnway/home.dart';
import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/models/road_report_model.dart';
import 'package:vehnway/models/vehicle_model.dart';
import 'package:vehnway/services/page_transitions.dart';

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    const environment = String.fromEnvironment(
      'ENVIRONMENT',
      defaultValue: 'prod',
    );

    return MaterialApp(
      title: 'vehnWay',
      debugShowCheckedModeBanner: environment == 'test' || environment == 'dev',
      theme: ThemeData(
        primarySwatch: Colors.deepPurple,
        primaryColor: AppColors.primary,

        // primaryColor: Colors.deepPurple,
        useMaterial3: true,
        textTheme: GoogleFonts.outfitTextTheme(),
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: Brightness.light,
          background: AppColors.background,
        ),
        cardTheme: CardThemeData(
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.deepPurple[600],
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
      builder: (context, child) => ConnectivityWrapper(child: child!),
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case "/splash":
            return PageTransitions.fade(SplashPage());
          case "/onboarding":
            return PageTransitions.slideFromRight(OnboardingPage());
          case "/permissions":
            return PageTransitions.slideFromRight(PermissionsPage());
          case "/login":
            final emailArgs = settings.arguments as String?;
            return PageTransitions.fade(LoginPage(initialEmail: emailArgs));
          case "/signup":
            final emailArgs = settings.arguments as String?;
            return PageTransitions.fade(SignupPage(initialEmail: emailArgs));
          case "/verify-email":
            return PageTransitions.fade(EmailVerificationPage());
          case "/profile":
            return PageTransitions.fadeSlideUp(ProfilePage());
          case "/feedback":
            return PageTransitions.slideFromRight(const FeedbackPage());
          case "/dash":
            return PageTransitions.fade(DashboardPage());
          case "/imu":
            final useCamera = settings.arguments as bool? ?? true;
            return PageTransitions.slideFromBottom(
              ImuCollector(useCamera: useCamera),
            );
          case "/garage":
            return PageTransitions.scaleFade(GaragePage());
          case "/vehicle-details":
            final vehicle = settings.arguments as Vehicle?;
            return PageTransitions.slideFromBottom(
              VehicleDetailsPage(vehicle: vehicle!),
            );
          case "/analyze":
            return PageTransitions.slideFromBottom(DriveAnalyzePage());
          case "/home":
            return PageTransitions.fade(Home());
          // case "/map":
          //   return PageTransitions.scaleFade(MapPage());
          case "/user-details":
            final args = settings.arguments as Map<String, dynamic>;
            return PageTransitions.slideFromRight(
              UserDetailsPage(userId: args["userId"], email: args["email"]),
            );
          case "/loading":
            final args = settings.arguments as Map<String, dynamic>?;
            final duration =
                args?['duration'] as Duration? ?? const Duration(seconds: 3);
            final onComplete = args?['onComplete'] as VoidCallback?;
            return PageTransitions.fade(
              LoadingPage(duration: duration, onComplete: onComplete),
            );
          case "/drive-details":
            final args = settings.arguments as Drive?;
            final drive = args != null ? (args as Drive?) : null;
            return PageTransitions.slideFromBottom(
              DriveDetailsPage(drive: drive!),
            );

          case "/map-webview":
            return PageTransitions.slideFromBottom(MapWebviewScreen());
          case "/reports":
            return PageTransitions.fade(const ReportsMapPage());
          case "/create-report":
            return PageTransitions.fadeSlideUp(const CreateReportPage());
          case "/report-details":
            final report = settings.arguments as RoadReport;
            return PageTransitions.fadeSlideUp(
              ReportDetailsPage(report: report),
            );
          case "/my-contributions":
            return PageTransitions.fadeSlideUp(const MyContributionsPage());
          case "/bazaar":
            return PageTransitions.slideFromRight(const BazaarPage());
          case "/partner-webview":
            final args = settings.arguments as Map<String, String>;
            return PageTransitions.slideFromBottom(
              PartnerWebviewPage(
                partnerName: args['partnerName'] ?? '',
                url: args['url'] ?? '',
              ),
            );
          default:
            return null;
        }
      },
      initialRoute: "/splash",
    );
  }
}

// ─── Connectivity Wrapper ─────────────────────────────────────────────────────

/// Sits between [MaterialApp] and every navigated page via the `builder`
/// parameter. It listens to [ConnectivityProvider] and slides [OfflinePage]
/// over the current content whenever the device goes offline, then slides it
/// away again when connectivity is restored.
class ConnectivityWrapper extends StatelessWidget {
  final Widget child;
  const ConnectivityWrapper({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isOnline = context.select<ConnectivityProvider, bool>(
      (p) => p.isOnline,
    );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder:
          (widget, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(animation),
              child: widget,
            ),
          ),
      child:
          isOnline
              ? KeyedSubtree(key: const ValueKey('online'), child: child)
              : KeyedSubtree(
                key: const ValueKey('offline'),
                child: OfflinePage(
                  onRetry: () => context.read<ConnectivityProvider>().recheck(),
                ),
              ),
    );
  }
}
