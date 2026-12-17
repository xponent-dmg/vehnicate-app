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
                          image: 'assets/images/club/leagues.webp',
                          title: 'Leagues',
                          line: 'Crew vs crew',
                        ),
                        const SizedBox(height: 10),
                        _SoonBox(
                          height: (top - 10) / 2,
                          image: 'assets/images/club/badges.webp',
                          title: 'Badges',
                          wave: true,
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
      line = '#${me.rank} of ${crew.members.length}';
    }
    final soft = BentoTile.soft(true);
    return BentoTile(
      filled: true,
      height: height,
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          const Positioned.fill(
            child: CustomPaint(painter: _Waves(Color(0x14FFFFFF))),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.calendar_month_rounded, color: soft, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'This week',
                      style: TextStyle(color: soft, fontSize: 14),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(child: _Podium(crew: crew)),
                const SizedBox(height: 14),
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
                            style: BrandText.display(
                              size: 24,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              if (ranked) ...[
                                const Icon(
                                  Icons.emoji_events_rounded,
                                  color: Color(0xFFF2B53A),
                                  size: 16,
                                ),
                                const SizedBox(width: 5),
                              ],
                              Flexible(
                                child: Text(
                                  line,
                                  maxLines: 2,
                                  style: TextStyle(color: soft, fontSize: 12.5),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (ranked)
                      Text(
                        me.score!.round().toString(),
                        style: BrandText.metric(
                          size: 40,
                          weight: FontWeight.w300,
                          color: Colors.white,
                        ),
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

/// Leagues and Badges: not built yet. The picture sits in the middle, the
/// name below it.
class _SoonBox extends StatelessWidget {
  const _SoonBox({
    required this.height,
    required this.image,
    required this.title,
    required this.line,
    this.wave = false,
  });
  final double height;
  final String image;
  final String title;
  final String line;
  final bool wave;

  @override
  Widget build(BuildContext context) {
    return BentoTile(
      height: height,
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          if (wave)
            const Positioned.fill(
              child: CustomPaint(painter: _Waves(Color(0x2E7C4DDB))),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Chip('Soon'),
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Image.asset(image, excludeFromSemantics: true),
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BrandText.display(size: 19),
                          ),
                          Text(
                            line,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const _RoundArrow(),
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

class _BazaarBox extends StatelessWidget {
  const _BazaarBox({
    required this.ellars,
    required this.height,
    required this.onTap,
  });
  final int ellars;
  final double height;
  final VoidCallback onTap;

  static const _violet = Color(0xFFA78BFA);

  @override
  Widget build(BuildContext context) {
    return BentoTile(
      height: height,
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          const Positioned.fill(
            child: CustomPaint(painter: _Waves(Color(0x2E7C4DDB))),
          ),
          Positioned(
            right: 10,
            top: 14,
            bottom: 50,
            child: Image.asset(
              'assets/images/club/bazaar.webp',
              fit: BoxFit.contain,
              excludeFromSemantics: true,
            ),
          ),
          Positioned(
            right: 14,
            bottom: 14,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
              decoration: BoxDecoration(
                color: AppColors.darkBackground,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _Coin(),
                  const SizedBox(width: 8),
                  Text(
                    '$ellars',
                    style: TextStyle(
                      color: AppColors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Ellars',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: FractionallySizedBox(
              widthFactor: 0.5,
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: _violet.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.shopping_bag_rounded,
                      color: _violet,
                      size: 22,
                    ),
                  ),
                  const Spacer(),
                  Text('Bazaar', style: BrandText.display(size: 30)),
                  const SizedBox(height: 4),
                  Text(
                    'Spend Ellars at partner stores',
                    maxLines: 2,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 13.5,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.arrow_forward_rounded,
                          color: AppColors.text,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'View stores',
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: AppColors.darkBackground,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      text,
      style: TextStyle(color: AppColors.textMuted, fontSize: 11),
    ),
  );
}

class _RoundArrow extends StatelessWidget {
  const _RoundArrow();

  @override
  Widget build(BuildContext context) => Container(
    width: 26,
    height: 26,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.07),
      shape: BoxShape.circle,
    ),
    child: Icon(
      Icons.chevron_right_rounded,
      color: AppColors.textMuted,
      size: 18,
    ),
  );
}

/// A small gold Ellar coin.
class _Coin extends StatelessWidget {
  const _Coin();

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFE08A), Color(0xFFE2A422)],
      ),
    ),
    child: const Text(
      'E',
      style: TextStyle(
        color: Color(0xFF7A4E05),
        fontSize: 11,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

/// Two soft curves in the top-right corner, for depth.
class _Waves extends CustomPainter {
  const _Waves(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final paint = Paint()..color = color;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.42, 0)
        ..cubicTo(w * 0.62, h * 0.18, w * 0.78, h * 0.05, w, h * 0.32)
        ..lineTo(w, 0)
        ..close(),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.55, h)
        ..cubicTo(w * 0.7, h * 0.78, w * 0.85, h * 0.92, w, h * 0.6)
        ..lineTo(w, h)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(_Waves old) => old.color != color;
}

/// This week's top three on a little podium, 1st in the middle with a
/// crown. Before anyone has a trip (or with no crew), the steps stand empty.
class _Podium extends StatelessWidget {
  const _Podium({required this.crew});
  final Crew? crew;

  @override
  Widget build(BuildContext context) {
    final top = crew?.board.take(3).toList() ?? const <CrewMember>[];
    CrewMember? at(int i) => i < top.length ? top[i] : null;
    // Left to right: 2nd, 1st, 3rd.
    final steps = [(at(1), 2, 0.52), (at(0), 1, 0.74), (at(2), 3, 0.40)];
    return LayoutBuilder(
      builder: (context, box) {
        final avatar = (box.maxWidth / 3 - 18).clamp(26.0, 44.0);
        final room = box.maxHeight - avatar - 6;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (m, place, h) in steps)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      _Face(member: m, size: avatar, winner: place == 1),
                      const SizedBox(height: 6),
                      _Step(
                        height: (room * h).clamp(16.0, room),
                        place: place,
                        empty: m == null,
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

/// One podium step: gold in the middle, a cool silver and a sage green
/// either side, lit from the top. 1st wears a crown.
class _Step extends StatelessWidget {
  const _Step({required this.height, required this.place, required this.empty});
  final double height;
  final int place;
  final bool empty;

  static const _tone = {
    1: [Color(0xFFFFE48F), Color(0xFFF2B93A), Color(0xFFD99A1E)],
    2: [Color(0xFFDCEBF5), Color(0xFFAFCADD), Color(0xFF8DB0C8)],
    3: [Color(0xFFC9DACA), Color(0xFF9DB59E), Color(0xFF7F997F)],
  };
  static const _ink = {
    1: Color(0xCC6B4A08),
    2: Color(0xCC2F4A5E),
    3: Color(0xCC32493A),
  };

  @override
  Widget build(BuildContext context) {
    final c = _tone[place]!;
    return Opacity(
      opacity: empty && place != 1 ? 0.6 : 1,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Container(
            height: height,
            alignment: Alignment.topCenter,
            padding: const EdgeInsets.only(top: 10),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
                bottom: Radius.circular(4),
              ),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: c,
                stops: const [0, 0.16, 1],
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x40000000),
                  blurRadius: 12,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Text(
              '$place',
              style: BrandText.metric(
                size: 24,
                weight: FontWeight.w600,
                color: _ink[place],
              ),
            ),
          ),
          if (place == 1)
            const Positioned(
              top: -12,
              child: CustomPaint(size: Size(30, 16), painter: _Crown()),
            ),
        ],
      ),
    );
  }
}

class _Crown extends CustomPainter {
  const _Crown();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path =
        Path()
          ..moveTo(0, h * 0.25)
          ..lineTo(w * 0.27, h * 0.6)
          ..lineTo(w * 0.5, 0)
          ..lineTo(w * 0.73, h * 0.6)
          ..lineTo(w, h * 0.25)
          ..lineTo(w * 0.9, h)
          ..lineTo(w * 0.1, h)
          ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE48F), Color(0xFFE2A422)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_Crown old) => false;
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
