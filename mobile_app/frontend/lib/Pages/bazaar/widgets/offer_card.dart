import 'package:flutter/material.dart';
import 'package:vehnway/Pages/bazaar/models/bazaar_offer.dart';
import 'package:vehnway/Pages/bazaar/partner_webview_page.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

class OfferCard extends StatelessWidget {
  const OfferCard({
    super.key,
    required this.offer,
    required this.userLiquidEllar,
    this.isPurchased = false,
    this.isPurchasing = false,
    this.onBuy,
  });

  final BazaarOffer offer;
  final int userLiquidEllar;
  final bool isPurchased;
  final bool isPurchasing;
  final VoidCallback? onBuy;

  void _open(BuildContext context, String url) => Navigator.push(
    context,
    MaterialPageRoute(
      builder:
          (_) => PartnerWebviewPage(partnerName: offer.partnerName, url: url),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final shortfall = offer.priceEllar - userLiquidEllar;
    return GlassCard(
      radius: 24,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _PartnerLogo(offer),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      offer.partnerName,
                      style: TextStyle(
                        color: AppColors.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      offer.category,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isPurchased)
                const _Pill(
                  icon: Icons.check_rounded,
                  label: 'Unlocked',
                  color: AppColors.liveGreen,
                )
              else
                _Pill(
                  icon: Icons.water_drop_outlined,
                  label: '${offer.priceEllar}',
                  color: AppColors.heroPink,
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(offer.tagline, style: BrandText.display(size: 21)),
          const SizedBox(height: 8),
          Text(
            offer.description,
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 13.5,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          if (isPurchased)
            BrandButton(
              label: 'Redeem discount',
              icon: Icons.open_in_new_rounded,
              onPressed: () => _open(context, offer.redeemUrl),
            )
          else ...[
            BrandButton(
              label:
                  shortfall > 0
                      ? 'Need $shortfall more Ellars'
                      : 'Buy for ${offer.priceEllar} Ellars',
              loading: isPurchasing,
              secondary: shortfall > 0,
              onPressed: shortfall > 0 ? null : onBuy,
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => _open(context, offer.partnerPageUrl),
              child: Text(
                'View partner page',
                style: TextStyle(color: AppColors.textBody, fontSize: 13.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label, required this.color});
  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: AppColors.text,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _PartnerLogo extends StatelessWidget {
  const _PartnerLogo(this.offer);
  final BazaarOffer offer;

  @override
  Widget build(BuildContext context) {
    final logo = offer.logoAsset;
    final accent = Color(offer.accentColorValue);
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: logo != null ? Colors.white : accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
      ),
      child:
          logo != null
              ? Image.asset(logo, fit: BoxFit.contain)
              : Text(
                offer.partnerName.substring(0, 1).toUpperCase(),
                style: TextStyle(
                  color: accent,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
    );
  }
}
