// lib/core/constants/app_gradients.dart
//
// Design tokens mirroring the vehnicate.com visual system (index.css):
// pure-black canvas, deep purple → pink brand gradient, pink CTA glow,
// glass cards with a faint pink hairline, mono uppercase labels.

import 'package:flutter/material.dart';

class AppColors {
  /// Set from the saved theme before the app builds (see ThemeController).
  static bool isLight = false;

  /// Foreground "ink": white on dark, near-black on light. Use with alpha
  /// for subtle fills and lines.
  static Color get ink => isLight ? const Color(0xFF111114) : Colors.white;

  // ── Brand (vehnicate.com --brand-*) ────────────────────────────────────────
  static const Color brandPurple = Color(0xFF32055C);
  static const Color brandPink = Color(0xFFBE326C);
  static const Color brandPurpleSoft = Color(0xFF7C3AED);
  static const Color brandPinkSoft = Color(0xFFEC4899);
  static const Color heroViolet = Color(0xFFA866FA);
  static const Color heroPink = Color(0xFFE55D9F);
  static const Color heroBlush = Color(0xFFF0A2C7);
  static const Color labelLilac = Color(0xFFBF87D7);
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
  static const Color primary = heroPink;
  static Color get secondary =>
      isLight ? const Color(0xFFFFFFFF) : const Color(0xFF101014);
  static const Color accent = heroViolet;
  static const Color logoPurple = brandPurpleSoft;
  static const Color lightPurple = Color(0xFFC587F0);
  static Color get darkPurple =>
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
  static const Color info = Color(0xFFC587F0);
  static const Color success = liveGreen;
  static const Color danger = Color(0xFFF87171);
  static const Color logout = Color(0xFFF87171);
  static const Color delete = Color(0xCCEF4444);

  // Accents
  static const Color mutedPurple = Color(0xFF9949D3);
  static const Color vividPurple = Color(0xFF8A2BE2);
  static const Color vibrantPurple = brandPink;
  static const Color deepPurpleAccent = Color(0xFF37115D);
  static const Color buttonBlue = brandPink; // primary CTA colour
  static Color get divider => border;

  // Severity/Event Colors (from Drive Details)
  static const Color severityCritical = Color(0xFFEF4444);
  static const Color severityHigh = Color(0xFFF87171);
  static const Color severityMedium = Color(0xFFFBBF24);
  static const Color severityLow = Color(0xFFA866FA);
  static const Color severityInfo = Color(0xFFE779AE);
  static const Color severitySuccess = liveGreen;

  // Chart/Misc Colors
  static const Color chartYellow = Color(0xFFFCD34D);
  static const Color chartAmber = Color(0xFFFBBF24);
  static const Color chartGold = Color(0xFFFEF08A);
}

class AppGradients {
  /// Page canvas: black with a faint purple lift toward the bottom.
  static LinearGradient get mainBackground => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppColors.darkBackground, AppColors.darkBackground],
  );

  /// --gradient-brand
  static const LinearGradient brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.brandPurple, AppColors.brandPink],
  );

  /// --gradient-cta (primary buttons)
  static const LinearGradient cta = LinearGradient(
    begin: Alignment(-1, -0.4),
    end: Alignment(1, 0.4),
    colors: [AppColors.brandPinkSoft, Color(0xFFBE185D)],
  );

  /// .hero-gradient (gradient headline text)
  static const LinearGradient heroText = LinearGradient(
    begin: Alignment(-1, -0.2),
    end: Alignment(1, 0.2),
    stops: [0.05, 0.62, 1],
    colors: [AppColors.heroViolet, AppColors.heroPink, AppColors.heroBlush],
  );

  static const LinearGradient primaryGradient = brand;
}

class ShimmerConstants {
  static Color get shimmerBase =>
      AppColors.isLight ? const Color(0xFFE4E4EA) : const Color(0xFF0A0A0C);
  static Color get shimmerHighlight =>
      AppColors.isLight ? const Color(0xFFF4F4F7) : const Color(0xFF1F1F26);
}
