import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vehnway/Pages/bazaar/models/bazaar_offer.dart';
import 'package:vehnway/core/constants/app_config.dart';
import 'package:vehnway/services/supabase/supabase_core_service.dart';
import 'package:vehnway/utils/app_logger.dart';

class BazaarPurchaseResult {
  final String status;
  final int? ledgerId;
  final double? buyerLiquidEllar;
  final String offerId;

  const BazaarPurchaseResult({
    required this.status,
    required this.offerId,
    this.ledgerId,
    this.buyerLiquidEllar,
  });

  bool get alreadyPurchased => status == 'already_purchased';
}

class BazaarPurchaseException implements Exception {
  final String message;
  const BazaarPurchaseException(this.message);

  @override
  String toString() => message;
}

class BazaarService {
  static final BazaarService _instance = BazaarService._internal();
  factory BazaarService() => _instance;
  BazaarService._internal();

  final _core = SupabaseCoreService();

  static const String bazaarTransactionType = 'bazaar_purchase';
  static const String commentPrefix = 'bazaar:';

  /// Extracts the offer ID from a ledger comment formatted as
  /// `bazaar:<offer_id>` or `bazaar:<offer_id> | <title>`.
  static String? parseOfferIdFromComment(String? comment) {
    if (comment == null || !comment.startsWith(commentPrefix)) {
      return null;
    }
    final rest = comment.substring(commentPrefix.length);
    final separatorIndex = rest.indexOf(' | ');
    final offerId =
        (separatorIndex == -1 ? rest : rest.substring(0, separatorIndex))
            .trim();
    return offerId.isEmpty ? null : offerId;
  }

  /// Fetches the set of offer IDs the current user has already purchased
  /// from `public.ledger`.
  Future<Set<String>> fetchPurchasedOfferIds() async {
    final firebaseUser = FirebaseAuth.instance.currentUser;
    if (firebaseUser == null) return <String>{};

    try {
      final client = await _core.getAuthenticatedClient();
      final response = await client
          .from(AppConfig.tableLedger)
          .select('comment')
          .eq('sender_id', firebaseUser.uid)
          .eq('type', bazaarTransactionType);

      final ids = <String>{};
      for (final row in response as List) {
        final comment = (row as Map<String, dynamic>)['comment'] as String?;
        final offerId = parseOfferIdFromComment(comment);
        if (offerId != null) {
          ids.add(offerId);
        }
      }
      return ids;
    } catch (e, stack) {
      AppLogger.warning('Failed to load purchased bazaar offers', e, stack);
      return <String>{};
    }
  }

  /// Atomically purchases [offer] via `purchase_bazaar_offer` RPC:
  /// withdraws [offer.priceEllar] Liquid Ellars from the signed-in user,
  /// deposits them to [offer.partnerUid], and records the transfer in `ledger`.
  Future<BazaarPurchaseResult> purchaseOffer(BazaarOffer offer) async {
    try {
      final client = await _core.getAuthenticatedClient();
      final response = await client.rpc(
        'purchase_bazaar_offer',
        params: {
          'p_offer_id': offer.id,
          'p_partner_uid': offer.partnerUid,
          'p_amount': offer.priceEllar,
          'p_offer_title': '${offer.partnerName} - ${offer.tagline}',
        },
      );

      final map = Map<String, dynamic>.from(response as Map);
      return BazaarPurchaseResult(
        status: (map['status'] ?? 'purchased') as String,
        offerId: (map['offer_id'] ?? offer.id) as String,
        ledgerId: (map['ledger_id'] as num?)?.toInt(),
        buyerLiquidEllar: (map['buyer_liquid_ellar'] as num?)?.toDouble(),
      );
    } on PostgrestException catch (e, stack) {
      AppLogger.error('Bazaar purchase RPC failed: ${e.message}', e, stack);
      throw BazaarPurchaseException(_friendlyError(e.message));
    } catch (e, stack) {
      AppLogger.error('Unexpected bazaar purchase failure', e, stack);
      FirebaseCrashlytics.instance.recordError(
        e,
        stack,
        reason: 'Bazaar offer purchase failed',
      );
      throw const BazaarPurchaseException(
        'Could not complete purchase. Please try again.',
      );
    }
  }

  /// Debug-only helper (for test DB): refunds an active offer purchase,
  /// restores Liquid Ellars to the user's account, and allows re-purchasing.
  Future<BazaarPurchaseResult> debugRefundOffer(BazaarOffer offer) async {
    const environment = String.fromEnvironment(
      'ENVIRONMENT',
      defaultValue: 'prod',
    );
    if (environment != 'test') {
      throw const BazaarPurchaseException(
        'Debug refund is only available in the test environment.',
      );
    }

    try {
      final client = await _core.getAuthenticatedClient();
      final response = await client.rpc(
        'debug_refund_bazaar_offer',
        params: {
          'p_offer_id': offer.id,
          'p_partner_uid': offer.partnerUid,
        },
      );

      final map = Map<String, dynamic>.from(response as Map);
      return BazaarPurchaseResult(
        status: (map['status'] ?? 'refunded') as String,
        offerId: (map['offer_id'] ?? offer.id) as String,
        ledgerId: (map['ledger_id'] as num?)?.toInt(),
        buyerLiquidEllar: (map['buyer_liquid_ellar'] as num?)?.toDouble(),
      );
    } on PostgrestException catch (e, stack) {
      AppLogger.error('Debug refund RPC failed: ${e.message}', e, stack);
      throw BazaarPurchaseException(_friendlyError(e.message));
    } catch (e, stack) {
      AppLogger.error('Unexpected debug refund failure', e, stack);
      throw const BazaarPurchaseException(
        'Could not process debug refund. Please try again.',
      );
    }
  }

  static String _friendlyError(String raw) {
    if (raw.contains('INSUFFICIENT_ELLARS:')) {
      final detail = raw.split('INSUFFICIENT_ELLARS:').last.trim();
      return detail.isNotEmpty
          ? detail
          : 'You do not have enough Liquid Ellars for this offer.';
    }
    if (raw.contains('NO_ACTIVE_PURCHASE:')) {
      return 'No active purchase found to refund for this offer.';
    }
    if (raw.contains('NOT_AUTHENTICATED:')) {
      return 'Please sign in again to purchase offers.';
    }
    if (raw.contains('PARTNER_NOT_FOUND:')) {
      return 'Partner account is currently unavailable.';
    }
    if (raw.contains('BUYER_NOT_FOUND:')) {
      return 'User wallet not found. Please refresh your profile.';
    }
    return 'Purchase failed. Please try again.';
  }
}
