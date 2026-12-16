import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:vehnway/Pages/bazaar/bazaar_partners.dart';
import 'package:vehnway/Pages/bazaar/coupon_page.dart';
import 'package:vehnway/Pages/bazaar/coupon_ticket.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/Widgets/star_loader.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/services/supabase/bazaar_service.dart';

/// Spend Liquid Ellars on partner coupons.
class BazaarPage extends StatefulWidget {
  const BazaarPage({super.key, this.service});

  /// Only set in tests.
  final BazaarService? service;

  @override
  State<BazaarPage> createState() => _BazaarPageState();
}

class _BazaarPageState extends State<BazaarPage>
    with AutomaticKeepAliveClientMixin {
  late final BazaarService _service = widget.service ?? BazaarService();

  List<BazaarCoupon>? _coupons;
  bool _loadFailed = false;
  bool _buying = false;

  /// Kept after an unclear failure, so trying again can't charge twice.
  ({String id, String partnerId, double ellars})? _unconfirmed;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadCoupons();
  }

  Future<void> _loadCoupons() async {
    try {
      final coupons = await _service.fetchCoupons();
      if (!mounted) return;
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

  void _open(BazaarCoupon coupon, BazaarPartner partner) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => CouponPage(coupon: coupon, partner: partner),
    ),
  );

  Future<void> _buy(BazaarPartner partner, double ellars) async {
    if (_buying) return;
    setState(() => _buying = true);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmDialog(partner: partner, ellars: ellars),
    );
    if (!mounted) return;
    if (ok != true) return setState(() => _buying = false);

    final last = _unconfirmed;
    final request =
        last != null && last.partnerId == partner.id && last.ellars == ellars
            ? last
            : (id: const Uuid().v4(), partnerId: partner.id, ellars: ellars);
    BazaarCoupon? bought;
    try {
      bought = await _service.buyCoupon(
        requestId: request.id,
        partnerId: partner.id,
        ellars: ellars,
      );
      _unconfirmed = null;
    } on BazaarException catch (e) {
      _unconfirmed = e.uncertain ? request : null;
      if (mounted) CustomSnackBar.showError(context, e.message);
    }
    if (!mounted) return;
    setState(() => _buying = false);
    _refresh();
    if (bought != null) _open(bought, partner);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final balance = context.watch<UserProvider>().currentUser?.liquidEllar ?? 0;
    final coupons = [...?_coupons]
      ..sort((a, b) => (a.isReady ? 0 : 1) - (b.isReady ? 0 : 1));

    return StarRefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          10,
          16,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          _Balance(balance),
          const SizedBox(height: 18),
          for (final partner in kBazaarPartners)
            PartnerTicket(
              partner: partner,
              balance: balance,
              buying: _buying,
              onBuy: (ellars) => _buy(partner, ellars),
            ),
          const SizedBox(height: 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text('Your coupons', style: BrandText.display(size: 20)),
          ),
          const SizedBox(height: 12),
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
                      onTap: () => _open(coupon, partner),
                    ),
                  ),
        ],
      ),
    );
  }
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

class _Balance extends StatelessWidget {
  const _Balance(this.balance);
  final double balance;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Row(
      children: [
        const Icon(
          Icons.water_drop_rounded,
          color: AppColors.heroPink,
          size: 20,
        ),
        const SizedBox(width: 8),
        Text(shortNumber(balance), style: BrandText.metric(size: 26)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Liquid Ellars to spend',
            style: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
          ),
        ),
      ],
    ),
  );
}

/// The partner's offer, with the slider that sets how much to spend.
class PartnerTicket extends StatefulWidget {
  const PartnerTicket({
    super.key,
    required this.partner,
    required this.balance,
    required this.onBuy,
    this.buying = false,
  });

  final BazaarPartner partner;
  final double balance;
  final bool buying;
  final void Function(double ellars) onBuy;

  @override
  State<PartnerTicket> createState() => _PartnerTicketState();
}

class _PartnerTicketState extends State<PartnerTicket> {
  /// Null until the slider is moved: then the most this wallet can buy.
  double? _chosen;

  double get _ellars =>
      _chosen ??
      (min(widget.balance, widget.partner.maxEllars) * 2).floorToDouble().clamp(
            2,
            widget.partner.maxEllars * 2,
          ) /
          2;

  @override
  Widget build(BuildContext context) {
    final partner = widget.partner;
    final ellars = _ellars;
    final short = ellars - widget.balance;
    final full = ellars >= partner.maxEllars;
    final soft = Colors.white.withValues(alpha: 0.85);

    return CouponTicket(
      top: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PartnerMark(partner.name, size: 46),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        partner.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        partner.about,
                        style: TextStyle(color: soft, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 26),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Percent(
                    partner.inspectionFor(ellars),
                    'off a vehicle inspection',
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 16, 16, 0),
                  child: Text('or', style: TextStyle(color: soft)),
                ),
                Expanded(
                  child: _Percent(
                    partner.serviceFor(ellars),
                    'off a general service',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 22),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Ellars to spend', style: TextStyle(color: soft)),
                ),
                Text(
                  '${shortNumber(ellars)} of ${shortNumber(partner.maxEllars)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SliderTheme(
              data: SliderThemeData(
                trackHeight: 8,
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 12,
                ),
                activeTrackColor: Colors.white,
                inactiveTrackColor: Colors.white.withValues(alpha: 0.25),
                thumbColor: Colors.white,
                overlayColor: Colors.white.withValues(alpha: 0.15),
                activeTickMarkColor: Colors.transparent,
                inactiveTickMarkColor: Colors.transparent,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 13),
                showValueIndicator: ShowValueIndicator.never,
              ),
              child: Slider(
                value: ellars,
                min: 1,
                max: partner.maxEllars,
                divisions: ((partner.maxEllars - 1) * 2).round(),
                semanticFormatterCallback: (v) => '${shortNumber(v)} Ellars',
                onChanged:
                    widget.buying
                        ? null
                        : (v) {
                          final next = (v * 2).round() / 2;
                          if (next == ellars) return;
                          HapticFeedback.selectionClick();
                          setState(() => _chosen = next);
                        },
              ),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                full
                    ? 'That gets you the full discount.'
                    : 'Spend ${shortNumber(partner.maxEllars)} for the full '
                        '${shortNumber(partner.inspectionPct)}% or '
                        '${shortNumber(partner.servicePct)}%.',
                style: TextStyle(color: soft, fontSize: 12.5),
              ),
            ),
            const SizedBox(height: 18),
            TicketButton(
              onPressed:
                  widget.buying || short > 0
                      ? null
                      : () => widget.onBuy(ellars),
              child:
                  widget.buying
                      ? const StarLoader.small(color: Colors.white)
                      : Text(
                        short > 0
                            ? 'Earn ${shortNumber(short)} more to get this'
                            : 'Get coupon',
                      ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Percent extends StatelessWidget {
  const _Percent(this.value, this.label);
  final double value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          '${shortNumber(value)}%',
          style: BrandText.metric(
            size: 44,
            color: Colors.white,
            weight: FontWeight.w500,
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text(label, style: const TextStyle(color: Colors.white, fontSize: 13)),
    ],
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

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({required this.partner, required this.ellars});
  final BazaarPartner partner;
  final double ellars;

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: AppColors.surface,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    title: Text(
      'Spend ${shortNumber(ellars)} Ellars?',
      style: BrandText.display(size: 22),
    ),
    content: Text(
      'You get one ${partner.name} coupon for '
      '${shortNumber(partner.inspectionFor(ellars))}% off an inspection or '
      '${shortNumber(partner.serviceFor(ellars))}% off a service. '
      "The Ellars leave your wallet now and can't be returned.",
      style: TextStyle(color: AppColors.textBody, height: 1.5),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
      ),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.brandPink,
          foregroundColor: Colors.white,
        ),
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Get coupon'),
      ),
    ],
  );
}
