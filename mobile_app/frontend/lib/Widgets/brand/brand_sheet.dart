import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

/// A small dark sheet from the bottom: icon, title, a line of text and up to
/// two buttons. Returns true when the main button is pressed.
Future<bool> showBrandSheet(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String primaryLabel,
  String? secondaryLabel,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final bottom = MediaQuery.paddingOf(ctx).bottom;
      return Container(
        margin: EdgeInsets.fromLTRB(12, 0, 12, 12 + bottom),
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: AppColors.borderStrong),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.heroTeal.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: AppColors.heroTeal, size: 22),
            ),
            const SizedBox(height: 16),
            Text(title, style: BrandText.display(size: 24)),
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 14,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                if (secondaryLabel != null) ...[
                  Expanded(
                    child: BrandButton(
                      label: secondaryLabel,
                      secondary: true,
                      height: 48,
                      onPressed: () => Navigator.pop(ctx, false),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: BrandButton(
                    label: primaryLabel,
                    height: 48,
                    onPressed: () => Navigator.pop(ctx, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
  return result ?? false;
}
