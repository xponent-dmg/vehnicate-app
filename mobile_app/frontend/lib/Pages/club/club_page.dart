import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/models/crew_model.dart';
import 'package:vehnway/services/supabase/crew_service.dart';

/// The Club tab: one big live card for each shared feature. New features
/// become new cards here, so the bottom bar never grows.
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
      // Offline, or crews not switched on: the card still invites.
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
    return StarRefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          ValueListenableBuilder<CrewStatus?>(
            valueListenable: CrewService().current,
            builder: (context, status, _) => _crewCard(status),
          ),
          const SizedBox(height: 12),
          ClubCard(
            icon: Icons.storefront_rounded,
            title: 'Bazaar',
            line: 'Spend your Ellars at partner stores',
            value: '$ellars',
            unit: 'Ellars',
            onTap: () => _open('/bazaar'),
          ),
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 10),
            child: Text(
              'Coming soon',
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
          ),
          const Row(
            children: [
              Expanded(
                child: _SoonTile(
                  icon: Icons.shield_outlined,
                  title: 'Leagues',
                  line: 'Your crew vs other crews',
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _SoonTile(
                  icon: Icons.military_tech_outlined,
                  title: 'Badges',
                  line: 'Goals for smooth driving',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _crewCard(CrewStatus? status) {
    final crew = status?.crew;
    final me = crew?.me;
    final String line;
    if (crew == null) {
      line =
          status?.pendingCrew != null
              ? 'Request sent to ${status!.pendingCrew}'
              : 'Start one with friends, or join with a code';
    } else if (crew.requests.isNotEmpty) {
      line = '${crew.requests.length} waiting to join';
    } else if (me == null || !me.ranked) {
      line = 'No trips yet this week';
    } else {
      line = '#${me.rank} of ${crew.members.length} this week';
    }
    final ranked = me != null && me.ranked && me.score != null;
    return ClubCard(
      icon:
          me?.crowned == true
              ? Icons.emoji_events_rounded
              : Icons.groups_rounded,
      title: crew?.name ?? 'Crew',
      line: line,
      value: ranked ? me.score!.round().toString() : null,
      unit: ranked ? 'score' : null,
      onTap: () => _open('/crew'),
    );
  }
}

/// A big tappable card with a live number, so you know what's inside before
/// you open it.
class ClubCard extends StatelessWidget {
  const ClubCard({
    super.key,
    required this.icon,
    required this.title,
    required this.line,
    required this.onTap,
    this.value,
    this.unit,
  });
  final IconData icon;
  final String title;
  final String line;
  final String? value;
  final String? unit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppColors.heroTeal.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: AppColors.heroTeal, size: 23),
              ),
              const Spacer(),
              if (value != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      value!,
                      style: BrandText.metric(
                        size: 34,
                        weight: FontWeight.w400,
                      ),
                    ),
                    if (unit != null)
                      Text(
                        unit!,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BrandText.display(size: 22),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      line,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_rounded,
                color: AppColors.heroTeal,
                size: 22,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SoonTile extends StatelessWidget {
  const _SoonTile({
    required this.icon,
    required this.title,
    required this.line,
  });
  final IconData icon;
  final String title;
  final String line;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: 0.6,
      child: GlassCard(
        radius: 20,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.textMuted, size: 22),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                color: AppColors.text,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              line,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
