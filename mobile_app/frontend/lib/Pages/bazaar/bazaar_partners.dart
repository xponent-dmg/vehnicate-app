import 'package:flutter/material.dart';

enum PartnerService {
  inspection('Vehicle inspection', Icons.fact_check_outlined),
  general('General service', Icons.build_outlined);

  const PartnerService(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// A partner whose discounts can be bought with Liquid Ellars.
///
/// Real ones come from the `partner_stores` table. The database has the final
/// say on what a coupon is worth.
class BazaarPartner {
  const BazaarPartner({
    required this.id,
    required this.name,
    required this.about,
    required this.headline,
    this.bannerAsset = _defaultBanner,
    this.markAsset,
    this.logoAsset,
    this.imageUrl,
    this.url,
    this.address,
    this.phone,
    this.isOpen = true,
    required this.maxEllars,
    required this.inspectionPct,
    required this.servicePct,
    required this.validDays,
  });

  /// A row of `bazaar_stores()`. Companies the app knows keep their built-in
  /// logo and banner.
  factory BazaarPartner.fromStore(Map<String, dynamic> map) {
    String? text(String key) {
      final value = (map[key] as String?)?.trim() ?? '';
      return value.isEmpty ? null : value;
    }

    String? link(String key) {
      final value = text(key);
      return value != null && value.startsWith('https://') ? value : null;
    }

    final known = kBazaarPartners.where((p) => p.id == map['slug']).firstOrNull;
    final inspection = (map['inspection_pct'] as num).toDouble();
    final service = (map['service_pct'] as num).toDouble();
    return BazaarPartner(
      id: map['id'] as String,
      name: text('name') ?? known?.name ?? 'Store',
      about: text('description') ?? '',
      headline:
          inspection >= service
              ? 'Up to ${shortNumber(inspection)}% off a car inspection'
              : 'Up to ${shortNumber(service)}% off a general service',
      bannerAsset: known?.bannerAsset ?? _defaultBanner,
      markAsset: known?.markAsset,
      logoAsset: known?.logoAsset,
      imageUrl: link('store_image'),
      url: link('website'),
      address: text('address'),
      phone: text('contact_number'),
      isOpen: map['is_active'] == true,
      maxEllars: (map['max_ellars'] as num).toDouble(),
      inspectionPct: inspection,
      servicePct: service,
      validDays: (map['valid_days'] as num).toInt(),
    );
  }

  static const _defaultBanner = 'assets/images/vehicles/creta23.webp';

  final String id;
  final String name;
  final String about;

  /// On the banner at the top of the Bazaar.
  final String headline;
  final String bannerAsset;

  /// Square symbol and full logo, both on white. Initials and the name are
  /// used without them.
  final String? markAsset;
  final String? logoAsset;

  /// A photo or logo from the database, used when there is no [markAsset].
  final String? imageUrl;
  final String? url;
  final String? address;
  final String? phone;

  /// Closed ones sell no coupons, but ones already bought still show.
  final bool isOpen;

  /// Spend this much for the full discount. Less gives a smaller one.
  final double maxEllars;
  final double inspectionPct;
  final double servicePct;
  final int validDays;

  /// The biggest discount on [service]. 0 if they don't offer it.
  double fullPct(PartnerService service) => switch (service) {
    PartnerService.inspection => inspectionPct,
    PartnerService.general => servicePct,
  };

  double inspectionFor(double ellars) => inspectionPct * ellars / maxEllars;
  double serviceFor(double ellars) => servicePct * ellars / maxEllars;
}

/// Used by practice mode, and until the database has stores.
const kBazaarPartners = [
  BazaarPartner(
    id: 'partner_service_geni',
    name: 'Service Geni',
    about: 'Car care in Chennai',
    headline: 'Up to 10% off a car inspection',
    bannerAsset: 'assets/images/vehicles/creta23.webp',
    markAsset: 'assets/images/partners/service_geni_mark.png',
    logoAsset: 'assets/images/partners/service_geni_logo.png',
    url: 'https://inspection.servicegeni.in',
    maxEllars: 14,
    inspectionPct: 10,
    servicePct: 5,
    validDays: 30,
  ),
];

/// Up to two decimals, without trailing zeros: 10, 2.5, 1.25.
String shortNumber(num value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
