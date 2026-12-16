import 'dart:math';

import 'package:vehnway/Pages/bazaar/bazaar_partners.dart';
import 'package:vehnway/services/supabase/bazaar_service.dart';

/// Pretend coupons for trying the Bazaar out in test builds. They live in
/// memory until practice mode is switched or the app closes: no database, and no real Ellars.
class PracticeBazaarService implements BazaarService {
  final _coupons = <BazaarCoupon>[];
  double spent = 0;

  /// Pretend Ellars, so practice also works signed out or with an empty wallet.
  double get balance => 100 - spent;

  @override
  Future<List<BazaarPartner>> fetchPartners() async => kBazaarPartners;

  @override
  Future<List<BazaarCoupon>> fetchCoupons({int limit = 1000}) async =>
      [
        ..._coupons.where((c) => c.isReady),
        ..._coupons.where((c) => !c.isReady),
      ].take(limit).toList();

  @override
  Future<BazaarCoupon?> fetchCoupon(String code) async =>
      _coupons.where((c) => c.code == code).firstOrNull;

  @override
  Future<BazaarCoupon> buyCoupon({
    required String requestId,
    required String partnerId,
    required double ellars,
  }) async {
    await Future.delayed(const Duration(milliseconds: 700));
    final partner = kBazaarPartners.firstWhere((p) => p.id == partnerId);
    final coupon = BazaarCoupon(
      // Real codes never contain the letter O, so this can't match one.
      code: 'DEMO${1000 + Random().nextInt(9000)}',
      partnerId: partnerId,
      ellars: ellars,
      inspectionPct: partner.inspectionFor(ellars),
      servicePct: partner.serviceFor(ellars),
      expiresAt: DateTime.now().add(Duration(days: partner.validDays)),
      practice: true,
    );
    _coupons.insert(0, coupon);
    spent += ellars;
    return coupon;
  }

  /// What Service Geni's staff would do in their sheet.
  BazaarCoupon redeem(BazaarCoupon c, String usedFor) {
    final used = BazaarCoupon(
      code: c.code,
      partnerId: c.partnerId,
      ellars: c.ellars,
      inspectionPct: c.inspectionPct,
      servicePct: c.servicePct,
      expiresAt: c.expiresAt,
      usedAt: DateTime.now(),
      usedFor: usedFor,
      practice: true,
    );
    _coupons[_coupons.indexWhere((x) => x.code == c.code)] = used;
    return used;
  }
}
