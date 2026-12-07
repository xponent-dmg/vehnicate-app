// lib/Pages/bazaar/widgets/offer_card.dart

import 'package:flutter/material.dart';
import 'package:vehnway/Pages/bazaar/models/bazaar_offer.dart';
import 'package:vehnway/Pages/bazaar/partner_webview_page.dart';
import 'package:vehnway/Widgets/glass_lite_container.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

class OfferCard extends StatelessWidget {
  final BazaarOffer offer;
  const OfferCard({super.key, required this.offer});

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
                  // Logo / fallback icon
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
                        const SizedBox(height: 2),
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
                ],
              ),
            ),

            // ── Body ────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Tagline / discount headline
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

                  // Description
                  Text(
                    offer.description,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Redeem button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder:
                                (_) => PartnerWebviewPage(
                                  partnerName: offer.partnerName,
                                  url: offer.redeemUrl,
                                ),
                          ),
                        );
                      },
                      icon: const Icon(
                        Icons.open_in_browser_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                      label: const Text(
                        'Redeem Discount',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accentColor,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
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
