import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_nav_bar/google_nav_bar.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

/// Floating glass pill navigation, styled after vehnicate.com's float cards.
class GnavBar extends StatelessWidget {
  const GnavBar({
    super.key,
    required this.selectedIndex,
    required this.onTabChange,
  });
  final int selectedIndex;
  final Function(int) onTabChange;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(999);
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(17, 0, 17, 16),
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 30,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                borderRadius: radius,
                color: const Color(0xFF101014).withValues(alpha: 0.78),
                border: Border.all(color: AppColors.borderStrong),
              ),
              child: GNav(
                gap: 8,
                color: AppColors.textMuted,
                activeColor: Colors.white,
                iconSize: 22,
                tabBorderRadius: 999,
                tabBackgroundGradient: AppGradients.cta,
                tabShadow: [
                  BoxShadow(
                    color: AppColors.brandPink.withValues(alpha: 0.35),
                    blurRadius: 18,
                  ),
                ],
                textStyle: GoogleFonts.inter(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 13,
                ),
                tabs: const [
                  GButton(
                    icon: Icons.home_rounded,
                    text: 'Home',
                    semanticLabel: "Home",
                  ),
                  GButton(
                    icon: Icons.insights_rounded,
                    text: 'Analytics',
                    semanticLabel: "Analytics",
                  ),
                  GButton(
                    icon: Icons.directions_car_rounded,
                    text: 'Garage',
                    semanticLabel: "Garage",
                  ),
                ],
                selectedIndex: selectedIndex,
                onTabChange: onTabChange,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
