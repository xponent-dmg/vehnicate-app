/// A partner whose discounts can be bought with Liquid Ellars.
///
/// The same numbers are in the `bazaar_partners` database table, which has the
/// final say on what a coupon is worth.
class BazaarPartner {
  const BazaarPartner({
    required this.id,
    required this.name,
    required this.about,
    required this.url,
    required this.maxEllars,
    required this.inspectionPct,
    required this.servicePct,
  });

  final String id;
  final String name;
  final String about;
  final String url;

  /// Spend this much for the full discount. Less gives a smaller one.
  final double maxEllars;
  final double inspectionPct;
  final double servicePct;

  double inspectionFor(double ellars) => inspectionPct * ellars / maxEllars;
  double serviceFor(double ellars) => servicePct * ellars / maxEllars;
}

const kBazaarPartners = [
  BazaarPartner(
    id: 'partner_service_geni',
    name: 'Service Geni',
    about: 'Car inspections and servicing in Chennai',
    url: 'https://inspection.servicegeni.in',
    maxEllars: 14,
    inspectionPct: 10,
    servicePct: 5,
  ),
];

/// Up to two decimals, without trailing zeros: 10, 2.5, 1.25.
String shortNumber(num value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
