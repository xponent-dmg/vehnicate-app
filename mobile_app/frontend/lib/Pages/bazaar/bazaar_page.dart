import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/bazaar/bazaar_cards.dart';
import 'package:vehnway/Pages/bazaar/bazaar_lists.dart';
import 'package:vehnway/Pages/bazaar/bazaar_partners.dart';
import 'package:vehnway/Pages/bazaar/coupon_page.dart';
import 'package:vehnway/Pages/bazaar/partner_page.dart';
import 'package:vehnway/Pages/bazaar/partner_webview_page.dart';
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
  var _pretend = PracticeBazaarService();

  /// Test builds start in practice mode, where nothing real is spent.
  late bool _practice = _isTestBuild && widget.service == null;
  static const _isTestBuild = String.fromEnvironment('ENVIRONMENT') == 'test';

  BazaarService get _service => _practice ? _pretend : _real;

  /// How many companies and coupons show here. View all has the rest.
  static const _preview = 3;

  List<BazaarPartner>? _partners;
  List<BazaarCoupon>? _coupons;
  bool _loadFailed = false;

  /// Only show companies that offer this.
  PartnerService? _filter;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final service = _service;
      final (partners, coupons) =
          await (
            service.fetchPartners(),
            service.fetchCoupons(limit: _preview),
          ).wait;
      if (!mounted || service != _service) return;
      setState(() {
        _partners = partners;
        _coupons = coupons;
        _loadFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<void> _refresh() =>
      Future.wait([context.read<UserProvider>().refresh(), _load()]);

  Future<void> _openPartner(BazaarPartner partner) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => PartnerPage(
              partner: partner,
              service: _service,
              onCouponClosed: () {
                if (mounted) _load();
              },
            ),
      ),
    );
    if (mounted) _load();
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
    if (mounted) _load();
  }

  void _viewAll(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  /// Either way, practice starts over: full balance and no pretend coupons.
  void _setPractice(bool on) {
    setState(() {
      _pretend = PracticeBazaarService();
      _practice = on;
      _partners = null;
      _coupons = null;
      _loadFailed = false;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final balance =
        _practice
            ? _pretend.balance
            : context.watch<UserProvider>().currentUser?.liquidEllar ?? 0;
    final coupons = _coupons ?? const <BazaarCoupon>[];
    final filter = _filter;
    final all = _partners ?? const <BazaarPartner>[];
    final open = partnersOffering(all, null);
    final partners = partnersOffering(all, filter);
    final loading = _partners == null && !_loadFailed;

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
          if (loading)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: StarLoader()),
            )
          else if (_partners == null)
            const BazaarNote(
              "Couldn't load the Bazaar. Pull down to try again.",
            )
          else if (open.isEmpty)
            const BazaarNote('No companies in the Bazaar right now.')
          else ...[
            _Banners(partners: open, onOpen: _openPartner),
            const _Heading('Services'),
            ServiceFilter(
              selected: filter,
              onChanged: (service) => setState(() => _filter = service),
            ),
            _Heading(
              'Companies',
              onViewAll:
                  () => _viewAll(
                    AllCompaniesPage(
                      partners: all,
                      filter: filter,
                      onOpen: _openPartner,
                    ),
                  ),
            ),
            for (final partner in partners.take(_preview))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PartnerCard(
                  partner: partner,
                  filter: filter,
                  onTap: () => _openPartner(partner),
                ),
              ),
          ],
          if (_partners != null) ...[
            _Heading(
              'Your coupons',
              onViewAll:
                  coupons.isEmpty
                      ? null
                      : () => _viewAll(
                        AllCouponsPage(
                          service: _service,
                          partners: all,
                          onOpen: _openCoupon,
                        ),
                      ),
            ),
            if (_loadFailed)
              const BazaarNote(
                "Couldn't load your coupons. Pull down to try again.",
              )
            else if (coupons.isEmpty)
              const BazaarNote('Coupons you get will show up here.')
            else
              ...couponRows(coupons, all, _openCoupon),
          ],
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.onViewAll});
  final String text;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 0, 4),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(child: Text(text, style: BrandText.display(size: 20))),
          if (onViewAll != null)
            TextButton(
              onPressed: onViewAll,
              child: Text(
                'View all',
                semanticsLabel: 'View all, $text',
                style: TextStyle(color: AppColors.heroPink, fontSize: 14),
              ),
            ),
        ],
      ),
    ),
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

/// Swipeable promos, one per company.
class _Banners extends StatefulWidget {
  const _Banners({required this.partners, required this.onOpen});
  final List<BazaarPartner> partners;
  final void Function(BazaarPartner) onOpen;

  @override
  State<_Banners> createState() => _BannersState();
}

class _BannersState extends State<_Banners> {
  // With several, the edge of the next one shows.
  late var _controller = _newController();

  PageController _newController() =>
      PageController(viewportFraction: widget.partners.length > 1 ? 0.92 : 1);

  @override
  void didUpdateWidget(_Banners old) {
    super.didUpdateWidget(old);
    if ((old.partners.length > 1) == (widget.partners.length > 1)) return;
    final before = _controller;
    _controller = _newController();
    WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
  }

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
        for (final partner in widget.partners)
          Padding(
            padding: EdgeInsets.only(
              right: widget.partners.length > 1 ? 10 : 0,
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
                        Row(
                          children: [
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
                            if (partner.url case final url?) ...[
                              const SizedBox(width: 8),
                              IconButton.outlined(
                                tooltip: 'Open ${partner.name} website',
                                onPressed:
                                    () => openPartnerSite(
                                      context,
                                      partner.name,
                                      url,
                                    ),
                                style: IconButton.styleFrom(
                                  backgroundColor: const Color(0x2EFFFFFF),
                                  side: const BorderSide(color: Colors.white54),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  fixedSize: const Size(44, 36),
                                  minimumSize: Size.zero,
                                  padding: EdgeInsets.zero,
                                ),
                                icon: const Icon(
                                  Icons.language_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ],
                          ],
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
