import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/Widgets/brand/bento.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/models/crew_model.dart';
import 'package:vehnway/services/supabase/crew_service.dart';

/// The Club tab: a bento grid, one box per shared feature, each with a live
/// number. New features become new boxes, so the bottom bar never grows.
class ClubPage extends StatefulWidget {
  const ClubPage({super.key});

  @override
  State<ClubPage> createState() => _ClubPageState();
}

class _ClubPageState extends State<ClubPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      await CrewService().myCrew();
    } catch (_) {
      // Offline, or crews not switched on: the box still invites.
    }
  }

  Future<void> _open(String route) async {
    await Navigator.pushNamed(context, route);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final ellars =
        (context.watch<UserProvider>().currentUser?.liquidEllar ?? 0).floor();
    final bottom = MediaQuery.paddingOf(context).bottom + 16;
    return LayoutBuilder(
      builder: (context, box) {
        // Fill the screen down to the bar, but never squash the boxes.
        final h = (box.maxHeight - 4 - bottom).clamp(380.0, 900.0);
        final top = ((h - 10) * 0.6).roundToDouble();
        final low = h - 10 - top;
        return StarRefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: ValueListenableBuilder<CrewStatus?>(
                      valueListenable: CrewService().current,
                      builder:
                          (context, status, _) => _CrewBox(
                            status: status,
                            height: top,
                            onTap: () => _open('/crew'),
                          ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: Column(
                      children: [
                        _SoonBox(
                          height: (top - 10) / 2,
                          icon: Icons.shield_outlined,
                          title: 'Leagues',
                          line: 'Crew vs crew',
                        ),
                        const SizedBox(height: 10),
                        _SoonBox(
                          height: (top - 10) / 2,
                          icon: Icons.military_tech_outlined,
                          title: 'Badges',
                          line: 'Driving goals',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _BazaarBox(
                ellars: ellars,
                height: low,
                onTap: () => _open('/bazaar'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CrewBox extends StatelessWidget {
  const _CrewBox({
    required this.status,
    required this.height,
    required this.onTap,
  });
  final CrewStatus? status;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final crew = status?.crew;
    final me = crew?.me;
    final ranked = me != null && me.ranked && me.score != null;
    final String line;
    if (crew == null) {
      line =
          status?.pendingCrew != null
              ? 'Request sent to ${status!.pendingCrew}'
              : 'Start one with friends';
    } else if (crew.requests.isNotEmpty) {
      line = '${crew.requests.length} waiting to join';
    } else if (!ranked) {
      line = 'No trips yet this week';
    } else {
      line = '#${me.rank} of ${crew.members.length} this week';
    }
    return BentoTile(
      filled: true,
      height: height,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BentoIcon(
                me?.crowned == true
                    ? Icons.emoji_events_rounded
                    : Icons.groups_rounded,
                filled: true,
              ),
              const Spacer(),
              Text(
                'Crew',
                style: TextStyle(color: BentoTile.soft(true), fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(child: _Podium(crew: crew)),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      crew?.name ?? 'Your crew',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BrandText.display(size: 22, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      line,
                      maxLines: 2,
                      style: TextStyle(
                        color: BentoTile.soft(true),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              if (ranked)
                Text(
                  me.score!.round().toString(),
                  style: BrandText.metric(
                    size: 44,
                    weight: FontWeight.w300,
                    color: Colors.white,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SoonBox extends StatelessWidget {
  const _SoonBox({
    required this.height,
    required this.icon,
    required this.title,
    required this.line,
  });
  final double height;
  final IconData icon;
  final String title;
  final String line;

  @override
  Widget build(BuildContext context) {
    return BentoTile(
      height: height,
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          // A big, faint copy of the icon as a simple picture.
          Positioned(
            right: -14,
            top: 18,
            child: Icon(
              icon,
              size: height * 0.62,
              color: AppColors.heroTeal.withValues(alpha: 0.13),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: AppColors.heroTeal, size: 20),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Text(
                        'Soon',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  title,
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BazaarBox extends StatelessWidget {
  const _BazaarBox({
    required this.ellars,
    required this.height,
    required this.onTap,
  });
  final int ellars;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BentoTile(
      height: height,
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          // A car from the Bazaar's partner banner, parked on the right.
          Positioned(
            right: -24,
            top: 0,
            bottom: 34,
            width: 230,
            child: Image.asset(
              'assets/images/vehicles/creta23.webp',
              fit: BoxFit.contain,
              alignment: Alignment.centerRight,
              excludeFromSemantics: true,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BentoIcon(Icons.storefront_rounded),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Bazaar', style: BrandText.display(size: 22)),
                          const SizedBox(height: 2),
                          Text(
                            'Spend Ellars at partner stores',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '$ellars',
                          style: BrandText.metric(
                            size: 40,
                            weight: FontWeight.w300,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Ellars',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// This week's top three on a little podium, 1st in the middle. Before
/// anyone has a trip (or with no crew), the steps stand empty.
class _Podium extends StatelessWidget {
  const _Podium({required this.crew});
  final Crew? crew;

  @override
  Widget build(BuildContext context) {
    final top = crew?.board.take(3).toList() ?? const <CrewMember>[];
    CrewMember? at(int i) => i < top.length ? top[i] : null;
    // Left to right: 2nd, 1st, 3rd.
    final steps = [(at(1), 2, 0.58), (at(0), 1, 0.82), (at(2), 3, 0.40)];
    return LayoutBuilder(
      builder: (context, box) {
        final avatar = (box.maxWidth / 3 - 14).clamp(26.0, 44.0);
        final room = box.maxHeight - avatar - 6;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (m, place, h) in steps)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      _Face(member: m, size: avatar, winner: place == 1),
                      const SizedBox(height: 6),
                      Container(
                        height: (room * h).clamp(16.0, room),
                        alignment: Alignment.topCenter,
                        padding: const EdgeInsets.only(top: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(
                            alpha: place == 1 ? 0.26 : 0.14,
                          ),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(10),
                          ),
                        ),
                        child: Text(
                          '$place',
                          style: BrandText.metric(
                            size: 18,
                            weight: FontWeight.w500,
                            color: Colors.white.withValues(
                              alpha: m == null ? 0.45 : 0.95,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Face extends StatelessWidget {
  const _Face({required this.member, required this.size, required this.winner});
  final CrewMember? member;
  final double size;
  final bool winner;

  @override
  Widget build(BuildContext context) {
    final m = member;
    final url = m?.avatar;
    final hasPic = url != null && url.isNotEmpty;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: m == null ? 0.08 : 0.2),
        border: Border.all(
          color:
              winner && m != null
                  ? AppColors.warning
                  : Colors.white.withValues(alpha: m == null ? 0.25 : 0.6),
          width: winner && m != null ? 2 : 1,
        ),
        image:
            hasPic
                ? DecorationImage(image: NetworkImage(url), fit: BoxFit.cover)
                : null,
      ),
      child:
          hasPic
              ? null
              : Text(
                m == null ? '?' : m.username.characters.first.toUpperCase(),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: m == null ? 0.5 : 1),
                  fontSize: size * 0.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
    );
  }
}
