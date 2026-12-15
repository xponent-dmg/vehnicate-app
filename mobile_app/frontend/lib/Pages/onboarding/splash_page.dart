import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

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
      duration: const Duration(milliseconds: 3000),
      vsync: this,
    )..addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _animationCompleted = true;
        _tryNavigate();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FlutterNativeSplash.remove();
      Future<void>.delayed(const Duration(milliseconds: 150), () {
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

  Future<void> _decideNextRoute() async {
    await Future.delayed(const Duration(milliseconds: 500));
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
      backgroundColor: AppColors.darkBackground,
      body: BrandBackground(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final appear = _phase(0.0, 0.28, Curves.easeOutCubic);
                final merge = _phase(0.42, 0.72, Curves.easeInOutCubic);
                final settle = _phase(0.72, 1.0, Curves.easeOutCubic);
                final style = GoogleFonts.ledger(
                  fontSize: 46,
                  height: 1.1,
                  color: Colors.white,
                  letterSpacing: -0.5,
                );

                Widget kept(String text) => Text(text, style: style);

                Widget dropped(String text, {Color? color}) => ClipRect(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: 1 - merge,
                    child: Opacity(
                      opacity: (1 - merge * 1.6).clamp(0.0, 1.0),
                      child: Text(text, style: style.copyWith(color: color)),
                    ),
                  ),
                );

                return Opacity(
                  opacity: appear,
                  child: Transform.translate(
                    offset: Offset(0, 18 * (1 - appear)),
                    child: Transform.scale(
                      scale: 1 + 0.04 * settle,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: ShaderMask(
                              blendMode: BlendMode.srcIn,
                              shaderCallback:
                                  (rect) => LinearGradient(
                                    colors: [
                                      for (final c in const [
                                        AppColors.heroViolet,
                                        AppColors.heroPink,
                                        AppColors.heroBlush,
                                      ])
                                        Color.lerp(Colors.white, c, merge)!,
                                    ],
                                  ).createShader(rect),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  kept('veh'),
                                  dropped('icle'),
                                  dropped(' + ', color: AppColors.heroPink),
                                  dropped('commu'),
                                  kept('nicate'),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Opacity(
                            opacity: settle,
                            child: Text(
                              'vehicle + communication',
                              style: GoogleFonts.inter(
                                color: AppColors.textMuted,
                                fontSize: 13,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
