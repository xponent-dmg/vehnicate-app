import 'package:flutter/material.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

class ProfileConstants {
  // Colors
  static const Color primaryBackground = AppColors.deepBlack;
  static Color get cardBackground => AppColors.darkBackground;
  static const Color accentPurple = AppColors.mutedPurple;
  static const Color lightPurple = AppColors.vividPurple;
  static const Color darkPurple = AppColors.deepPurpleAccent;
  static const Color logoutRed = AppColors.logout;
  static const Color deleteRed = AppColors.delete;
  static Color get dividerColor => AppColors.divider;

  static LinearGradient gradient = AppGradients.mainBackground;

  // Text Styles
  static TextStyle get nameStyle => TextStyle(
    color: AppColors.text,
    fontSize: 20,
    fontWeight: FontWeight.w700,
  );

  static TextStyle get usernameStyle => TextStyle(
    color: AppColors.text,
    fontSize: 13,
    fontWeight: FontWeight.w500,
  );

  static TextStyle get sectionTitleStyle => TextStyle(
    color: AppColors.text,
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );

  static TextStyle get labelStyle => TextStyle(
    color: AppColors.ink.withValues(alpha: 0.7),
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );

  static TextStyle get valueStyle => TextStyle(
    color: AppColors.text,
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );

  static const TextStyle logoutStyle = TextStyle(
    color: logoutRed,
    fontSize: 10,
    fontWeight: FontWeight.w600,
  );

  static const TextStyle deleteStyle = TextStyle(
    color: deleteRed,
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );

  static TextStyle get metricValueStyle => TextStyle(
    color: AppColors.text,
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );

  static TextStyle get metricLabelStyle => TextStyle(
    color: AppColors.text,
    fontSize: 10,
    fontWeight: FontWeight.w700,
  );

  // Dimensions
  static const double cardHeight = 50.0;
  static const double cardRadius = 8.0;
  static const double avatarSize = 87.0;
  static const double metricCircleSize = 60.0;
  static const double horizontalPadding = 28.0;
}
