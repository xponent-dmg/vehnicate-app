import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:vehnway/services/start_drive_widget.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});
  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  static const String _prefsOnboardingSeenKey = 'onboarding_seen';
  late final AnimationController _controller;
  bool _navigated = false;
  bool _animationCompleted = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 3600),
      vsync: this,
    )..addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _animationCompleted = true;
        _tryNavigate();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FlutterNativeSplash.remove();
      // Opened from the home screen widget: go straight to the drive.
      if (StartDriveWidget.requested.value) {
        _decideNextRoute(wait: Duration.zero);
        return;
      }
      // Make sure the serif face is ready so the first frame isn't a fallback.
      GoogleFonts.pendingFonts([GoogleFonts.tinos()])
          .timeout(const Duration(seconds: 2), onTimeout: () => const [])
          .catchError((_) => const <void>[])
          .whenComplete(() {
            if (mounted) _controller.forward();
          });
    });
  }

  /// Value of [_controller] remapped to [begin]..[end] with [curve].
  double _phase(double begin, double end, [Curve curve = Curves.easeInOut]) {
    final t = ((_controller.value - begin) / (end - begin)).clamp(0.0, 1.0);
    return curve.transform(t);
  }

  void _tryNavigate() {
    if (!_animationCompleted) return;
    _decideNextRoute();
  }

  Future<void> _decideNextRoute({
    Duration wait = const Duration(milliseconds: 500),
  }) async {
    await Future.delayed(wait);
    if (!mounted || _navigated) return;

    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final hasSeenOnboarding = prefs.getBool(_prefsOnboardingSeenKey) ?? false;

    if (!hasSeenOnboarding) {
      _navigated = true;
      Navigator.pushReplacementNamed(context, '/onboarding');
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    _navigated = true;
    Navigator.pushReplacementNamed(context, user != null ? '/home' : '/login');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              // 0–1.0s full words, 1.0–2.2s pieces collapse, then the
              // merged word settles in (same timing as the web intro).
              final collapse = _phase(0.28, 0.61, Curves.easeInOutCubic);
              final fade = _phase(0.28, 0.58, Curves.easeOut);
              final settle = _phase(0.61, 0.80, Curves.easeOutCubic);
              // Tinos is metric-compatible with Times New Roman (web intro).
              final style = GoogleFonts.tinos(
                fontSize: 32,
                height: 1,
                color: Colors.white,
              );

              Widget piece(String text) => ClipRect(
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1 - collapse,
                  child: Opacity(
                    opacity: 1 - fade,
                    child: Text(text, style: style),
                  ),
                ),
              );

              if (settle > 0) {
                return Opacity(
                  opacity: settle,
                  child: Transform.scale(
                    scale: 0.96 + 0.04 * settle,
                    child: Text('vehnicate', style: style),
                  ),
                );
              }
              return FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text('veh', style: style),
                    piece('icles'),
                    piece(' + '),
                    piece('commu'),
                    Text('nicate', style: style),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
