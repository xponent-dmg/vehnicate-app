import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/models/crew_model.dart';
import 'package:vehnway/services/supabase/crew_service.dart';

/// Home: your place on the crew board this week, or an invite to start one.
class CrewCard extends StatefulWidget {
  const CrewCard({super.key});

  @override
  State<CrewCard> createState() => _CrewCardState();
}

class _CrewCardState extends State<CrewCard> {
  bool _loaded = false;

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
    if (mounted) setState(() => _loaded = true);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CrewStatus?>(
      valueListenable: CrewService().current,
      builder: (context, status, _) {
        final crew = status?.crew;
        final me = crew?.me;
        return GlassCard(
          radius: 22,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          onTap: () async {
            await Navigator.pushNamed(context, '/crew');
            _refresh();
          },
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.heroTeal.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  me?.crowned == true
                      ? Icons.emoji_events_rounded
                      : Icons.groups_rounded,
                  color:
                      me?.crowned == true
                          ? AppColors.warning
                          : AppColors.heroTeal,
                  size: 21,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      crew?.name ?? 'Crews',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.text,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      crew == null
                          ? (status?.invites.isNotEmpty == true
                              ? 'Invite from ${status!.invites.first.crewName}'
                              : status?.pendingCrew != null
                              ? 'Request sent to ${status!.pendingCrew}'
                              : _loaded
                              ? 'Who drives smoothest this week?'
                              : ' ')
                          : crew.requests.isNotEmpty
                          ? '${crew.requests.length} waiting to join'
                          : me == null || !me.ranked
                          ? 'No trips yet this week'
                          : '#${me.rank} of ${crew.members.length} this week',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (me != null && me.ranked && me.score != null)
                Text(
                  me.score!.round().toString(),
                  style: BrandText.metric(size: 28, weight: FontWeight.w400),
                )
              else
                Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
            ],
          ),
        );
      },
    );
  }
}
