import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/bazaar/data/bazaar_offers.dart';
import 'package:vehnway/Pages/bazaar/models/bazaar_offer.dart';
import 'package:vehnway/Pages/bazaar/widgets/offer_card.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/Widgets/glass_lite_container.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/services/supabase/bazaar_service.dart';

class BazaarPage extends StatefulWidget {
  const BazaarPage({super.key});

  @override
  State<BazaarPage> createState() => _BazaarPageState();
}

class _BazaarPageState extends State<BazaarPage> {
  static const String _environment = String.fromEnvironment(
    'ENVIRONMENT',
    defaultValue: 'prod',
  );

  bool get _isTestEnvironment => _environment == 'test';

  final List<BazaarOffer> _offers = kBazaarOffers;
  final BazaarService _bazaarService = BazaarService();

  Set<String> _purchasedOfferIds = <String>{};
  bool _isLoadingPurchases = true;
  String? _purchasingOfferId;
  String? _refundingOfferId;

  @override
  void initState() {
    super.initState();
    _loadPurchasedOffers();
  }

  Future<void> _loadPurchasedOffers() async {
    final ids = await _bazaarService.fetchPurchasedOfferIds();
    if (!mounted) return;
    setState(() {
      _purchasedOfferIds = ids;
      _isLoadingPurchases = false;
    });
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      Provider.of<UserProvider>(context, listen: false).refresh(),
      _loadPurchasedOffers(),
    ]);
  }

  Future<void> _handleBuyOffer(BazaarOffer offer, int currentLiquidEllar) async {
    final confirmed = await _showPurchaseConfirmationDialog(
      offer: offer,
      currentLiquidEllar: currentLiquidEllar,
    );
    if (!confirmed || !mounted) return;

    setState(() => _purchasingOfferId = offer.id);

    try {
      final result = await _bazaarService.purchaseOffer(offer);
      if (!mounted) return;

      setState(() {
        _purchasedOfferIds = {..._purchasedOfferIds, result.offerId};
        _purchasingOfferId = null;
      });

      await Provider.of<UserProvider>(context, listen: false).refresh();
      if (!mounted) return;

      if (result.alreadyPurchased) {
        CustomSnackBar.showInfo(
          context,
          'You already unlocked ${offer.partnerName}. Tap Redeem Discount!',
        );
      } else {
        CustomSnackBar.showSuccess(
          context,
          'Purchased ${offer.partnerName} offer! Discount unlocked.',
        );
      }
    } on BazaarPurchaseException catch (e) {
      if (!mounted) return;
      setState(() => _purchasingOfferId = null);
      CustomSnackBar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _purchasingOfferId = null);
      CustomSnackBar.showError(
        context,
        'Could not complete purchase. Please try again.',
      );
    }
  }

  Future<void> _handleDebugRefund(BazaarOffer offer) async {
    if (!_isTestEnvironment) return;

    setState(() => _refundingOfferId = offer.id);

    try {
      final result = await _bazaarService.debugRefundOffer(offer);
      if (!mounted) return;

      setState(() {
        _purchasedOfferIds =
            _purchasedOfferIds.where((id) => id != result.offerId).toSet();
        _refundingOfferId = null;
      });

      await Provider.of<UserProvider>(context, listen: false).refresh();
      if (!mounted) return;

      CustomSnackBar.showInfo(
        context,
        'Debug refund: +${offer.priceEllar} Liquid Ellars restored. You can buy ${offer.partnerName} again.',
      );
    } on BazaarPurchaseException catch (e) {
      if (!mounted) return;
      setState(() => _refundingOfferId = null);
      CustomSnackBar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _refundingOfferId = null);
      CustomSnackBar.showError(
        context,
        'Could not process debug refund. Please try again.',
      );
    }
  }

  Future<bool> _showPurchaseConfirmationDialog({
    required BazaarOffer offer,
    required int currentLiquidEllar,
  }) async {
    final remaining = currentLiquidEllar - offer.priceEllar;
    final accentColor = Color(offer.accentColorValue);

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.darkGreyBackground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: Colors.white.withOpacity(0.12)),
          ),
          title: const Text(
            'Confirm Offer Purchase',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${offer.partnerName} — ${offer.tagline}',
                style: TextStyle(
                  color: accentColor,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              _BalanceSummaryRow(
                label: 'Offer Cost',
                value: '${offer.priceEllar} Liquid Ellars',
                valueColor: Colors.white,
              ),
              const SizedBox(height: 8),
              _BalanceSummaryRow(
                label: 'Current Balance',
                value: '$currentLiquidEllar Liquid Ellars',
                valueColor: Colors.white70,
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(color: Colors.white12, height: 1),
              ),
              _BalanceSummaryRow(
                label: 'Remaining After Purchase',
                value: '$remaining Liquid Ellars',
                valueColor: AppColors.severitySuccess,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(
                'Cancel',
                style: TextStyle(color: Colors.white60),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: accentColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'Buy (${offer.priceEllar} Ellars)',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );

    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: StarRefreshIndicator(
          onRefresh: _refreshAll,
          child: Consumer<UserProvider>(
            builder: (context, userProvider, _) {
              final liquidEllar = userProvider.currentUser?.liquidEllar ?? 0;
              final activeOffers =
                  _offers
                      .where((offer) => _purchasedOfferIds.contains(offer.id))
                      .toList();
              final availableOffers =
                  _offers
                      .where((offer) => !_purchasedOfferIds.contains(offer.id))
                      .toList();

              return CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        // ── Wallet Banner ───────────────────────────────────
                        _WalletBanner(),
                        const SizedBox(height: 24),

                        // ── Active Partner Offers Header ────────────────────
                        _SectionHeader(
                          title: 'Active Partner Offers',
                          subtitle:
                              'Unlocked offers ready to redeem with our partners',
                          count: activeOffers.length,
                          badgeColor: AppColors.severitySuccess,
                        ),
                        const SizedBox(height: 12),
                      ]),
                    ),
                  ),

                  // ── Active Partner Offers List / Empty State ────────────
                  if (activeOffers.isEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverToBoxAdapter(
                        child: _EmptySectionCard(
                          icon: Icons.verified_outlined,
                          message:
                              _isLoadingPurchases
                                  ? 'Checking your active offers...'
                                  : 'No active partner offers yet. Buy an offer below to unlock its discount.',
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final offer = activeOffers[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: OfferCard(
                              offer: offer,
                              userLiquidEllar: liquidEllar,
                              isPurchased: true,
                              isLoadingStatus: _isLoadingPurchases,
                              isRefunding: _refundingOfferId == offer.id,
                              onDebugRefund:
                                  _isTestEnvironment
                                      ? () => _handleDebugRefund(offer)
                                      : null,
                            ),
                          );
                        }, childCount: activeOffers.length),
                      ),
                    ),

                  // ── Available Partner Offers Header ─────────────────────
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    sliver: SliverToBoxAdapter(
                      child: _SectionHeader(
                        title: 'Available Partner Offers',
                        subtitle:
                            'Preview partner pages and buy offers with Liquid Ellars',
                        count: availableOffers.length,
                        badgeColor: AppColors.primary,
                      ),
                    ),
                  ),

                  // ── Available Partner Offers List / Empty State ─────────
                  if (availableOffers.isEmpty)
                    const SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverToBoxAdapter(
                        child: _EmptySectionCard(
                          icon: Icons.check_circle_outline_rounded,
                          message:
                              'You have unlocked all currently available partner offers.',
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final offer = availableOffers[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: OfferCard(
                              offer: offer,
                              userLiquidEllar: liquidEllar,
                              isPurchased: false,
                              isLoadingStatus: _isLoadingPurchases,
                              isPurchasing: _purchasingOfferId == offer.id,
                              onBuy: () => _handleBuyOffer(offer, liquidEllar),
                            ),
                          );
                        }, childCount: availableOffers.length),
                      ),
                    ),

                  // Bottom padding so last card clears the nav bar
                  const SliverToBoxAdapter(child: SizedBox(height: 120)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final int count;
  final Color badgeColor;

  const _SectionHeader({
    required this.title,
    required this.subtitle,
    required this.count,
    required this.badgeColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: badgeColor.withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: badgeColor.withOpacity(0.45)),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  color: badgeColor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(color: Colors.white54, fontSize: 13),
        ),
      ],
    );
  }
}

class _EmptySectionCard extends StatelessWidget {
  final IconData icon;
  final String message;

  const _EmptySectionCard({
    required this.icon,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassLiteContainer(
        backgroundColor: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        hasBorder: true,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          children: [
            Icon(icon, color: Colors.white38, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BalanceSummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _BalanceSummaryRow({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white60, fontSize: 13),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

// ─── Wallet Balance Banner ────────────────────────────────────────────────────

class _WalletBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Consumer<UserProvider>(
      builder: (context, userProvider, _) {
        final liquid = userProvider.currentUser?.liquidEllar ?? 0;
        final frozen = userProvider.currentUser?.frozenEllar ?? 0;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.primary, AppColors.accent],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withOpacity(0.35),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Your Ellar Wallet',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Liquid Ellars',
                        style: TextStyle(color: Colors.white60, fontSize: 11),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.water_drop_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '$liquid',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                              height: 1,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(width: 32),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Frozen Ellars',
                        style: TextStyle(color: Colors.white60, fontSize: 11),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.ac_unit_rounded,
                            color: Colors.white70,
                            size: 16,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '$frozen',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              height: 1,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(color: Colors.white24, height: 1),
              const SizedBox(height: 10),
              const Text(
                'Drive more to earn ellars and unlock exclusive partner deals.',
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ],
          ),
        );
      },
    );
  }
}
