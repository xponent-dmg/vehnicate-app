import 'package:flutter/material.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

class DriveDetailsConstants {
  // Colors
  static const Color primaryBackground = AppColors.deepBlack;
  static Color cardBackground = AppColors.background;
  static const Color accentPurple = AppColors.mutedPurple;
  static const Color lightPurple = AppColors.vividPurple;
  static const Color darkPurple = AppColors.deepPurpleAccent;
  static const Color successGreen = AppColors.success;
  static const Color warningRed = AppColors.danger;
  static const Color warningOrange = Colors.orange;
  static Color dividerColor = AppColors.divider;

  // Text Styles
  static TextStyle titleStyle = TextStyle(
    color: AppColors.text,
    fontSize: 20,
    fontWeight: FontWeight.w700,
  );

  static TextStyle subtitleStyle = TextStyle(
    color: AppColors.ink.withValues(alpha: 0.7),
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );

  static TextStyle cardTitleStyle = TextStyle(
    color: AppColors.text,
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );

  static TextStyle metricValueStyle = TextStyle(
    color: AppColors.text,
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );

  static TextStyle metricLabelStyle = TextStyle(
    color: AppColors.ink.withValues(alpha: 0.7),
    fontSize: 12,
    fontWeight: FontWeight.w500,
  );

  static TextStyle improvementStyle = TextStyle(
    color: AppColors.text,
    fontSize: 20,
    fontWeight: FontWeight.w700,
  );

  // Dimensions
  static const double cardRadius = 12.0;
  static const double horizontalPadding = 24.0;
  static const double chartHeight = 200.0;
}
