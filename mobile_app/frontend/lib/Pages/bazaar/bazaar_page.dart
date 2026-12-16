import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/star_loader.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/bazaar/data/bazaar_offers.dart';
import 'package:vehnway/Pages/bazaar/models/bazaar_offer.dart';
import 'package:vehnway/Pages/bazaar/widgets/offer_card.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/services/supabase/bazaar_service.dart';

/// Partner offers bought with Liquid Ellars.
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

  Set<String>? _purchased;
  bool _loading = true;
  String? _buyingId;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadPurchased();
  }

  Future<void> _loadPurchased() async {
    final ids = await _service.fetchPurchasedOfferIds();
    if (!mounted) return;
    setState(() {
      _purchased = ids ?? _purchased;
      _loading = false;
    });
  }

  Future<void> _refresh() =>
      Future.wait([context.read<UserProvider>().refresh(), _loadPurchased()]);

  Future<void> _buy(BazaarOffer offer, int balance) async {
    if (_buyingId != null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmPurchase(offer: offer, balance: balance),
    );
    if (ok != true || !mounted || _buyingId != null) return;

    setState(() => _buyingId = offer.id);
    try {
      final result = await _service.purchaseOffer(offer);
      if (!mounted) return;
      setState(() => _purchased = {...?_purchased, result.offerId});
      CustomSnackBar.showSuccess(
        context,
        result.alreadyPurchased
            ? 'You already have this offer.'
            : 'Offer unlocked. Tap Redeem discount to use it.',
      );
    } on BazaarPurchaseException catch (e) {
      if (mounted) CustomSnackBar.showError(context, e.message);
    }
    // Also after an error: the purchase may have gone through.
    if (mounted) await _refresh();
    if (mounted) setState(() => _buyingId = null);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final user = context.watch<UserProvider>().currentUser;
    final balance = user?.liquidEllar ?? 0;
    final purchased = _purchased;

    List<Widget> cards(bool owned) => [
      for (final offer in kBazaarOffers)
        if (purchased!.contains(offer.id) == owned)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: OfferCard(
              offer: offer,
              userLiquidEllar: balance,
              isPurchased: owned,
              isPurchasing: _buyingId == offer.id,
              onBuy: () => _buy(offer, balance),
            ),
          ),
    ];
    final mine = purchased == null ? const <Widget>[] : cards(true);
    final available = purchased == null ? const <Widget>[] : cards(false);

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
          _Wallet(liquid: balance, frozen: user?.frozenEllar ?? 0),
          if (purchased == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child:
                    _loading
                        ? const StarLoader()
                        : Text(
                          "Couldn't load your offers. Pull down to try again.",
                          style: TextStyle(color: AppColors.textMuted),
                        ),
              ),
            )
          else ...[
            if (mine.isNotEmpty) ...[const _Heading('Your offers'), ...mine],
            if (available.isNotEmpty) ...[
              const _Heading('Partner offers'),
              ...available,
            ],
          ],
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
    padding: const EdgeInsets.fromLTRB(4, 24, 4, 12),
    child: Text(text, style: BrandText.display(size: 20)),
  );
}

class _Wallet extends StatelessWidget {
  const _Wallet({required this.liquid, required this.frozen});
  final int liquid;
  final int frozen;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.brandPinkSoft, AppColors.brandPurpleSoft],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Liquid Ellars to spend',
            style: TextStyle(color: Colors.white, fontSize: 13.5),
          ),
          const SizedBox(height: 8),
          Text(
            '$liquid',
            style: BrandText.metric(size: 48, color: Colors.white),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(Icons.ac_unit_rounded, size: 15, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                '$frozen frozen',
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConfirmPurchase extends StatelessWidget {
  const _ConfirmPurchase({required this.offer, required this.balance});
  final BazaarOffer offer;
  final int balance;

  @override
  Widget build(BuildContext context) {
    Widget row(String label, int value) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: AppColors.textMuted)),
          Text(
            '$value Ellars',
            style: TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    return AlertDialog(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text('Buy this offer?', style: BrandText.display(size: 22)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${offer.partnerName}: ${offer.tagline}',
            style: TextStyle(color: AppColors.textBody, height: 1.4),
          ),
          const SizedBox(height: 8),
          row('Price', offer.priceEllar),
          row('You have', balance),
          row('Left after', balance - offer.priceEllar),
        ],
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
          child: Text('Buy for ${offer.priceEllar}'),
        ),
      ],
    );
  }
}
