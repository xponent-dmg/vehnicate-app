import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vehnway/Pages/bazaar/bazaar_partners.dart';
import 'package:vehnway/core/constants/app_config.dart';
import 'package:vehnway/services/supabase/supabase_core_service.dart';
import 'package:vehnway/utils/app_logger.dart';

class BazaarCoupon {
  const BazaarCoupon({
    required this.code,
    required this.partnerId,
    required this.ellars,
    required this.inspectionPct,
    required this.servicePct,
    required this.expiresAt,
    this.usedAt,
    this.usedFor,
    this.practice = false,
  });

  factory BazaarCoupon.fromMap(Map<String, dynamic> map) => BazaarCoupon(
    code: map['code'] as String,
    partnerId: map['store_id'] as String,
    ellars: (map['ellars'] as num).toDouble(),
    inspectionPct: (map['inspection_pct'] as num).toDouble(),
    servicePct: (map['service_pct'] as num).toDouble(),
    expiresAt: DateTime.parse(map['expires_at'] as String).toLocal(),
    usedAt:
        map['used_at'] == null
            ? null
            : DateTime.parse(map['used_at'] as String).toLocal(),
    usedFor: map['used_for'] as String?,
  );

  final String code;
  final String partnerId;
  final double ellars;
  final double inspectionPct;
  final double servicePct;
  final DateTime expiresAt;
  final DateTime? usedAt;

  /// `inspection` or `service`, once used.
  final String? usedFor;

  /// A pretend coupon from [PracticeBazaarService].
  final bool practice;

  bool get isUsed => usedAt != null;
  bool get isExpired => !isUsed && expiresAt.isBefore(DateTime.now());
  bool get isReady => !isUsed && !isExpired;

  /// Easier to read out: ABCD-EFGH.
  String get displayCode =>
      code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;
}

class BazaarException implements Exception {
  const BazaarException(this.message, {this.uncertain = false});
  final String message;

  /// The purchase may have gone through, so a retry must reuse its request id.
  final bool uncertain;

  @override
  String toString() => message;
}

/// Coupons bought with Liquid Ellars. See supabase/bazaar in the repo.
class BazaarService {
  final _core = SupabaseCoreService();

  static const _notOn =
      'Coupons are not switched on yet. No Ellars were spent.';

  /// Companies in the Bazaar, including closed ones.
  Future<List<BazaarPartner>> fetchPartners() async {
    try {
      final client = await _core.getAuthenticatedClient();
      final rows = await client.rpc('bazaar_stores') as List;
      return [
        for (final row in rows)
          BazaarPartner.fromStore(Map<String, dynamic>.from(row as Map)),
      ];
    } on PostgrestException catch (e) {
      // The function isn't there until the database script has been run.
      if (e.code == 'PGRST202') return kBazaarPartners;
      rethrow;
    }
  }

  /// The user's coupons, ones that still work first. At most [limit].
  Future<List<BazaarCoupon>> fetchCoupons({int limit = 1000}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const [];
    try {
      final client = await _core.getAuthenticatedClient();
      final rows = await client
          .from(AppConfig.tableBazaarCoupons)
          .select()
          .eq('user_id', user.uid)
          .order('used_at', ascending: false, nullsFirst: true)
          .order('expires_at', ascending: false)
          .limit(limit);
      return rows.map(BazaarCoupon.fromMap).toList();
    } on PostgrestException catch (e) {
      // The table isn't there until the database script has been run.
      if (e.code == 'PGRST205' || e.code == '42P01') return const [];
      rethrow;
    }
  }

  /// One coupon as it is now, to notice when staff mark it used.
  Future<BazaarCoupon?> fetchCoupon(String code) async {
    final client = await _core.getAuthenticatedClient();
    final row =
        await client
            .from(AppConfig.tableBazaarCoupons)
            .select()
            .eq('code', code)
            .maybeSingle();
    return row == null ? null : BazaarCoupon.fromMap(row);
  }

  /// Takes [ellars] from the wallet and returns the new coupon. Calling again
  /// with the same [requestId] returns the same coupon without charging twice.
  Future<BazaarCoupon> buyCoupon({
    required String requestId,
    required String partnerId,
    required double ellars,
  }) async {
    try {
      final client = await _core.getAuthenticatedClient();
      final row = await client.rpc(
        'buy_bazaar_coupon',
        params: {
          'p_request_id': requestId,
          'p_store_id': partnerId,
          'p_ellars': ellars,
        },
      );
      return BazaarCoupon.fromMap(Map<String, dynamic>.from(row as Map));
    } on PostgrestException catch (e, stack) {
      AppLogger.error('Coupon purchase refused: ${e.message}', e, stack);
      throw BazaarException(switch (e.message) {
        'INSUFFICIENT_ELLARS' => "You don't have enough Liquid Ellars.",
        'NOT_AUTHENTICATED' => 'Please sign in again to get a coupon.',
        'STORE_NOT_FOUND' => 'This store is not available right now.',
        _ when e.code == 'PGRST202' => _notOn,
        _ => "That didn't work. Please try again.",
      });
    } catch (e, stack) {
      AppLogger.error('Coupon purchase failed', e, stack);
      FirebaseCrashlytics.instance.recordError(
        e,
        stack,
        reason: 'Bazaar coupon purchase failed',
      );
      throw const BazaarException(
        "Couldn't confirm your coupon. Try again, you won't be charged twice.",
        uncertain: true,
      );
    }
  }
}
