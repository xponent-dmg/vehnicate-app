import 'package:vehnway/Pages/insights/leaderboard_section.dart';
import 'package:vehnway/Pages/bazaar/bazaar_page.dart';
import 'package:vehnway/Widgets/brand/sub_page.dart';
import 'package:vehnway/Pages/crews/crew_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vehnway/core/theme/theme_controller.dart';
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
import 'package:vehnway/Pages/onboarding/loading_page.dart';
import 'package:vehnway/Pages/onboarding/splash_page.dart';
import 'package:vehnway/Pages/onboarding/offline_page.dart';
import 'package:vehnway/Pages/auth/signup_page.dart';
import 'package:vehnway/Pages/auth/email_verification_page.dart';
import 'package:vehnway/Pages/drive/imu_collector_screen.dart';
import 'package:vehnway/Pages/drive/trip_pip_view.dart';
import 'package:vehnway/services/pip_service.dart';
import 'package:vehnway/Pages/auth/user_details_page.dart';
import 'package:vehnway/Pages/vehicle/vehicle_details.dart';
import 'package:vehnway/Providers/connectivity_provider.dart';
import 'package:vehnway/home.dart';
import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/models/vehicle_model.dart';
import 'package:vehnway/services/page_transitions.dart';

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ThemeController.light,
      builder: (context, _, __) => _app(),
    );
  }

  Widget _app() {
    return MaterialApp(
      title: 'vehnWay',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(),
      builder:
          (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value:
                AppColors.isLight
                    ? SystemUiOverlayStyle.dark
                    : SystemUiOverlayStyle.light,
            child: ValueListenableBuilder<bool>(
              valueListenable: PipService.inPip,
              // The app stays underneath, untouched, while the window shows.
              builder:
                  (context, inPip, app) => Stack(
                    children: [
                      Offstage(offstage: inPip, child: app),
                      if (inPip) const Positioned.fill(child: TripPipView()),
                    ],
                  ),
              child: ConnectivityWrapper(child: child!),
            ),
          ),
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
          case "/dash":
            return PageTransitions.fade(DashboardPage());
          case "/imu":
            final useCamera = settings.arguments as bool? ?? true;
            return PageTransitions.slideFromBottom(
              ImuCollector(useCamera: useCamera),
            );
          case "/bazaar":
            return PageTransitions.slideFromRight(
              const SubPage(title: 'Bazaar', child: BazaarPage()),
            );
          case "/leaderboard":
            return PageTransitions.slideFromRight(
              const SubPage(title: 'Leaderboard', child: LeaderboardSection()),
            );
          case "/crew":
            return PageTransitions.slideFromRight(const CrewPage());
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
          default:
            return null;
        }
      },
      initialRoute: "/splash",
    );
  }
}

TextTheme _textTheme(TextTheme base) {
  // Body copy in Inter; headings in Ledger, matching vehnicate.com.
  final body = GoogleFonts.interTextTheme(
    base,
  ).apply(bodyColor: AppColors.textBody, displayColor: AppColors.text);
  final head = GoogleFonts.ledgerTextTheme(
    base,
  ).apply(bodyColor: AppColors.text, displayColor: AppColors.text);
  return body.copyWith(
    displayLarge: head.displayLarge,
    displayMedium: head.displayMedium,
    displaySmall: head.displaySmall,
    headlineLarge: head.headlineLarge,
    headlineMedium: head.headlineMedium,
    headlineSmall: head.headlineSmall,
    titleLarge: head.titleLarge,
  );
}

ThemeData _buildTheme() {
  final light = AppColors.isLight;
  final base = ThemeData(
    brightness: light ? Brightness.light : Brightness.dark,
    useMaterial3: true,
  );
  final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(999));
  OutlineInputBorder field(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: c),
  );
  return base.copyWith(
    primaryColor: AppColors.primary,
    scaffoldBackgroundColor: AppColors.darkBackground,
    canvasColor: AppColors.darkBackground,
    textTheme: _textTheme(base.textTheme),
    colorScheme: (light ? ColorScheme.light : ColorScheme.dark)(
      primary: AppColors.heroTeal,
      onPrimary: Colors.white,
      secondary: AppColors.heroBlue,
      onSecondary: Colors.white,
      surface: AppColors.background,
      onSurface: AppColors.text,
      error: AppColors.error,
    ),
    appBarTheme: AppBarTheme(
      systemOverlayStyle:
          light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      foregroundColor: AppColors.text,
    ),
    dividerColor: AppColors.border,
    dividerTheme: DividerThemeData(color: AppColors.border, thickness: 1),
    cardTheme: CardThemeData(
      color: AppColors.cardFill,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppColors.cardBorder),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppColors.border),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.brandTeal,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: pill,
        textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.brandTeal,
        foregroundColor: Colors.white,
        shape: pill,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        side: BorderSide(color: AppColors.borderStrong),
        shape: pill,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.heroTeal),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.brandTeal,
      foregroundColor: Colors.white,
      shape: StadiumBorder(),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.cardFill,
      hintStyle: TextStyle(color: AppColors.textMuted),
      labelStyle: TextStyle(color: AppColors.textMuted),
      border: field(AppColors.border),
      enabledBorder: field(AppColors.border),
      focusedBorder: field(AppColors.brandTealSoft),
      errorBorder: field(AppColors.error),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.heroTeal,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.background,
      contentTextStyle: GoogleFonts.inter(color: AppColors.text),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.border),
      ),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.brandTealSoft,
      selectionColor: Color(0x660A7791),
      selectionHandleColor: AppColors.brandTealSoft,
    ),
  );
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
