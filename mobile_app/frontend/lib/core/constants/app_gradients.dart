// lib/core/constants/app_gradients.dart
//
// Design tokens: pure-black canvas, deep ocean teal → misty teal gradients,
// glass cards with a faint hairline.

import 'package:flutter/material.dart';

class AppColors {
  /// Set from the saved theme before the app builds (see ThemeController).
  static bool isLight = false;

  /// Foreground "ink": white on dark, near-black on light. Use with alpha
  /// for subtle fills and lines.
  static Color get ink => isLight ? const Color(0xFF111114) : Colors.white;

  // ── Brand ──────────────────────────────────────────────────────────────────
  static const Color brandDeep = Color(0xFF002B3A);
  static const Color brandTeal = Color(0xFF0A7791);
  static const Color brandBlueSoft = Color(0xFF155E75);
  static const Color brandTealSoft = Color(0xFF1B93AF);
  static const Color heroBlue = Color(0xFF4C9DB5);
  static const Color heroTeal = Color(0xFF2A9DB7);
  static const Color heroMist = Color(0xFFA9D8E3);
  static const Color labelTeal = Color(0xFF8FBAC6);
  static const Color liveGreen = Color(0xFF74DDA6);

  // Text
  static Color get text =>
      isLight ? const Color(0xFF111114) : const Color(0xFFFFFFFF);
  static Color get textBody =>
      isLight ? const Color(0xFF3F3F46) : const Color(0xFFD1D5DB);
  static Color get textMuted =>
      isLight ? const Color(0xFF6B6B76) : const Color(0xFF9CA3AF);

  // Hairlines / glass
  static Color get border =>
      isLight ? const Color(0x1A000000) : const Color(0x1FFFFFFF);
  static Color get borderStrong =>
      isLight ? const Color(0x33000000) : const Color(0x3DFFFFFF);
  static Color get cardFill =>
      isLight ? const Color(0xFFFFFFFF) : const Color(0xFF16161A);
  static Color get cardBorder =>
      isLight ? const Color(0x12000000) : const Color(0x0FFFFFFF);

  // ── Legacy names, re-pointed at the new palette ───────────────────────────
  static const Color primary = heroTeal;
  static Color get secondary =>
      isLight ? const Color(0xFFFFFFFF) : const Color(0xFF101014);
  static const Color accent = heroBlue;
  static const Color logoTeal = brandBlueSoft;
  static const Color lightTeal = Color(0xFF6FBBCD);
  static Color get darkTeal =>
      isLight ? const Color(0xFFF4F4F7) : const Color(0xFF0A0A0C);

  // Backgrounds
  static Color get background =>
      isLight ? const Color(0xFFFFFFFF) : const Color(0xFF101014);
  static Color get darkBackground =>
      isLight ? const Color(0xFFF2F2F5) : const Color(0xFF000000);
  static Color get surface =>
      isLight ? const Color(0xFFFFFFFF) : const Color(0xFF18181D);
  static Color get cardBackground =>
      isLight ? const Color(0xFFFFFFFF) : const Color(0xFF101014);
  static const Color deepBlack = Color(0xFF000000);
  static Color get deepBlueBackground =>
      isLight ? const Color(0xFFF4F4F7) : const Color(0xFF0A0A0C);
  static Color get darkGreyBackground =>
      isLight ? const Color(0xFFF4F4F7) : const Color(0xFF0A0A0C);

  // Status Colors
  static const Color error = Color(0xFFF87171);
  static const Color warning = Color(0xFFFBBF24);
  static const Color info = Color(0xFF6FBBCD);
  static const Color success = liveGreen;
  static const Color danger = Color(0xFFF87171);
  static const Color logout = Color(0xFFF87171);
  static const Color delete = Color(0xCCEF4444);

  // Accents
  static const Color mutedTeal = Color(0xFF2A8AA3);
  static const Color vividTeal = Color(0xFF1583A0);
  static const Color vibrantTeal = brandTeal;
  static const Color deepTealAccent = Color(0xFF063646);
  static const Color buttonBlue = brandTeal; // primary CTA colour
  static Color get divider => border;

  // Severity/Event Colors (from Drive Details)
  static const Color severityCritical = Color(0xFFEF4444);
  static const Color severityHigh = Color(0xFFF87171);
  static const Color severityMedium = Color(0xFFFBBF24);
  static const Color severityLow = Color(0xFF4C9DB5);
  static const Color severityInfo = Color(0xFF3FB0C9);
  static const Color severitySuccess = liveGreen;

  // Chart/Misc Colors
  static const Color chartYellow = Color(0xFFFCD34D);
  static const Color chartAmber = Color(0xFFFBBF24);
  static const Color chartGold = Color(0xFFFEF08A);
}

class AppGradients {
  /// Page canvas: plain, the glow comes from BrandBackground.
  static LinearGradient get mainBackground => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppColors.darkBackground, AppColors.darkBackground],
  );

  /// --gradient-brand
  static const LinearGradient brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.brandDeep, AppColors.brandTeal],
  );

  /// --gradient-cta (primary buttons)
  static const LinearGradient cta = LinearGradient(
    begin: Alignment(-1, -0.4),
    end: Alignment(1, 0.4),
    colors: [AppColors.brandTealSoft, Color(0xFF015973)],
  );

  /// .hero-gradient (gradient headline text)
  static const LinearGradient heroText = LinearGradient(
    begin: Alignment(-1, -0.2),
    end: Alignment(1, 0.2),
    stops: [0.05, 0.62, 1],
    colors: [AppColors.heroBlue, AppColors.heroTeal, AppColors.heroMist],
  );

  static const LinearGradient primaryGradient = brand;
}

class ShimmerConstants {
  static Color get shimmerBase =>
      AppColors.isLight ? const Color(0xFFE4E4EA) : const Color(0xFF0A0A0C);
  static Color get shimmerHighlight =>
      AppColors.isLight ? const Color(0xFFF4F4F7) : const Color(0xFF1F1F26);
}
