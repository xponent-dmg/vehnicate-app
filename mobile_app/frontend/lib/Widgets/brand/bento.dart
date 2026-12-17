import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

/// One box of a bento grid. [filled] boxes carry the brand teal; the rest
/// are the usual dark cards.
class BentoTile extends StatelessWidget {
  const BentoTile({
    super.key,
    required this.child,
    this.filled = false,
    this.height,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final bool filled;
  final double? height;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  static const _radius = BorderRadius.all(Radius.circular(24));

  /// Text colours that read on either kind of box.
  static Color strong(bool filled) => filled ? Colors.white : AppColors.text;
  static Color soft(bool filled) =>
      filled ? Colors.white.withValues(alpha: 0.78) : AppColors.textMuted;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Material(
        borderRadius: _radius,
        clipBehavior: Clip.antiAlias,
        color: filled ? null : AppColors.cardFill,
        shape:
            filled
                ? null
                : RoundedRectangleBorder(
                  borderRadius: _radius,
                  side: BorderSide(color: AppColors.cardBorder),
                ),
        child: Ink(
          decoration:
              filled
                  ? const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF013A4C),
                        Color(0xFF0A7791),
                        Color(0xFF3E9DB3),
                      ],
                    ),
                  )
                  : null,
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Small square for an icon at the top of a box.
class BentoIcon extends StatelessWidget {
  const BentoIcon(this.icon, {super.key, this.filled = false});
  final IconData icon;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color:
          filled
              ? Colors.white.withValues(alpha: 0.16)
              : AppColors.heroTeal.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(
      icon,
      size: 21,
      color: filled ? Colors.white : AppColors.heroTeal,
    ),
  );
}

/// "Trips          Show all >"
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.onShowAll});
  final String title;
  final VoidCallback? onShowAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 0, 6),
    child: Row(
      children: [
        Expanded(child: Text(title, style: BrandText.display(size: 22))),
        if (onShowAll != null)
          TextButton(
            onPressed: onShowAll,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Show all',
                  semanticsLabel: 'Show all $title',
                  style: TextStyle(color: AppColors.heroTeal, fontSize: 14),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.heroTeal,
                  size: 20,
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
