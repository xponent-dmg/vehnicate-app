// lib/Pages/bazaar/data/bazaar_offers.dart

import 'package:vehnway/Pages/bazaar/models/bazaar_offer.dart';

/// Central list of all active Bazaar partner offers.
/// Add new [BazaarOffer] entries here when onboarding new partners.
const List<BazaarOffer> kBazaarOffers = [
  BazaarOffer(
    id: 'service_geni_inspection',
    partnerUid: 'partner_service_geni',
    partnerName: 'Service Geni',
    tagline: '10% off on vehicle inspection',
    description:
        'Get a professional vehicle inspection at a Service Geni certified '
        'centre and enjoy an exclusive 10% discount — available only to '
        'vehnWay users during the pilot in Chennai. Purchase this offer with '
        'your Liquid Ellars to unlock the redemption link.',
    category: 'Vehicle Health',
    redeemUrl: 'https://inspection.servicegeni.in',
    previewUrl: 'https://inspection.servicegeni.in',
    priceEllar: 10,
    // logoAsset: 'assets/logos/service_geni.png',  // uncomment once asset is added
    accentColorValue: 0xFF1A73E8,
  ),
];
