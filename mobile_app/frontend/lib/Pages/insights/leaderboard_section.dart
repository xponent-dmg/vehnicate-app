import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:vehnway/Pages/insights/insights_widgets.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/services/supabase/insights_service.dart';

enum _Scope { national, regional }

/// Public top-10 leaderboard (national or by region).
class LeaderboardSection extends StatefulWidget {
  const LeaderboardSection({super.key});

  @override
  State<LeaderboardSection> createState() => _LeaderboardSectionState();
}

class _LeaderboardSectionState extends State<LeaderboardSection> {
  _Scope _scope = _Scope.national;
  String _metric = 'distance';
  List<String> _regions = const [];
  String? _region;
  Future<List<LeaderboardEntry>>? _future;

  static const _metrics = [
    ('distance', 'Distance'),
    ('liquid_ellar', 'Liquid'),
    ('frozen_ellar', 'Frozen'),
    ('trip_time', 'Time'),
  ];

  @override
  void initState() {
    super.initState();
    _reload();
    InsightsService().leaderboardRegions().then((r) {
      if (!mounted) return;
      setState(() {
        _regions = r;
        _region ??= r.contains('Chennai') ? 'Chennai' : r.firstOrNull;
      });
    });
  }

  void _reload() {
    final region = _scope == _Scope.regional ? _region : null;
    if (_scope == _Scope.regional && region == null) return;
    setState(() {
      _future = InsightsService().leaderboard(metric: _metric, region: region);
    });
  }

  String _format(double v) => switch (_metric) {
    'distance' => '${NumberFormat('#,##0.0').format(v)} km',
    'trip_time' => formatDuration(Duration(seconds: v.round())),
    _ => NumberFormat('#,##0.##').format(v),
  };

  Future<void> _pickRegion() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF16161A),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder:
          (ctx) => SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.6,
              ),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
                    child: Text(
                      'Choose region',
                      style: BrandText.display(size: 22),
                    ),
                  ),
                  for (final r in _regions)
                    ListTile(
                      title: Text(
                        r,
                        style: const TextStyle(color: AppColors.text),
                      ),
                      trailing:
                          r == _region
                              ? const Icon(
                                Icons.check_rounded,
                                color: AppColors.heroPink,
                              )
                              : null,
                      onTap: () => Navigator.pop(ctx, r),
                    ),
                ],
              ),
            ),
          ),
    );
    if (picked != null && picked != _region) {
      _region = picked;
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
      children: [
        Row(
          children: [
            Expanded(
              child: PillSelector<_Scope>(
                options: const [
                  (_Scope.national, 'National'),
                  (_Scope.regional, 'Regional'),
                ],
                selected: _scope,
                onChanged: (s) {
                  _scope = s;
                  _reload();
                },
              ),
            ),
            if (_scope == _Scope.regional) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _regions.isEmpty ? null : _pickRegion,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.cardFill,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _region ?? 'Region',
                        style: const TextStyle(
                          color: AppColors.text,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.expand_more_rounded,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        PillSelector<String>(
          options: _metrics,
          selected: _metric,
          onChanged: (m) {
            _metric = m;
            _reload();
          },
        ),
        const SizedBox(height: 14),
        FutureBuilder<List<LeaderboardEntry>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snap.hasError) {
              return _message(
                "Couldn't load the leaderboard. Check your connection.",
              );
            }
            final rows = snap.data ?? const [];
            if (rows.isEmpty) return _message('No drivers here yet.');
            return Column(
              children: [
                for (final e in rows) ...[
                  _EntryTile(entry: e, value: _format(e.value)),
                  const SizedBox(height: 8),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _message(String text) => GlassCard(
    radius: 20,
    padding: const EdgeInsets.all(18),
    child: Text(
      text,
      style: const TextStyle(color: AppColors.textMuted, fontSize: 13.5),
    ),
  );
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, required this.value});
  final LeaderboardEntry entry;
  final String value;

  @override
  Widget build(BuildContext context) {
    final top = entry.rank <= 3;
    return GlassCard(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: top ? AppGradients.cta : null,
              color: top ? null : Colors.white.withValues(alpha: 0.06),
            ),
            child: Text(
              '${entry.rank}',
              style: TextStyle(
                color: top ? Colors.white : AppColors.textBody,
                fontWeight: FontWeight.w600,
                fontSize: 15,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (entry.region.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    entry.region,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: BrandText.metric(size: 18, weight: FontWeight.w400),
          ),
        ],
      ),
    );
  }
}
