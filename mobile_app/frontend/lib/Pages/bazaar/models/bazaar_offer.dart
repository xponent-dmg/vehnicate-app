// lib/Pages/bazaar/models/bazaar_offer.dart

class BazaarOffer {
  final String id;
  final String partnerUid;
  final String partnerName;
  final String tagline;
  final String description;
  final String category;
  final String redeemUrl;
  final String? previewUrl;
  final int priceEllar;

  /// Relative URL/asset path to the partner logo, e.g. 'assets/logos/service_geni.png'.
  /// Set to null if no logo asset is available yet.
  final String? logoAsset;

  /// Colour used as an accent behind the logo / card highlight (hex-style int).
  final int accentColorValue;

  const BazaarOffer({
    required this.id,
    required this.partnerUid,
    required this.partnerName,
    required this.tagline,
    required this.description,
    required this.category,
    required this.redeemUrl,
    required this.priceEllar,
    this.previewUrl,
    this.logoAsset,
    this.accentColorValue = 0xFF555FDB,
  });

  String get partnerPageUrl => previewUrl ?? redeemUrl;
}
