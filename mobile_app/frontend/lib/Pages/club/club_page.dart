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
          const Spacer(),
          if (ranked)
            Text(
              me.score!.round().toString(),
              style: BrandText.metric(
                size: 72,
                weight: FontWeight.w300,
                color: Colors.white,
              ),
            ),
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
            style: TextStyle(color: BentoTile.soft(true), fontSize: 13),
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
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.heroTeal, size: 20),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Text(
                  'Soon',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 10.5),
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
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BentoIcon(Icons.storefront_rounded),
                const Spacer(),
                Text('Bazaar', style: BrandText.display(size: 22)),
                const SizedBox(height: 2),
                Text(
                  'Spend Ellars at partner stores',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                ),
              ],
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$ellars',
                style: BrandText.metric(size: 64, weight: FontWeight.w300),
              ),
              Text(
                'Ellars',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
