import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

/// A sheet with one text box, for a crew name or an invite code. Returns the
/// text, or null if dismissed.
Future<String?> showCrewTextSheet(
  BuildContext context, {
  required String title,
  required String message,
  required String hint,
  required String button,
  String initial = '',
  bool code = false,
}) {
  final controller = TextEditingController(text: initial);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final inset = MediaQuery.viewInsetsOf(ctx).bottom;
      final bottom = MediaQuery.paddingOf(ctx).bottom;
      void done() {
        final v = controller.text.trim();
        if (v.isNotEmpty) Navigator.pop(ctx, v);
      }

      return Padding(
        padding: EdgeInsets.only(bottom: inset),
        child: Container(
          margin: EdgeInsets.fromLTRB(12, 0, 12, 12 + (inset > 0 ? 0 : bottom)),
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
              const SizedBox(height: 18),
              TextField(
                controller: controller,
                autofocus: true,
                maxLength: code ? 6 : 30,
                textCapitalization:
                    code
                        ? TextCapitalization.characters
                        : TextCapitalization.words,
                textAlign: code ? TextAlign.center : TextAlign.start,
                onSubmitted: (_) => done(),
                style:
                    code
                        ? BrandText.metric(
                          size: 30,
                          weight: FontWeight.w400,
                        ).copyWith(letterSpacing: 8)
                        : TextStyle(color: AppColors.text, fontSize: 16),
                decoration: InputDecoration(
                  hintText: hint,
                  counterText: '',
                  hintStyle: TextStyle(
                    color: AppColors.textMuted.withValues(alpha: 0.6),
                    letterSpacing: code ? 8 : 0,
                    fontSize: code ? 26 : 16,
                  ),
                  filled: true,
                  fillColor: AppColors.cardFill,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: AppColors.cardBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(
                      color: AppColors.heroTeal,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              BrandButton(label: button, height: 50, onPressed: done),
            ],
          ),
        ),
      );
    },
  );
}
