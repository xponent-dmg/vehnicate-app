import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_nav_bar/google_nav_bar.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

/// Floating pill navigation with an optional round action button beside it.
class GnavBar extends StatelessWidget {
  const GnavBar({
    super.key,
    required this.selectedIndex,
    required this.onTabChange,
    this.action,
  });
  final int selectedIndex;
  final Function(int) onTabChange;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Row(
          children: [
            Expanded(child: _pill()),
            if (action != null) ...[const SizedBox(width: 12), action!],
          ],
        ),
      ),
    );
  }

  Widget _pill() {
    final radius = BorderRadius.circular(999);
    return Container(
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
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              borderRadius: radius,
              color: (AppColors.isLight
                      ? Colors.white
                      : const Color(0xFF1C1C21))
                  .withValues(alpha: 0.94),
              border: Border.all(color: AppColors.cardBorder),
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                // Five tabs: share out what's left after the icons and one
                // label. Where that's too little, show icons only.
                final label = MediaQuery.textScalerOf(context).scale(76);
                final room = (box.maxWidth - 6 * 22 - label) / 12;
                final labels = room >= 5;
                return GNav(
                  gap: labels ? 6 : 0,
                  color: AppColors.textMuted,
                  activeColor: Colors.white,
                  iconSize: 22,
                  tabBorderRadius: 999,
                  tabBackgroundGradient: AppGradients.cta,
                  textStyle: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: (labels ? room : (box.maxWidth - 6 * 22) / 12)
                        .clamp(5, 12),
                    vertical: 14,
                  ),
                  tabs: [
                    GButton(
                      icon: Icons.home_rounded,
                      text: labels ? 'Home' : '',
                      semanticLabel: "Home",
                    ),
                    GButton(
                      icon: Icons.insights_rounded,
                      text: labels ? 'Drives' : '',
                      semanticLabel: "Analytics",
                    ),
                    GButton(
                      icon: Icons.directions_car_rounded,
                      text: labels ? 'Garage' : '',
                      semanticLabel: "Garage",
                    ),
                    GButton(
                      icon: Icons.leaderboard_rounded,
                      text: labels ? 'Insights' : '',
                      semanticLabel: "Insights",
                    ),
                    GButton(
                      icon: Icons.groups_rounded,
                      text: labels ? 'Crews' : '',
                      semanticLabel: "Crews",
                    ),
                    GButton(
                      icon: Icons.storefront_rounded,
                      text: labels ? 'Bazaar' : '',
                      semanticLabel: "Bazaar",
                    ),
                  ],
                  selectedIndex: selectedIndex,
                  onTabChange: onTabChange,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
