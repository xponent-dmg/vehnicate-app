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
/// The same numbers are in the `bazaar_partners` database table, which has the
/// final say on what a coupon is worth.
class BazaarPartner {
  const BazaarPartner({
    required this.id,
    required this.name,
    required this.about,
    required this.headline,
    required this.bannerAsset,
    this.markAsset,
    this.logoAsset,
    required this.url,
    required this.maxEllars,
    required this.inspectionPct,
    required this.servicePct,
    required this.validDays,
  });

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
  final String url;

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

const kBazaarPartners = [
  BazaarPartner(
    id: 'partner_service_geni',
    name: 'Service Geni',
    about: 'Car care in Chennai',
    headline: 'Up to 10% off a car inspection',
    bannerAsset: 'assets/images/vehicles/creta23.png',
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
