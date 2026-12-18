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
  bool username = false,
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
                maxLength: code ? 6 : (username ? 40 : 30),
                autocorrect: !username,
                textCapitalization:
                    code
                        ? TextCapitalization.characters
                        : username
                        ? TextCapitalization.none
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

/// Everything about crews, behind the ⓘ button.
Future<void> showCrewInfo(BuildContext context) {
  Widget section(IconData icon, String title, List<String> lines) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.heroTeal.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: AppColors.heroTeal),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              for (final l in lines)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    l,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder:
        (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          maxChildSize: 0.92,
          builder:
              (ctx, scroll) => Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: AppColors.borderStrong),
                ),
                child: ListView(
                  controller: scroll,
                  padding: EdgeInsets.fromLTRB(
                    22,
                    22,
                    22,
                    22 + MediaQuery.paddingOf(ctx).bottom,
                  ),
                  children: [
                    Text('How crews work', style: BrandText.display(size: 26)),
                    const SizedBox(height: 20),
                    section(Icons.groups_rounded, 'Your crew', [
                      'A private group of 2 to 8 friends or family.',
                      'You can be in one crew at a time.',
                    ]),
                    section(Icons.speed_rounded, 'Your score', [
                      'Each trip gets a safety score out of 100. Harsh '
                          'braking, harsh starts and sharp turns lower it.',
                      'Your weekly score is the average of your trips, so '
                          'driving more never helps. Driving smoother does.',
                      'Trips under 1 km, or with too little GPS, '
                          "don't count. One trip is enough to be ranked.",
                      'A trip shows up about 10 minutes after it ends.',
                    ]),
                    section(Icons.calendar_month_rounded, 'Weeks', [
                      'Each week runs Monday to Sunday (India time). The '
                          'board starts fresh every Monday.',
                      'Tap the week at the top to look back at any week '
                          'since the crew began.',
                    ]),
                    section(Icons.emoji_events_rounded, 'The crown', [
                      "The best average of the week wears the next week's "
                          'crown. A tie goes to whoever drove more trips.',
                    ]),
                    section(Icons.person_add_alt_1_rounded, 'Joining', [
                      'Share the invite code. Friends type it in Join with '
                          'a code, and the owner accepts or declines.',
                      'Or the owner adds someone by username. They get an '
                          'invite and join when they say yes.',
                    ]),
                    section(Icons.shield_outlined, 'The owner', [
                      'Adds and removes people, renames the crew and can '
                          'make a new invite code.',
                      'If the owner leaves, the person who joined first '
                          'becomes the owner. When the last person leaves, '
                          'the crew is deleted.',
                    ]),
                    section(Icons.bar_chart_rounded, 'Stats', [
                      'What the crew drove together each week, the crew '
                          'average, and everything since you all joined.',
                    ]),
                    section(Icons.lock_outline_rounded, 'Privacy', [
                      'Your crew sees your username, picture, score, trip '
                          'count and km. Never your routes, places or times.',
                    ]),
                  ],
                ),
              ),
        ),
  );
}
