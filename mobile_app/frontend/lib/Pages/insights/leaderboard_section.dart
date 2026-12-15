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
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
      children: [
        Row(
          children: [
            _TextTab(
              label: 'National',
              active: _scope == _Scope.national,
              onTap: () {
                _scope = _Scope.national;
                _reload();
              },
            ),
            const SizedBox(width: 18),
            _TextTab(
              label: 'Regional',
              active: _scope == _Scope.regional,
              onTap: () {
                _scope = _Scope.regional;
                _reload();
              },
            ),
            const Spacer(),
            if (_scope == _Scope.regional)
              GestureDetector(
                onTap: _regions.isEmpty ? null : _pickRegion,
                behavior: HitTestBehavior.opaque,
                child: Row(
                  children: [
                    Text(
                      _region ?? 'Region',
                      style: const TextStyle(
                        color: AppColors.textBody,
                        fontSize: 13.5,
                      ),
                    ),
                    const Icon(
                      Icons.expand_more_rounded,
                      size: 18,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final (value, label) in _metrics) ...[
              _Chip(
                label: label,
                active: value == _metric,
                onTap: () {
                  _metric = value;
                  _reload();
                },
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
        const SizedBox(height: 18),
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
              return _message("Couldn't load the leaderboard.");
            }
            final rows = snap.data ?? const [];
            if (rows.isEmpty) return _message('No drivers here yet.');
            return Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 1, color: AppColors.cardBorder),
                  _EntryRow(entry: rows[i], value: _format(rows[i].value)),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _message(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(
      text,
      style: const TextStyle(color: AppColors.textMuted, fontSize: 13.5),
    ),
  );
}

class _TextTab extends StatelessWidget {
  const _TextTab({
    required this.label,
    required this.active,
    required this.onTap,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: Text(
      label,
      style: TextStyle(
        color: active ? AppColors.text : AppColors.textMuted,
        fontSize: 16,
        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: active ? Colors.white.withValues(alpha: 0.10) : null,
        border: Border.all(
          color: active ? Colors.transparent : AppColors.cardBorder,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: active ? AppColors.text : AppColors.textMuted,
          fontSize: 12.5,
        ),
      ),
    ),
  );
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, required this.value});
  final LeaderboardEntry entry;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '${entry.rank}',
              style: TextStyle(
                color:
                    entry.rank == 1 ? AppColors.heroPink : AppColors.textMuted,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  style: const TextStyle(color: AppColors.text, fontSize: 15),
                ),
                if (entry.region.isNotEmpty)
                  Text(
                    entry.region,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textBody,
              fontSize: 14,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
