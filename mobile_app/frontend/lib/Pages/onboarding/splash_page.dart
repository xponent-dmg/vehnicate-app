import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vehnway/Pages/profile/constants/profile_constants.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/services/auth_service.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});
  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  static const String _prefsOnboardingSeenKey = 'onboarding_seen';
  late AnimationController _controller;
  late Animation<double> _animation;
  late Animation<double> _logoScale;
  late Animation<double> _logoOpacity;
  late Animation<Offset> _textOffset;
  late Animation<double> _textOpacity;
  bool _showFinalText = false;
  bool _navigated = false;
  bool _animationCompleted = false;
  bool _profileLoadFailed = false;
  bool _isRetryingProfile = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FlutterNativeSplash.remove();
      Future<void>.delayed(const Duration(milliseconds: 100), () {
        if (mounted) {
          _controller.forward();
        }
      });
    });
    _controller = AnimationController(
      duration: Duration(milliseconds: 1500),
      vsync: this,
    );
    _animation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    )..addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        setState(() {
          _showFinalText = true;
        });
        _animationCompleted = true;
        _tryNavigate();
      }
    });
    _logoScale = Tween<double>(begin: 0.78, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0, 0.6, curve: Curves.easeOutBack),
      ),
    );
    _logoOpacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0, 0.35, curve: Curves.easeOut),
      ),
    );
    _textOffset = Tween<Offset>(
      begin: const Offset(0, 0.35),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.25, 0.75, curve: Curves.easeOut),
      ),
    );
    _textOpacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.25, 0.55, curve: Curves.easeOut),
      ),
    );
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
    if (user == null) {
      _navigated = true;
      Navigator.pushReplacementNamed(context, '/login');
      return;
    }

    final isUnverifiedPasswordUser =
        !user.emailVerified &&
        user.providerData.every((info) => info.providerId == 'password');
    if (isUnverifiedPasswordUser) {
      _navigated = true;
      Navigator.pushReplacementNamed(context, '/verify-email');
      return;
    }

    final userProvider = context.read<UserProvider>();
    if (userProvider.currentUser == null) {
      await userProvider.loadUserByFirebaseUid(user.uid);
    }
    if (!mounted || _navigated) return;

    if (userProvider.currentUser != null) {
      _navigated = true;
      Navigator.pushReplacementNamed(context, '/home');
      return;
    }

    setState(() {
      _profileLoadFailed = true;
      _isRetryingProfile = false;
    });
  }

  Future<void> _retryProfileLoad() async {
    if (_isRetryingProfile) return;
    setState(() {
      _isRetryingProfile = true;
    });
    await _decideNextRoute();
  }

  Future<void> _signOutToLogin() async {
    await AuthService().signOut();
    if (!mounted || _navigated) return;
    _navigated = true;
    Navigator.pushReplacementNamed(context, '/login');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          // gradient: LinearGradient(
          //   colors: [const Color(0xFF000000), const Color(0xFF32055C), const Color(0xFFBE326C)],
          //   begin: Alignment.topCenter,
          //   end: Alignment.bottomCenter,
          // ),
          gradient: ProfileConstants.gradient,
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center, // center vertically
            children: [
              FadeTransition(
                opacity: _logoOpacity,
                child: ScaleTransition(
                  scale: _logoScale,
                  child: Image.asset(
                    'assets/images/vehnway_logo.png',
                    width: 150,
                    height: 150,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              SizedBox(height: 20), // spacing between image and text
              FadeTransition(
                opacity: _textOpacity,
                child: SlideTransition(
                  position: _textOffset,
                  child: AnimatedBuilder(
                    animation: _animation,
                    builder: (context, child) {
                      return Text(
                        _showFinalText ? "vehnicate" : "vehicles+communicate",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          letterSpacing:
                              Tween<double>(
                                begin: 0,
                                end: -1,
                              ).animate(_animation).value,
                        ),
                      );
                    },
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, MediaQuery.of(context).size.height / 3),
                child: Text(
                  "vehnicate@2026",
                  style: TextStyle(
                    color: const Color.fromARGB(255, 255, 255, 255),
                    fontSize: 14,
                  ),
                ),
              ),
              if (_profileLoadFailed) ...[
                const SizedBox(height: 28),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    children: [
                      Text(
                        'Could not load your profile. Please check your connection and try again.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ElevatedButton(
                            onPressed:
                                _isRetryingProfile ? null : _retryProfileLoad,
                            child:
                                _isRetryingProfile
                                    ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                    : const Text('Retry'),
                          ),
                          const SizedBox(width: 12),
                          OutlinedButton(
                            onPressed:
                                _isRetryingProfile ? null : _signOutToLogin,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.5),
                              ),
                            ),
                            child: const Text('Sign Out'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
