import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/bazaar/bazaar_cards.dart';
import 'package:vehnway/Pages/bazaar/bazaar_lists.dart';
import 'package:vehnway/Pages/bazaar/bazaar_page.dart';
import 'package:vehnway/Pages/bazaar/bazaar_partners.dart';
import 'package:vehnway/Pages/bazaar/coupon_page.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/models/user_model.dart';
import 'package:vehnway/Pages/bazaar/coupon_ticket.dart';
import 'package:vehnway/services/practice_bazaar_service.dart';
import 'package:vehnway/services/supabase/bazaar_service.dart';

class _User extends ChangeNotifier implements UserProvider {
  _User(this.ellars);
  final double ellars;
  @override
  AppUser? get currentUser =>
      AppUser.fromMap({'firebaseuid': 'x', 'liquid_ellar': ellars});
  @override
  Future<void> refresh() async {}
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Service implements BazaarService {
  final requests = <(String, double)>[];
  bool failOnce = false;
  @override
  Future<List<BazaarCoupon>> fetchCoupons({int limit = 1000}) async => coupons;
  List<BazaarCoupon> coupons = [];
  List<BazaarPartner> partners = kBazaarPartners;
  @override
  Future<List<BazaarPartner>> fetchPartners() async => partners;
  BazaarCoupon? live;
  @override
  Future<BazaarCoupon?> fetchCoupon(String code) async => live;
  @override
  Future<BazaarCoupon> buyCoupon({
    required String requestId,
    required String partnerId,
    required double ellars,
  }) async {
    requests.add((requestId, ellars));
    if (failOnce) {
      failOnce = false;
      throw const BazaarException('Unclear', uncertain: true);
    }
    return BazaarCoupon(
      code: 'ABCD2345',
      partnerId: partnerId,
      ellars: ellars,
      inspectionPct: 10,
      servicePct: 5,
      expiresAt: DateTime.now().add(const Duration(days: 30)),
    );
  }
}

Future<void> _pump(WidgetTester t, double ellars, BazaarService service) async {
  t.view.physicalSize = const Size(480, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  // The test font is far wider than the real one.
  t.platformDispatcher.textScaleFactorTestValue = 0.5;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(
    ChangeNotifierProvider<UserProvider>(
      create: (_) => _User(ellars),
      child: MaterialApp(home: Scaffold(body: BazaarPage(service: service))),
    ),
  );
  await t.pump();
}

Future<void> _openPartner(WidgetTester t) async {
  await t.tap(find.text('Service Geni').last);
  await _settle(t);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _buy(WidgetTester t) async {
  await t.tap(find.text('Get coupon'));
  await _settle(t);
  await t.tap(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Get coupon'),
    ),
  );
  await _settle(t);
}

void main() {
  test('discounts follow the agreed scale', () {
    final p = kBazaarPartners.first;
    expect([p.inspectionFor(14), p.serviceFor(14)], [10, 5]);
    expect([p.inspectionFor(7), p.serviceFor(7)], [5, 2.5]);
    expect([p.inspectionFor(3.5), p.serviceFor(3.5)], [2.5, 1.25]);
    expect([10, 2.5, 1.25, 7.142857, 0.5].map(shortNumber), [
      '10',
      '2.5',
      '1.25',
      '7.14',
      '0.5',
    ]);
  });

  testWidgets('starts at the most the wallet can buy', (t) async {
    await _pump(t, 7.3, _Service());
    await _openPartner(t);
    expect(find.text('7 of 14'), findsOneWidget);
    expect(find.text('5%'), findsOneWidget);
    expect(find.text('2.5%'), findsOneWidget);
  });

  testWidgets('sliding past the balance says how much more to earn', (t) async {
    await _pump(t, 7, _Service());
    await _openPartner(t);
    await t.drag(find.byType(Slider), const Offset(500, 0));
    await t.pump();
    expect(find.text('14 of 14'), findsOneWidget);
    expect(find.text('Earn 7 more to get this'), findsOneWidget);
    expect(find.text('Get coupon'), findsNothing);
  });

  testWidgets('lists companies, and a service narrows what they show', (
    t,
  ) async {
    await _pump(t, 20, _Service());
    expect(find.byType(Slider), findsNothing);
    expect(find.text('Up to 10% off'), findsOneWidget);
    expect(find.text('Up to 5% off'), findsOneWidget);
    await t.tap(find.text('General service').first);
    await _settle(t);
    expect(find.text('Up to 10% off'), findsNothing);
    expect(find.text('Up to 5% off'), findsOneWidget);
  });

  testWidgets('an empty wallet cannot buy', (t) async {
    await _pump(t, 0, _Service());
    await _openPartner(t);
    expect(find.text('Earn 1 more to get this'), findsOneWidget);
  });

  testWidgets('buying opens the coupon', (t) async {
    final service = _Service();
    await _pump(t, 775, service);
    await _openPartner(t);
    await _buy(t);
    expect(service.requests.single.$2, 14);
    expect(find.byType(CouponPage), findsOneWidget);
    expect(find.text('ABCD-2345'), findsOneWidget);
  });

  testWidgets('retrying after an unclear failure reuses the request', (
    t,
  ) async {
    final service = _Service()..failOnce = true;
    await _pump(t, 20, service);
    await _openPartner(t);
    await _buy(t);
    expect(find.byType(CouponPage), findsNothing);
    await t.pump(const Duration(seconds: 6));
    // Leaving the page and coming back must not lose track of it.
    await t.tap(find.byTooltip('Back'));
    await _settle(t);
    await _openPartner(t);
    await _buy(t);
    expect(service.requests, hasLength(2));
    expect(service.requests[0], service.requests[1]);
  });

  testWidgets('the ticket tears by itself once staff use the coupon', (
    t,
  ) async {
    final service = _Service();
    await _pump(t, 20, service);
    await _openPartner(t);
    await _buy(t);
    await t.pump(const Duration(seconds: 5));
    expect(find.byType(RedeemedStamp), findsNothing);

    service.live = BazaarCoupon(
      code: 'ABCD2345',
      partnerId: 'partner_service_geni',
      ellars: 14,
      inspectionPct: 10,
      servicePct: 5,
      expiresAt: DateTime.now().add(const Duration(days: 30)),
      usedAt: DateTime.now(),
      usedFor: 'service',
    );
    await t.pump(const Duration(seconds: 4));
    for (var i = 0; i < 3; i++) {
      await _settle(t);
    }
    expect(find.text('REDEEMED'), findsOneWidget);
    expect(find.text('5% off\nyour general service'), findsOneWidget);
    expect(find.text('Copy code'), findsNothing);
    expect(t.widget<CouponTicket>(find.byType(CouponTicket)).tear, 1);
  });

  testWidgets('practice buys and redeems without the real service', (t) async {
    final service = PracticeBazaarService();
    await _pump(t, 0, service);
    await _openPartner(t);
    await _buy(t);
    await _settle(t);
    expect(find.text('Practice'), findsOneWidget);
    expect(service.spent, 14);
    await t.tap(find.text('Vehicle inspection'));
    for (var i = 0; i < 3; i++) {
      await _settle(t);
    }
    expect(find.text('REDEEMED'), findsOneWidget);

    // Back in the list it's marked used.
    await t.tap(find.byTooltip('Back'));
    await _settle(t);
    expect(find.textContaining('Used on'), findsOneWidget);
  });

  testWidgets('the Bazaar shows three coupons, View all shows the rest', (
    t,
  ) async {
    final service = PracticeBazaarService();
    final buying = [
      for (var i = 0; i < 5; i++)
        service.buyCoupon(
          requestId: '$i',
          partnerId: 'partner_service_geni',
          ellars: 2,
        ),
    ];
    await t.pump(const Duration(seconds: 1));
    final first = (await Future.wait(buying)).first;
    service.redeem(first, 'service');
    await _pump(t, 20, service);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await _settle(t);
    expect(find.byType(CouponRow), findsNWidgets(3));
    // Ones that still work come first.
    expect(find.textContaining('Used on'), findsNothing);

    await t.tap(find.text('View all').last);
    await _settle(t);
    expect(find.byType(CouponRow), findsNWidgets(5));
    expect(find.textContaining('Used on'), findsOneWidget);
  });

  testWidgets('View all companies opens a company', (t) async {
    await _pump(t, 20, _Service());
    await t.tap(find.text('View all').first);
    await _settle(t);
    expect(find.byType(AllCompaniesPage), findsOneWidget);
    await _openPartner(t);
    expect(find.byType(Slider), findsOneWidget);
  });

  testWidgets('stores come from the database, closed ones only for coupons', (
    t,
  ) async {
    Map<String, dynamic> row(String id, String slug, bool open) => {
      'id': id,
      'slug': slug,
      'name': 'Shop $id',
      'description': null,
      'address': '1 Main Road',
      'contact_number': null,
      'store_image': 'http://not-secure/x.png',
      'website': null,
      'is_active': open,
      'max_ellars': 20,
      'inspection_pct': 0,
      'service_pct': 12.5,
      'valid_days': 30,
    };
    final service =
        _Service()
          ..partners = [
            BazaarPartner.fromStore(row('a', 'partner_service_geni', true)),
            BazaarPartner.fromStore(row('b', 'new_one', false)),
          ]
          ..coupons = [
            BazaarCoupon.fromMap({
              'code': 'ABCD2345',
              'store_id': 'b',
              'ellars': 20,
              'inspection_pct': 0,
              'service_pct': 12.5,
              'expires_at': '2099-01-01T00:00:00Z',
            }),
          ];
    expect(service.partners.first.logoAsset, isNotNull);
    expect(service.partners.last.logoAsset, isNull);
    expect(service.partners.last.imageUrl, isNull);
    await _pump(t, 20, service);
    expect(find.byType(PartnerCard), findsOneWidget);
    expect(find.byIcon(Icons.language_rounded), findsNothing);
    expect(find.text('Up to 12.5% off a general service'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CouponRow),
        matching: find.text('Shop b'),
      ),
      findsOneWidget,
    );
    await t.tap(find.byType(PartnerCard));
    await _settle(t);
    expect(find.text('1 Main Road'), findsOneWidget);
    expect(find.textContaining('website'), findsNothing);
  });

  testWidgets('a store with a website shows it', (t) async {
    await _pump(t, 20, _Service());
    expect(find.text('inspection.servicegeni.in'), findsOneWidget);
    expect(find.byTooltip('Open Service Geni website'), findsOneWidget);
  });

  testWidgets('a Bazaar with no stores says so', (t) async {
    await _pump(t, 20, _Service()..partners = []);
    expect(find.text('No companies in the Bazaar right now.'), findsOneWidget);
  });
}
