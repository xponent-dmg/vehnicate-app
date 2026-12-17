import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vehnway/Pages/bazaar/data/bazaar_offers.dart';
import 'package:vehnway/Pages/bazaar/models/bazaar_offer.dart';
import 'package:vehnway/Pages/bazaar/widgets/offer_card.dart';
import 'package:vehnway/services/supabase/bazaar_service.dart';

void main() {
  const testOffer = BazaarOffer(
    id: 'service_geni_inspection',
    partnerUid: 'partner_service_geni',
    partnerName: 'Service Geni',
    tagline: '10% off on vehicle inspection',
    description: '10% discount on vehicle inspection in Chennai.',
    category: 'Vehicle Health',
    redeemUrl: 'https://inspection.servicegeni.in',
    previewUrl: 'https://inspection.servicegeni.in',
    priceEllar: 10,
    accentColorValue: 0xFF1A73E8,
  );

  group('BazaarService ledger comment parsing', () {
    test('parses offer id from tagged ledger comment', () {
      expect(
        BazaarService.parseOfferIdFromComment(
          'bazaar:service_geni_inspection | Service Geni - 10% off',
        ),
        'service_geni_inspection',
      );
      expect(
        BazaarService.parseOfferIdFromComment('bazaar:service_geni_inspection'),
        'service_geni_inspection',
      );
    });

    test('returns null for non-bazaar or empty comments', () {
      expect(BazaarService.parseOfferIdFromComment(null), isNull);
      expect(
        BazaarService.parseOfferIdFromComment('Discovery reward (frozen)'),
        isNull,
      );
      expect(BazaarService.parseOfferIdFromComment('bazaar:   '), isNull);
    });

    test('Service Geni offer is configured with partner UID and 10 ellars', () {
      expect(kBazaarOffers, isNotEmpty);
      final serviceGeni = kBazaarOffers.first;
      expect(serviceGeni.partnerName, 'Service Geni');
      expect(serviceGeni.partnerUid, 'partner_service_geni');
      expect(serviceGeni.priceEllar, 10);
      expect(serviceGeni.redeemUrl, 'https://inspection.servicegeni.in');
      expect(serviceGeni.partnerPageUrl, 'https://inspection.servicegeni.in');
    });
  });

  group('OfferCard widget states', () {
    testWidgets(
      'shows preview link and shortfall beside disabled Buy button when user lacks ellars',
      (tester) async {
        var bought = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: OfferCard(
                  offer: testOffer,
                  userLiquidEllar: 4,
                  isPurchased: false,
                  onBuy: () => bought = true,
                ),
              ),
            ),
          ),
        );

        expect(find.text('View partner page & offers'), findsOneWidget);
        expect(find.text('Buy (10 Ellars)'), findsOneWidget);
        expect(find.text('Need 6 more'), findsOneWidget);
        expect(find.text('Redeem Discount'), findsNothing);

        // Tapping disabled button should not fire onBuy
        await tester.tap(find.text('Buy (10 Ellars)'));
        await tester.pump();
        expect(bought, isFalse);
      },
    );

    testWidgets(
      'enables Buy button, shows preview link, and hides shortfall when user has enough ellars',
      (tester) async {
        var bought = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: OfferCard(
                  offer: testOffer,
                  userLiquidEllar: 10,
                  isPurchased: false,
                  onBuy: () => bought = true,
                ),
              ),
            ),
          ),
        );

        expect(find.text('View partner page & offers'), findsOneWidget);
        expect(find.text('Buy (10 Ellars)'), findsOneWidget);
        expect(find.textContaining('Need '), findsNothing);
        expect(find.text('Redeem Discount'), findsNothing);

        await tester.tap(find.text('Buy (10 Ellars)'));
        await tester.pump();
        expect(bought, isTrue);
      },
    );

    testWidgets(
      'shows Unlocked badge, Redeem Discount button, and supports hold-to-refund in test mode',
      (tester) async {
        var refunded = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: OfferCard(
                  offer: testOffer,
                  userLiquidEllar: 0,
                  isPurchased: true,
                  onDebugRefund: () => refunded = true,
                ),
              ),
            ),
          ),
        );

        expect(find.text('Unlocked'), findsOneWidget);
        expect(find.text('Redeem Discount'), findsOneWidget);
        expect(
          find.text(
            'Test mode: Hold Redeem Discount to refund 10 ellars & re-buy.',
          ),
          findsOneWidget,
        );
        expect(find.text('View partner page & offers'), findsNothing);
        expect(find.text('Buy (10 Ellars)'), findsNothing);

        await tester.longPress(find.text('Redeem Discount'));
        await tester.pump();
        expect(refunded, isTrue);
      },
    );
  });
}
