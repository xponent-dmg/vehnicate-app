import 'package:flutter/material.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

/// Pages to switch between, as words with a short teal line under the one
/// you're on. Used for Crew, Insights and the Leaderboard. (Small choices
/// inside a page, like 7D / 30D, stay as pill buttons.)
class LineTabs<T> extends StatelessWidget {
  const LineTabs({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.badges = const {},
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 10),
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  /// A small teal count next to a word, e.g. join requests.
  final Map<T, int> badges;

  /// Shown at the right end of the row.
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.cardBorder)),
        ),
        child: Row(
          children: [
            for (final (i, (value, label)) in options.indexed) ...[
              if (i > 0) const SizedBox(width: 26),
              _Word(
                label: label,
                active: value == selected,
                badge: badges[value] ?? 0,
                onTap: () => onChanged(value),
              ),
            ],
            if (trailing != null) ...[const Spacer(), trailing!],
          ],
        ),
      ),
    );
  }
}

class _Word extends StatelessWidget {
  const _Word({
    required this.label,
    required this.active,
    required this.badge,
    required this.onTap,
  });
  final String label;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: active,
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 200),
                  style: TextStyle(
                    color: active ? AppColors.text : AppColors.textMuted,
                    fontSize: 15.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                  child: Text(label),
                ),
                if (badge > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.heroTeal,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$badge',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              height: 2.5,
              width: active ? 28 : 0,
              decoration: BoxDecoration(
                color: AppColors.heroTeal,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
