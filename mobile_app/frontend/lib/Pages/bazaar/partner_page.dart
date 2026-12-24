import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:vehnway/Pages/bazaar/bazaar_partners.dart';
import 'package:vehnway/Pages/bazaar/coupon_page.dart';
import 'package:vehnway/Pages/bazaar/coupon_ticket.dart';
import 'package:vehnway/Pages/bazaar/partner_webview_page.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/Widgets/star_loader.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/services/practice_bazaar_service.dart';
import 'package:vehnway/services/supabase/bazaar_service.dart';

/// A purchase that may have gone through. Kept while the app is open, even if
/// the page is closed, so trying again can't charge twice.
({String id, String partnerId, double ellars})? _unconfirmed;

/// One company: choose how many Ellars to spend and get a coupon.
class PartnerPage extends StatefulWidget {
  const PartnerPage({
    super.key,
    required this.partner,
    required this.service,
    this.onCouponClosed,
  });
  final BazaarPartner partner;
  final BazaarService service;

  /// The new coupon's page was closed. It may have been used by then.
  final VoidCallback? onCouponClosed;

  @override
  State<PartnerPage> createState() => _PartnerPageState();
}

class _PartnerPageState extends State<PartnerPage> {
  bool _buying = false;

  Future<void> _buy(double ellars) async {
    if (_buying) return;
    final partner = widget.partner;
    setState(() => _buying = true);
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (_) => _ConfirmDialog(
            partner: partner,
            ellars: ellars,
            practice: widget.service is PracticeBazaarService,
          ),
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
      bought = await widget.service.buyCoupon(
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
    if (widget.service is! PracticeBazaarService) {
      context.read<UserProvider>().refresh();
    }
    if (bought == null) return setState(() => _buying = false);
    // Back from the coupon goes to the Bazaar, where it's now listed.
    final onClosed = widget.onCouponClosed;
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder:
            (_) => CouponPage(
              coupon: bought!,
              partner: partner,
              service: widget.service,
              isNew: true,
            ),
      ),
    );
    onClosed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final partner = widget.partner;
    final service = widget.service;
    final practice = service is PracticeBazaarService ? service : null;
    final balance =
        practice?.balance ??
        context.watch<UserProvider>().currentUser?.liquidEllar ??
        0;
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: BrandBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.arrow_back_rounded, color: AppColors.text),
                  ),
                  const Spacer(),
                  if (practice != null) ...[
                    const PracticeTag(),
                    const SizedBox(width: 8),
                  ],
                  EllarBalance(balance),
                  const SizedBox(width: 8),
                ],
              ),
              const SizedBox(height: 14),
              PartnerTicket(
                partner: partner,
                balance: balance,
                buying: _buying,
                onBuy: _buy,
              ),
              const SizedBox(height: 20),
              Text(
                'Your coupon works once, for one of the two services, and '
                'lasts ${partner.validDays} days.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, height: 1.5),
              ),
              const SizedBox(height: 8),
              if (partner.address != null || partner.phone != null)
                SelectableText(
                  [
                    if (partner.address case final address?) address,
                    if (partner.phone case final phone?) phone,
                  ].join('\n'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textBody, height: 1.5),
                ),
              if (partner.url case final url?)
                TextButton(
                  onPressed:
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (_) => PartnerWebviewPage(
                                partnerName: partner.name,
                                url: url,
                              ),
                        ),
                      ),
                  child: Text(
                    'Open ${partner.name} website',
                    style: TextStyle(color: AppColors.textBody),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class EllarBalance extends StatelessWidget {
  const EllarBalance(this.balance, {super.key});
  final double balance;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${shortNumber(balance)} Liquid Ellars to spend',
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 14, 7),
      decoration: BoxDecoration(
        color: AppColors.cardFill,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.water_drop_rounded,
            color: AppColors.heroTeal,
            size: 17,
          ),
          const SizedBox(width: 6),
          Text(
            '${shortNumber(balance)} Ellars',
            style: TextStyle(
              color: AppColors.text,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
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
                PartnerMark(partner, size: 46),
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

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({
    required this.partner,
    required this.ellars,
    required this.practice,
  });
  final bool practice;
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
      '${practice ? 'This is practice, so no real Ellars are spent.' : "The Ellars leave your wallet now and can't be returned. ${partner.name} will see your name with the coupon."}',
      style: TextStyle(color: AppColors.textBody, height: 1.5),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
      ),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.brandTeal,
          foregroundColor: Colors.white,
        ),
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Get coupon'),
      ),
    ],
  );
}
