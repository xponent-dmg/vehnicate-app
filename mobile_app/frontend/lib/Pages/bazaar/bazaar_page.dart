import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/bazaar/bazaar_partners.dart';
import 'package:vehnway/Pages/bazaar/coupon_page.dart';
import 'package:vehnway/Pages/bazaar/coupon_ticket.dart';
import 'package:vehnway/Pages/bazaar/partner_page.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/star_loader.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/services/practice_bazaar_service.dart';
import 'package:vehnway/services/supabase/bazaar_service.dart';

/// Companies whose coupons can be bought with Liquid Ellars.
class BazaarPage extends StatefulWidget {
  const BazaarPage({super.key, this.service});

  /// Only set in tests.
  final BazaarService? service;

  @override
  State<BazaarPage> createState() => _BazaarPageState();
}

class _BazaarPageState extends State<BazaarPage>
    with AutomaticKeepAliveClientMixin {
  late final BazaarService _real = widget.service ?? BazaarService();
  final _pretend = PracticeBazaarService();

  /// Test builds start in practice mode, where nothing real is spent.
  late bool _practice = _isTestBuild && widget.service == null;
  static const _isTestBuild = String.fromEnvironment('ENVIRONMENT') == 'test';

  BazaarService get _service => _practice ? _pretend : _real;

  List<BazaarCoupon>? _coupons;
  bool _loadFailed = false;

  /// Only show companies that offer this.
  PartnerService? _filter;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadCoupons();
  }

  Future<void> _loadCoupons() async {
    try {
      final service = _service;
      final coupons = await service.fetchCoupons();
      if (!mounted || service != _service) return;
      setState(() {
        _coupons = coupons;
        _loadFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<void> _refresh() =>
      Future.wait([context.read<UserProvider>().refresh(), _loadCoupons()]);

  Future<void> _openPartner(BazaarPartner partner) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => PartnerPage(
              partner: partner,
              service: _service,
              onCouponClosed: () {
                if (mounted) _loadCoupons();
              },
            ),
      ),
    );
    if (mounted) _loadCoupons();
  }

  Future<void> _openCoupon(BazaarCoupon coupon, BazaarPartner partner) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) =>
                CouponPage(coupon: coupon, partner: partner, service: _service),
      ),
    );
    if (mounted) _loadCoupons();
  }

  void _setPractice(bool on) {
    setState(() {
      _practice = on;
      _coupons = null;
      _loadFailed = false;
    });
    _loadCoupons();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final balance =
        (context.watch<UserProvider>().currentUser?.liquidEllar ?? 0) -
        (_practice ? _pretend.spent : 0);
    final coupons = [...?_coupons]
      ..sort((a, b) => (a.isReady ? 0 : 1) - (b.isReady ? 0 : 1));
    final filter = _filter;
    final partners = [
      for (final p in kBazaarPartners)
        if (filter == null || p.fullPct(filter) > 0) p,
    ];

    return StarRefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          Align(alignment: Alignment.centerLeft, child: EllarBalance(balance)),
          if (_isTestBuild && widget.service == null)
            _PracticeSwitch(on: _practice, onChanged: _setPractice),
          const SizedBox(height: 14),
          _Banners(onOpen: _openPartner),
          const _Heading('Services'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final service in PartnerService.values)
                _ServiceButton(
                  service: service,
                  selected: filter == service,
                  onTap:
                      () => setState(
                        () => _filter = filter == service ? null : service,
                      ),
                ),
            ],
          ),
          const _Heading('Companies'),
          for (final partner in partners)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _PartnerCard(
                partner: partner,
                filter: filter,
                onTap: () => _openPartner(partner),
              ),
            ),
          const _Heading('Your coupons'),
          if (_coupons == null && !_loadFailed)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: StarLoader()),
            )
          else if (_loadFailed)
            const _Note("Couldn't load your coupons. Pull down to try again.")
          else if (coupons.isEmpty)
            const _Note('Coupons you get will show up here.')
          else
            for (final coupon in coupons)
              for (final partner in kBazaarPartners)
                if (partner.id == coupon.partnerId)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _CouponRow(
                      coupon: coupon,
                      partner: partner,
                      onTap: () => _openCoupon(coupon, partner),
                    ),
                  ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 26, 4, 12),
    child: Text(text, style: BrandText.display(size: 20)),
  );
}

/// Only in test builds.
class _PracticeSwitch extends StatelessWidget {
  const _PracticeSwitch({required this.on, required this.onChanged});
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    value: on,
    onChanged: onChanged,
    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
    activeTrackColor: AppColors.brandPink,
    title: Text(
      'Practice mode',
      style: TextStyle(
        color: AppColors.text,
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
      ),
    ),
    subtitle: Text(
      on ? 'No real Ellars are spent' : 'Off: coupons cost real Ellars',
      style: TextStyle(color: AppColors.textMuted, fontSize: 13),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    child: Text(text, style: TextStyle(color: AppColors.textMuted)),
  );
}

/// Swipeable promos, one per company.
class _Banners extends StatefulWidget {
  const _Banners({required this.onOpen});
  final void Function(BazaarPartner) onOpen;

  @override
  State<_Banners> createState() => _BannersState();
}

class _BannersState extends State<_Banners> {
  // With several, the edge of the next one shows.
  final _controller = PageController(
    viewportFraction: kBazaarPartners.length > 1 ? 0.92 : 1,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.textScalerOf(context).scale(84) + 102,
    child: PageView(
      controller: _controller,
      padEnds: false,
      children: [
        for (final partner in kBazaarPartners)
          Padding(
            padding: EdgeInsets.only(
              right: kBazaarPartners.length > 1 ? 10 : 0,
            ),
            child: _Banner(
              partner: partner,
              onTap: () => widget.onOpen(partner),
            ),
          ),
      ],
    ),
  );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.partner, required this.onTap});
  final BazaarPartner partner;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    borderRadius: BorderRadius.circular(24),
    clipBehavior: Clip.antiAlias,
    color: const Color(0xFF2A1463),
    child: Ink(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF3A1A8C), Color(0xFF9A3BC9)],
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: LayoutBuilder(
          builder:
              (context, box) => Stack(
                children: [
                  Positioned(
                    right: -box.maxWidth * 0.1,
                    bottom: 2,
                    width: box.maxWidth * 0.6,
                    child: ExcludeSemantics(
                      child: Image.asset(partner.bannerAsset),
                    ),
                  ),
                  Positioned(
                    left: 20,
                    top: 20,
                    bottom: 18,
                    width: box.maxWidth * 0.56,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          partner.name,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          partner.headline,
                          style: BrandText.display(
                            size: 22,
                            color: Colors.white,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Get now',
                            style: TextStyle(
                              color: Color(0xFF4A25B8),
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
        ),
      ),
    ),
  );
}

class _ServiceButton extends StatelessWidget {
  const _ServiceButton({
    required this.service,
    required this.selected,
    required this.onTap,
  });
  final PartnerService service;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        width: 104,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? const Color(0xFF6D3BDB) : AppColors.cardFill,
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Icon(
                service.icon,
                size: 28,
                color: selected ? Colors.white : AppColors.heroPink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              service.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected ? AppColors.text : AppColors.textBody,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PartnerCard extends StatelessWidget {
  const _PartnerCard({
    required this.partner,
    required this.filter,
    required this.onTap,
  });
  final BazaarPartner partner;
  final PartnerService? filter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GlassCard(
    radius: 22,
    padding: const EdgeInsets.all(16),
    onTap: onTap,
    child: Column(
      children: [
        Row(
          children: [
            PartnerMark(partner.name, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    partner.name,
                    style: TextStyle(
                      color: AppColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    partner.about,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
        const SizedBox(height: 14),
        Divider(height: 1, color: AppColors.cardBorder),
        for (final service in PartnerService.values)
          if (partner.fullPct(service) > 0 &&
              (filter == null || filter == service))
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Icon(service.icon, size: 18, color: AppColors.textMuted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      service.label,
                      style: TextStyle(color: AppColors.textBody, fontSize: 14),
                    ),
                  ),
                  Text(
                    'Up to ${shortNumber(partner.fullPct(service))}% off',
                    style: TextStyle(
                      color: AppColors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
      ],
    ),
  );
}

class _CouponRow extends StatelessWidget {
  const _CouponRow({
    required this.coupon,
    required this.partner,
    required this.onTap,
  });
  final BazaarCoupon coupon;
  final BazaarPartner partner;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = DateFormat('d MMM yyyy');
    return Opacity(
      opacity: coupon.isReady ? 1 : 0.55,
      child: GlassCard(
        radius: 20,
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Row(
          children: [
            PartnerMark(partner.name),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    partner.name,
                    style: TextStyle(
                      color: AppColors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${shortNumber(coupon.inspectionPct)}% inspection or '
                    '${shortNumber(coupon.servicePct)}% service',
                    style: TextStyle(color: AppColors.textBody, fontSize: 13),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    coupon.isUsed
                        ? 'Used on ${date.format(coupon.usedAt!)}'
                        : coupon.isExpired
                        ? 'Expired on ${date.format(coupon.expiresAt)}'
                        : 'Valid till ${date.format(coupon.expiresAt)}',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
