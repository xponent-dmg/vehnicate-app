import 'package:flutter/material.dart';
import 'package:vehnway/Pages/bazaar/bazaar_cards.dart';
import 'package:vehnway/Pages/bazaar/bazaar_partners.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/star_loader.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/services/supabase/bazaar_service.dart';

List<BazaarPartner> partnersOffering(
  List<BazaarPartner> partners,
  PartnerService? service,
) => [
  for (final p in partners)
    if (p.isOpen && (service == null || p.fullPct(service) > 0)) p,
];

List<Widget> couponRows(
  List<BazaarCoupon> coupons,
  List<BazaarPartner> partners,
  void Function(BazaarCoupon, BazaarPartner) onOpen,
) => [
  for (final coupon in coupons)
    for (final partner in partners)
      if (partner.id == coupon.partnerId)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: CouponRow(
            coupon: coupon,
            partner: partner,
            onTap: () => onOpen(coupon, partner),
          ),
        ),
];

/// Every company, opened from "View all" on the Bazaar.
class AllCompaniesPage extends StatefulWidget {
  const AllCompaniesPage({
    super.key,
    required this.partners,
    this.filter,
    required this.onOpen,
  });
  final List<BazaarPartner> partners;
  final PartnerService? filter;
  final void Function(BazaarPartner) onOpen;

  @override
  State<AllCompaniesPage> createState() => _AllCompaniesPageState();
}

class _AllCompaniesPageState extends State<AllCompaniesPage> {
  late PartnerService? _filter = widget.filter;

  @override
  Widget build(BuildContext context) => _ListPage(
    title: 'Companies',
    children: [
      ServiceFilter(
        selected: _filter,
        onChanged: (service) => setState(() => _filter = service),
      ),
      const SizedBox(height: 20),
      for (final partner in partnersOffering(widget.partners, _filter))
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PartnerCard(
            partner: partner,
            filter: _filter,
            onTap: () => widget.onOpen(partner),
          ),
        ),
    ],
  );
}

/// Every coupon the user has bought, opened from "View all" on the Bazaar.
class AllCouponsPage extends StatefulWidget {
  const AllCouponsPage({
    super.key,
    required this.service,
    required this.partners,
    required this.onOpen,
  });
  final BazaarService service;
  final List<BazaarPartner> partners;

  /// Finishes when the coupon is closed.
  final Future<void> Function(BazaarCoupon, BazaarPartner) onOpen;

  @override
  State<AllCouponsPage> createState() => _AllCouponsPageState();
}

class _AllCouponsPageState extends State<AllCouponsPage> {
  List<BazaarCoupon>? _coupons;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final coupons = await widget.service.fetchCoupons();
      if (!mounted) return;
      setState(() {
        _coupons = coupons;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _open(BazaarCoupon coupon, BazaarPartner partner) async {
    await widget.onOpen(coupon, partner);
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final coupons = _coupons;
    return _ListPage(
      title: 'Your coupons',
      onRefresh: _load,
      children: [
        if (_failed)
          const BazaarNote(
            "Couldn't load your coupons. Pull down to try again.",
          )
        else if (coupons == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: StarLoader()),
          )
        else
          ...couponRows(coupons, widget.partners, _open),
      ],
    );
  }
}

class _ListPage extends StatelessWidget {
  const _ListPage({
    required this.title,
    required this.children,
    this.onRefresh,
  });
  final String title;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final refresh = onRefresh;
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: children,
    );
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: BrandBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(title, style: BrandText.display(size: 24)),
                    ),
                  ],
                ),
              ),
              Expanded(
                child:
                    refresh == null
                        ? list
                        : StarRefreshIndicator(onRefresh: refresh, child: list),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
