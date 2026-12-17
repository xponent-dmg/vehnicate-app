// lib/Pages/bazaar/widgets/offer_card.dart

import 'package:flutter/material.dart';
import 'package:vehnway/Pages/bazaar/models/bazaar_offer.dart';
import 'package:vehnway/Pages/bazaar/partner_webview_page.dart';
import 'package:vehnway/Widgets/glass_lite_container.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

class OfferCard extends StatelessWidget {
  final BazaarOffer offer;
  final int userLiquidEllar;
  final bool isPurchased;
  final bool isPurchasing;
  final bool isRefunding;
  final bool isLoadingStatus;
  final VoidCallback? onBuy;
  final VoidCallback? onDebugRefund;

  const OfferCard({
    super.key,
    required this.offer,
    required this.userLiquidEllar,
    this.isPurchased = false,
    this.isPurchasing = false,
    this.isRefunding = false,
    this.isLoadingStatus = false,
    this.onBuy,
    this.onDebugRefund,
  });

  int get _ellarShortfall {
    final diff = offer.priceEllar - userLiquidEllar;
    return diff > 0 ? diff : 0;
  }

  bool get _hasEnoughEllars => userLiquidEllar >= offer.priceEllar;

  void _openPartnerPage(BuildContext context, {required String url}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => PartnerWebviewPage(
              partnerName: offer.partnerName,
              url: url,
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = Color(offer.accentColorValue);

    return GlassLiteContainer(
      backgroundColor: AppColors.cardBackground,
      borderRadius: BorderRadius.circular(20),
      hasBorder: true,
      hasShadow: true,
      padding: const EdgeInsets.all(0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Coloured header strip ───────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(
                color: accentColor.withOpacity(0.15),
                border: Border(
                  bottom: BorderSide(
                    color: accentColor.withOpacity(0.25),
                    width: 1,
                  ),
                ),
              ),
              child: Row(
                children: [
                  _PartnerLogo(offer: offer, accentColor: accentColor),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          offer.partnerName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: accentColor.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            offer.category,
                            style: TextStyle(
                              color: accentColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusOrPricePill(
                    isPurchased: isPurchased,
                    priceEllar: offer.priceEllar,
                    accentColor: accentColor,
                  ),
                ],
              ),
            ),

            // ── Body ────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.local_offer_rounded,
                        color: accentColor,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          offer.tagline,
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    offer.description,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                  if (!isPurchased) ...[
                    const SizedBox(height: 12),
                    _PartnerPreviewLink(
                      url: offer.partnerPageUrl,
                      accentColor: accentColor,
                      onTap:
                          () => _openPartnerPage(
                            context,
                            url: offer.partnerPageUrl,
                          ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _buildActionSection(context, accentColor),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionSection(BuildContext context, Color accentColor) {
    if (isLoadingStatus) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: null,
          style: ElevatedButton.styleFrom(
            disabledBackgroundColor: Colors.white12,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: 0,
          ),
          child: const SizedBox(
            height: 18,
            width: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white54,
            ),
          ),
        ),
      );
    }

    if (isPurchased) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed:
                  isRefunding
                      ? null
                      : () => _openPartnerPage(context, url: offer.redeemUrl),
              onLongPress:
                  (onDebugRefund != null && !isRefunding) ? onDebugRefund : null,
              icon:
                  isRefunding
                      ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                      : const Icon(
                        Icons.open_in_browser_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
              label: Text(
                isRefunding ? 'Refunding...' : 'Redeem Discount',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.severitySuccess,
                disabledBackgroundColor: AppColors.severitySuccess.withOpacity(
                  0.5,
                ),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
            ),
          ),
          if (onDebugRefund != null) ...[
            const SizedBox(height: 8),
            Text(
              'Test mode: Hold Redeem Discount to refund ${offer.priceEllar} ellars & re-buy.',
              style: const TextStyle(color: Colors.white38, fontSize: 11),
            ),
          ],
        ],
      );
    }

    final shortfall = _ellarShortfall;
    final canBuy = _hasEnoughEllars && !isPurchasing && onBuy != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: canBuy ? onBuy : null,
                icon:
                    isPurchasing
                        ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                        : Icon(
                          Icons.shopping_bag_rounded,
                          color: _hasEnoughEllars ? Colors.white : Colors.white38,
                          size: 18,
                        ),
                label: Text(
                  isPurchasing
                      ? 'Purchasing...'
                      : 'Buy (${offer.priceEllar} Ellars)',
                  style: TextStyle(
                    color: _hasEnoughEllars ? Colors.white : Colors.white38,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: accentColor,
                  disabledBackgroundColor: Colors.white12,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
              ),
            ),
            if (shortfall > 0) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.warning.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.warning.withOpacity(0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.water_drop_rounded,
                      color: AppColors.chartAmber,
                      size: 15,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Need $shortfall more',
                      style: const TextStyle(
                        color: AppColors.chartAmber,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: const [
            Icon(Icons.lock_outline_rounded, color: Colors.white38, size: 14),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'Buy this offer with Liquid Ellars to unlock Redeem Discount.',
                style: TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ─── Partner Page Preview Link ────────────────────────────────────────────────

class _PartnerPreviewLink extends StatelessWidget {
  final String url;
  final Color accentColor;
  final VoidCallback onTap;

  const _PartnerPreviewLink({
    required this.url,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withOpacity(0.12)),
        ),
        child: Row(
          children: [
            Icon(Icons.language_rounded, color: accentColor, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'View partner page & offers',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.9),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(Icons.open_in_new_rounded, color: accentColor, size: 15),
          ],
        ),
      ),
    );
  }
}

// ─── Status / Price Badge ─────────────────────────────────────────────────────

class _StatusOrPricePill extends StatelessWidget {
  final bool isPurchased;
  final int priceEllar;
  final Color accentColor;

  const _StatusOrPricePill({
    required this.isPurchased,
    required this.priceEllar,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    if (isPurchased) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.severitySuccess.withOpacity(0.18),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: AppColors.severitySuccess.withOpacity(0.5),
          ),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle_rounded,
              color: AppColors.severitySuccess,
              size: 14,
            ),
            SizedBox(width: 5),
            Text(
              'Unlocked',
              style: TextStyle(
                color: AppColors.severitySuccess,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: accentColor.withOpacity(0.2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accentColor.withOpacity(0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.water_drop_rounded,
            color: Colors.white,
            size: 14,
          ),
          const SizedBox(width: 4),
          Text(
            '$priceEllar',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Partner Logo widget ──────────────────────────────────────────────────────

class _PartnerLogo extends StatelessWidget {
  final BazaarOffer offer;
  final Color accentColor;

  const _PartnerLogo({required this.offer, required this.accentColor});

  @override
  Widget build(BuildContext context) {
    final logo = offer.logoAsset;

    if (logo != null) {
      return Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.asset(logo, fit: BoxFit.contain),
        ),
      );
    }

    // Fallback: coloured initial icon
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: accentColor.withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withOpacity(0.4)),
      ),
      child: Center(
        child: Text(
          offer.partnerName.substring(0, 1).toUpperCase(),
          style: TextStyle(
            color: accentColor,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
