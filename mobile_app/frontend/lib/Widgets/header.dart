import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import 'package:vehnway/Pages/calendar/driving_calendar_page.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/Widgets/avatar.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

/// Compact app-bar style header: avatar, greeting / page title, actions.
class Header extends StatelessWidget {
  final String pageName;
  final int pageIndex;
  const Header({super.key, required this.pageName, required this.pageIndex});

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>();
    final firstName = user.displayName.split(' ').first;

    final (String top, String title) = switch (pageIndex) {
      1 => ('Your drives', 'Drives'),
      2 => ('Your vehicles', 'Garage'),
      3 => ('Your progress', 'Insights'),
      4 => ('Drive smooth, together', 'Crews'),
      5 => ('Spend your Ellars', 'Bazaar'),
      _ => (_greeting(), firstName),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pushNamed(context, '/profile'),
            child: Hero(
              tag: 'profile-avatar',
              child: Avatar(
                imageUrl: user.currentUser?.profilePictureUrl,
                size: 48,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 380),
              reverseDuration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder:
                  (current, previous) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...previous, if (current != null) current],
                  ),
              transitionBuilder: (child, anim) {
                final entering = child.key == ValueKey(pageIndex);
                return FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    // New title rises in; the old one drifts up and out.
                    position: Tween(
                      begin: Offset(0, entering ? 0.18 : -0.18),
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  ),
                );
              },
              child: Column(
                key: ValueKey(pageIndex),
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    top,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                  const SizedBox(height: 2),
                  if (user.isLoading && pageIndex == 0)
                    Shimmer.fromColors(
                      baseColor: ShimmerConstants.shimmerBase,
                      highlightColor: ShimmerConstants.shimmerHighlight,
                      child: Container(
                        width: 120,
                        height: 24,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    )
                  else
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BrandText.display(size: 24),
                    ),
                ],
              ),
            ),
          ),
          _HeaderIcon(
            icon: Icons.calendar_month_outlined,
            label: 'Driving calendar',
            onTap:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const DrivingCalendarPage(),
                  ),
                ),
          ),
          const SizedBox(width: 8),
          _HeaderIcon(
            icon: Icons.map_outlined,
            label: 'Road map',
            onTap: () => Navigator.pushNamed(context, '/map-webview'),
          ),
        ],
      ),
    );
  }
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardFill,
      shape: CircleBorder(side: BorderSide(color: AppColors.border)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Icon(
            icon,
            color: AppColors.textBody,
            size: 22,
            semanticLabel: label,
          ),
        ),
      ),
    );
  }
}
