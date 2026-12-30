import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

/// In-app messages: a dark card with a coloured icon, like the rest of the app.
class CustomSnackBar {
  // --- DEBOUNCE TRACKING VARIABLES ---
  static DateTime? _lastShown;
  static const _debounceDuration = Duration(seconds: 2);

  /// Shows a success snackbar
  static void showSuccess(BuildContext context, String message) {
    _showSnackBar(
      context,
      message: message,
      icon: Icons.check_circle_rounded,
      accent: AppColors.liveGreen,
    );
  }

  /// Shows an error snackbar
  static void showError(BuildContext context, String message) {
    _showSnackBar(
      context,
      message: message,
      icon: Icons.error_outline_rounded,
      accent: AppColors.error,
    );
  }

  /// Shows a warning snackbar
  static void showWarning(BuildContext context, String message) {
    _showSnackBar(
      context,
      message: message,
      icon: Icons.warning_amber_rounded,
      accent: AppColors.warning,
    );
  }

  /// Shows an info snackbar
  static void showInfo(BuildContext context, String message) {
    _showSnackBar(
      context,
      message: message,
      icon: Icons.info_outline_rounded,
      accent: AppColors.heroTeal,
    );
  }

  /// Shows a custom snackbar with full customization
  static void showCustom(
    BuildContext context, {
    required String message,
    IconData? icon,
    Color? backgroundColor,
    Color? iconColor,
    Color? textColor,
    Duration duration = const Duration(seconds: 3),
  }) {
    _showSnackBar(
      context,
      message: message,
      icon: icon,
      accent: iconColor ?? backgroundColor ?? AppColors.heroTeal,
      textColor: textColor,
      duration: duration,
    );
  }

  static void _showSnackBar(
    BuildContext context, {
    required String message,
    IconData? icon,
    required Color accent,
    Color? textColor,
    // Bumped default duration slightly so users have time to read/expand
    Duration duration = const Duration(seconds: 5),
  }) {
    if (!context.mounted) return;

    // --- DEBOUNCE LOGIC ---
    final now = DateTime.now();
    if (_lastShown != null && now.difference(_lastShown!) < _debounceDuration) {
      return; // Ignore rapid-fire calls entirely
    }
    _lastShown = now;
    // ----------------------

    // Define the state variable OUTSIDE the builder so it remembers
    // its state during rebuilds of the snackbar content.
    bool isExpanded = false;
    final bool hasLongMessage = message.length > 60;

    // If the message is long, we set the native duration to 1 minute to give
    // the user time to read it if they click "View More".
    // We will manually close it after the original [duration] (e.g. 5s)
    // if the user has NOT expanded it.
    final Duration finalDuration =
        hasLongMessage ? const Duration(minutes: 1) : duration;

    final messenger = ScaffoldMessenger.of(context);

    // Clear any lingering snackbars instantly before showing the new one
    messenger.removeCurrentSnackBar();

    ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? controller;
    var isClosed = false;

    controller = messenger.showSnackBar(
      SnackBar(
        content: StatefulBuilder(
          builder: (context, setState) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (icon != null) ...[
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: accent, size: 18),
                  ),
                  const SizedBox(width: 12),
                ],

                // Main Text and "View More" area
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(
                      top: 6.0,
                    ), // Align text nicely with the icon
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          message,
                          maxLines: isExpanded ? null : 2,
                          overflow:
                              isExpanded
                                  ? TextOverflow.visible
                                  : TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor ?? AppColors.text,
                            fontSize: 14,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                          ),
                        ),

                        // Only show the toggle if the message is relatively long
                        if (hasLongMessage)
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                isExpanded = !isExpanded;
                              });
                            },
                            child: Padding(
                              padding: const EdgeInsets.only(top: 6.0),
                              child: Text(
                                isExpanded ? "Show Less" : "View More",
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // Copy Button - Only shown if expanded
                if (isExpanded) ...[
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: message));
                    },
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.copy_rounded,
                        color: AppColors.textMuted,
                        size: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                // Cancel (X) Button
                GestureDetector(
                  onTap: () {
                    messenger.hideCurrentSnackBar();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      color: AppColors.textMuted,
                      size: 18,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        dismissDirection:
            DismissDirection.horizontal, // Keeps swipe-to-dismiss active
        backgroundColor: AppColors.surface,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.borderStrong),
        ),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        duration: finalDuration,
        elevation: 0,
        onVisible: () {
          if (hasLongMessage) {
            Timer(duration, () {
              // If the snackbar is NOT expanded after the initial duration (5s), close it.
              // If it IS expanded, leave it open (it will close after finalDuration, i.e., 1 min).
              if (!isExpanded && !isClosed && context.mounted) {
                controller?.close();
              }
            });
          }
        },
      ),
    );
    controller.closed.then((_) => isClosed = true);
  }
}
