import 'package:vehnway/Pages/crews/crew_page.dart';
import 'package:flutter/material.dart';
import 'package:vehnway/Pages/bazaar/bazaar_page.dart';
import 'package:vehnway/Pages/insights/insights_page.dart';
import 'package:vehnway/Pages/dashboard/widgets/drive_starter.dart';
import 'package:vehnway/Providers/imu_collection_controller.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/dashboard/dashboard.dart';
import 'package:vehnway/Pages/drive/drive_analyze_page.dart';
import 'package:vehnway/Pages/vehicle/garage.dart';
import 'package:vehnway/Pages/drive/imu_collector_screen.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/services/app_update_service.dart';
import 'package:vehnway/services/start_drive_widget.dart';
import 'package:vehnway/Widgets/gnav_bar.dart';
import 'package:vehnway/Widgets/header.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/Widgets/brand/brand.dart';

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int selectedIndex = 0;
  final GlobalKey<DriveAnalyzePageState> _driveAnalyzeKey =
      GlobalKey<DriveAnalyzePageState>();
  final GlobalKey<GaragePageState> _garageKey = GlobalKey<GaragePageState>();
  late final PageController _pageController;

  // True while a nav tap is animating the PageView, so the pages it passes
  // through on the way don't flash their titles in the header.
  bool _tabAnimating = false;

  Future<void> onTabChange(int index) async {
    setState(() => selectedIndex = index);
    _tabAnimating = true;
    await _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
    _tabAnimating = false;
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: selectedIndex);
    StartDriveWidget.requested.addListener(_onWidgetTap);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onWidgetTap());
    // A moment after opening, so it never covers the first screen's loading.
    Future.delayed(const Duration(seconds: 3), () {
      if (!mounted) return;
      // Never offer a restart in the middle of a trip.
      if (context.read<ImuCollectionController>().isCollecting) return;
      AppUpdateService.checkOnce(context);
    });
  }

  /// Home screen widget was tapped: open the running drive, or start one.
  Future<void> _onWidgetTap() async {
    if (!mounted || !StartDriveWidget.requested.value) return;
    StartDriveWidget.requested.value = false;

    // Never disturb a drive screen that's already open.
    if (ImuCollector.isOpen) return;
    Navigator.of(
      context,
    ).popUntil((route) => route == ModalRoute.of(context) || route.isFirst);
    if (context.read<ImuCollectionController>().isCollecting) {
      Navigator.pushNamed(context, '/imu', arguments: false);
      return;
    }

    // On a cold start the garage may still be loading.
    final vehicles = context.read<VehicleProvider>();
    for (var i = 0; i < 60 && vehicles.vehicleId == null; i++) {
      if (i > 15 && !vehicles.isLoading) break;
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (mounted) DriveStarter.start(context);
  }

  @override
  void dispose() {
    StartDriveWidget.requested.removeListener(_onWidgetTap);
    _pageController.dispose();
    super.dispose();
  }

  String _getPageName(int index) {
    switch (index) {
      case 0:
        return 'vehnWay';
      case 1:
        return 'analytics';
      case 2:
        return 'your garage';
      case 4:
        return 'crews';
      case 5:
        return 'bazaar';
      default:
        return 'vehnWay';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      backgroundColor: AppColors.darkBackground,
      body: BrandBackground(
        child: Column(
          children: [
            SafeArea(
              bottom: false,
              child: Header(
                pageName: _getPageName(selectedIndex),
                pageIndex: selectedIndex,
              ),
            ),
            Expanded(
              // The Builder gives us the context inside the Scaffold, where the
              // bottom padding includes the nav bar. Pages use it to keep their
              // last items clear of the bar.
              child: Builder(
                builder:
                    (context) => MediaQuery.removePadding(
                      context: context,
                      removeTop: true,
                      child: PageView(
                        controller: _pageController,
                        onPageChanged: (index) {
                          if (_tabAnimating) return;
                          setState(() => selectedIndex = index);
                        },
                        children: [
                          DashboardPage(),
                          DriveAnalyzePage(key: _driveAnalyzeKey),
                          GaragePage(key: _garageKey),
                          const InsightsPage(),
                          const CrewPage(embedded: true),
                          const BazaarPage(),
                        ],
                      ),
                    ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: GnavBar(
        selectedIndex: selectedIndex,
        onTabChange: onTabChange,
        action: _NavAction(
          index: selectedIndex,
          onFilter: () => _driveAnalyzeKey.currentState?.showFilterSheet(),
          onAddVehicle:
              () => _garageKey.currentState?.showAddVehicleOverlay(context),
        ),
      ),
    );
  }
}

/// Round gradient button beside the nav pill: start drive / filter / add.
class _NavAction extends StatelessWidget {
  const _NavAction({
    required this.index,
    required this.onFilter,
    required this.onAddVehicle,
  });
  final int index;
  final VoidCallback onFilter;
  final VoidCallback onAddVehicle;

  @override
  Widget build(BuildContext context) {
    final collecting = context.watch<ImuCollectionController>().isCollecting;
    final (IconData icon, VoidCallback onTap) = switch (index) {
      1 => (Icons.tune_rounded, onFilter),
      2 => (Icons.add_rounded, onAddVehicle),
      _ =>
        collecting
            ? (
              Icons.sensors_rounded,
              () => Navigator.pushNamed(context, '/imu', arguments: false),
            )
            : (Icons.play_arrow_rounded, () => DriveStarter.start(context)),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppGradients.cta,
        boxShadow: [
          BoxShadow(
            color: AppColors.brandTeal.withValues(alpha: 0.40),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 62,
            height: 62,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Icon(
                icon,
                key: ValueKey(icon),
                color: Colors.white,
                size: 30,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
