import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/vehicle/garage.dart';
import 'package:vehnway/Providers/imu_collection_controller.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Widgets/car_avatar.dart';
import 'package:vehnway/Widgets/gnav_bar.dart';
import 'package:vehnway/home.dart';
import 'package:vehnway/models/drive_model.dart';
import 'package:vehnway/models/user_model.dart';
import 'package:vehnway/models/vehicle_model.dart';

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  @override
  bool get isLoading => false;
  @override
  List<Vehicle> get vehicles => [
    for (var i = 1; i <= 8; i++)
      Vehicle(id: i, model: 'Car $i', registration: 'TN01AB100$i'),
  ];
  @override
  Vehicle? get selectedVehicle => vehicles.first;
  @override
  List<Drive> get drives => [];
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => null;
  @override
  bool get isLoading => false;
  @override
  String get displayName => 'Test';
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Trip extends ChangeNotifier implements ImuCollectionController {
  @override
  bool get isCollecting => false;
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  testWidgets('the last item on a tab can scroll clear of the nav bar', (
    t,
  ) async {
    t.view.physicalSize = const Size(480, 832);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(t.view.reset);
    // The test font is far wider than the real one.
    t.platformDispatcher.textScaleFactorTestValue = 0.4;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);

    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<VehicleProvider>(create: (_) => _Vehicles()),
          ChangeNotifierProvider<UserProvider>(create: (_) => _User()),
          ChangeNotifierProvider<ImuCollectionController>(
            create: (_) => _Trip(),
          ),
        ],
        child: const MaterialApp(home: Home()),
      ),
    );
    final bar = t.getRect(find.byType(GnavBar));

    // What every tab, including Insights and Bazaar, adds below its content.
    final pages = t.element(find.byType(PageView).first);
    expect(MediaQuery.paddingOf(pages).bottom, 832 - bar.top);

    t.widget<PageView>(find.byType(PageView).first).controller!.jumpToPage(2);
    await t.pump(const Duration(seconds: 1));
    await t.drag(find.byType(GaragePage), const Offset(0, -3000));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    final lastCard = t.getRect(find.byType(CarAvatar).last);
    expect(find.text('Car 8'), findsOneWidget);
    expect(lastCard.bottom, lessThan(bar.top));
  });
}
