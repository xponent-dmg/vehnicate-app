import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/Widgets/brand/brand.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  static const String _prefsOnboardingSeenKey = 'onboarding_seen';

  final PageController _pageController = PageController();
  int _currentIndex = 0;

  final List<_OnboardingItem> _items = const [
    _OnboardingItem(
      icon: Icons.directions_car_filled_rounded,
      title: 'Welcome to',
      accent: 'vehnicate.',
      description:
          'vehnicate is your connected driving companion for smarter and safer vehicle journeys.',
    ),
    _OnboardingItem(
      icon: Icons.analytics_rounded,
      title: 'Know your',
      accent: 'every drive.',
      description:
          'We analyze your trip and sensor data to help you understand ride quality, behavior, and road conditions.',
    ),
    _OnboardingItem(
      icon: Icons.emergency_share_rounded,
      title: 'Stay informed,',
      accent: 'stay ready.',
      description:
          'Get important driving insights and stay connected with tools designed to improve every trip.',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsOnboardingSeenKey, true);

    if (!mounted) return;

    final user = FirebaseAuth.instance.currentUser;
    Navigator.pushReplacementNamed(context, user != null ? '/home' : '/login');
  }

  void _nextPage() {
    if (_currentIndex == _items.length - 1) {
      _completeOnboarding();
      return;
    }

    _pageController.nextPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: BrandBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _completeOnboarding,
                    child: Text(
                      'SKIP',
                      style: BrandText.mono(color: AppColors.textBody),
                    ),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: _items.length,
                    onPageChanged: (index) {
                      setState(() {
                        _currentIndex = index;
                      });
                    },
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      return _OnboardingCard(item: item, index: index);
                    },
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(_items.length, (index) {
                    final isActive = index == _currentIndex;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      height: 8,
                      width: isActive ? 26 : 8,
                      decoration: BoxDecoration(
                        gradient: isActive ? AppGradients.cta : null,
                        color:
                            isActive
                                ? null
                                : Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: BrandButton(
                    onPressed: _nextPage,
                    label:
                        _currentIndex == _items.length - 1
                            ? 'Get started'
                            : 'Continue',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OnboardingCard extends StatelessWidget {
  const _OnboardingCard({required this.item, required this.index});

  final _OnboardingItem item;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: SizedBox(
            width: 200,
            height: 200,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        Color(0x4D9137CB),
                        Color(0x14BE326C),
                        Color(0x00000000),
                      ],
                      stops: [0, 0.46, 0.72],
                    ),
                  ),
                ),
                Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(32),
                    gradient: AppGradients.brand,
                    border: Border.all(color: AppColors.borderStrong),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF712E9F).withValues(alpha: 0.4),
                        blurRadius: 42,
                        offset: const Offset(0, 22),
                      ),
                    ],
                  ),
                  child: Icon(item.icon, size: 54, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 36),
        SectionLabel('0${index + 1} / 03'),
        const SizedBox(height: 12),
        Text(item.title, style: BrandText.display(size: 34)),
        GradientText(item.accent, style: BrandText.display(size: 34)),
        const SizedBox(height: 16),
        Text(
          item.description,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 15.5,
            height: 1.7,
          ),
        ),
      ],
    );
  }
}

class _OnboardingItem {
  const _OnboardingItem({
    required this.icon,
    required this.title,
    required this.accent,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String accent;
  final String description;
}
