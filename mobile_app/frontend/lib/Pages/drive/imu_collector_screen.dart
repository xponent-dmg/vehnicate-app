// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:camera/camera.dart';
import 'package:vehnway/Providers/imu_collection_controller.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Widgets/car_avatar.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/services/camera_service_rgb.dart';
import 'package:vehnway/services/device_id_service.dart';
import 'package:location/location.dart' as loc;
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/utils/app_logger.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class ImuCollector extends StatefulWidget {
  const ImuCollector({super.key, this.useCamera = true});

  final bool useCamera;

  /// Whether a drive screen is currently on the navigation stack.
  static bool get isOpen => _open > 0;
  static int _open = 0;

  @override
  State<ImuCollector> createState() => _ImuCollectorState();
}

class _ImuCollectorState extends State<ImuCollector>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final CameraServiceRGB _cameraService = CameraServiceRGB();
  final DeviceIdService _deviceIdService = DeviceIdService();
  late final ImuCollectionController _trip;

  bool _isStarting = false;
  bool _wasCollecting = false;

  /// The slow glow around the ring while a trip records.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  /// Ticks the driving-time clock once a second.
  Timer? _clock;
  String _deviceId = 'pending...';

  bool get isCollecting => _trip.isCollecting;
  bool get isStopping => _trip.isStopping;

  @override
  void initState() {
    super.initState();
    ImuCollector._open++;
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations(
      widget.useCamera
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown],
    );
    _trip = context.read<ImuCollectionController>();
    _wasCollecting = _trip.isCollecting;
    _trip.addListener(_onTripChanged);
    _syncMotion();
    _initAll();

    // Listen to camera service stats updates
    _cameraService.onStatsUpdated = () {
      if (mounted) setState(() {});
    };
  }

  /// The trip can also end from the notification or by itself.
  void _onTripChanged() {
    if (!mounted) return;
    if (_wasCollecting && !_trip.isCollecting && widget.useCamera) {
      unawaited(
        _cameraService.stopStreaming().catchError((Object e, StackTrace st) {
          AppLogger.error('Failed to stop camera', e, st);
        }),
      );
      unawaited(WakelockPlus.disable());
    }
    _wasCollecting = _trip.isCollecting;
    _syncMotion();
    setState(() {});
  }

  /// Runs the glow and the clock only while a trip records.
  void _syncMotion() {
    if (isCollecting) {
      if (!_pulse.isAnimating) _pulse.repeat();
      _clock ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _pulse.stop();
      _pulse.value = 0;
      _clock?.cancel();
      _clock = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (widget.useCamera && isCollecting && !isStopping) {
        CustomSnackBar.showWarning(
          context,
          'Camera recording stopped because app was put in background.',
        );
        stopCollection();
      }
    }
  }

  Future<void> _initAll() async {
    try {
      AppLogger.info('Initializing ImuCollector components...');
      _deviceId = await _deviceIdService.getPersistentDeviceId();
      AppLogger.info('Persistent Device ID: $_deviceId');

      if (widget.useCamera) {
        await _initCamera();
      }
      await _initLocation();
      AppLogger.info(
        'ImuCollector initialized successfully with deviceId: $_deviceId',
      );
    } catch (e, st) {
      AppLogger.error('ImuCollector initialization failed', e, st);
      if (mounted)
        CustomSnackBar.showError(context, 'Initialization failed: $e');
    }
  }

  Future<void> _initCamera() async {
    try {
      await _cameraService.initialize();
      if (mounted) setState(() {}); // Rebuild to show preview
    } catch (e) {
      if (mounted)
        CustomSnackBar.showError(context, 'Camera initialization failed: $e');
    }
  }

  Future<void> _initLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('Location services are disabled');
      }

      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception('Location permissions are permanently denied');
      }
    } catch (e) {
      if (mounted)
        CustomSnackBar.showError(context, 'Location initialization failed: $e');
    }
  }

  Future<void> startCollection() async {
    if (isCollecting || _isStarting) return;
    setState(() => _isStarting = true);
    try {
      // Triggers the Google Play Services prompt when location is off.
      final location = loc.Location();
      if (!await location.serviceEnabled() &&
          !await location.requestService()) {
        if (mounted) {
          CustomSnackBar.showError(
            context,
            'Location services are required to start collection.',
          );
        }
        return;
      }
      if (!mounted) return;

      final vehicleId = context.read<VehicleProvider>().vehicleId;
      if (vehicleId == null) {
        CustomSnackBar.showError(
          context,
          'Error: No vehicle selected. Please go to Garage and select a vehicle.',
        );
        return;
      }

      if (widget.useCamera) await WakelockPlus.enable();
      await _trip.start(
        vehicleId: vehicleId.toString(),
        useCamera: widget.useCamera,
      );
      if (widget.useCamera && mounted && _trip.isCollecting) {
        await _cameraService.startStreaming(
          vehicleId: vehicleId.toString(),
          deviceId: _deviceId,
          sessionId: _trip.sessionId,
        );
      }
    } catch (e, st) {
      AppLogger.error('Failed to start collection', e, st);
      if (widget.useCamera && !_trip.isCollecting) {
        await WakelockPlus.disable();
      }
      if (mounted) {
        CustomSnackBar.showError(context, 'Failed to start collection: $e');
      }
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  Future<void> stopCollection() async {
    if (!isCollecting || isStopping) return;
    final saved = await _trip.stop();
    if (!mounted) return;
    if (saved) {
      CustomSnackBar.showSuccess(context, 'Trip saved');
    } else {
      CustomSnackBar.showWarning(
        context,
        "No connection. The trip's end time is kept and will be saved later.",
      );
    }
  }

  @override
  void dispose() {
    ImuCollector._open--;
    WidgetsBinding.instance.removeObserver(this);
    _trip.removeListener(_onTripChanged);
    _clock?.cancel();
    _pulse.dispose();
    if (widget.useCamera) WakelockPlus.disable();
    _cameraService.dispose();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: AppColors.darkBackground,
        body: BrandBackground(
          child: SafeArea(
            child: OrientationBuilder(
              builder: (context, orientation) {
                if (!widget.useCamera) return _buildImuOnlyLayout();
                return orientation == Orientation.landscape
                    ? _buildLandscapeLayout()
                    : _buildPortraitLayout();
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
      child: Row(
        children: [
          Material(
            color: AppColors.cardFill,
            shape: CircleBorder(side: BorderSide(color: AppColors.cardBorder)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.maybePop(context),
              child: Padding(
                padding: EdgeInsets.all(10),
                child: Icon(
                  Icons.arrow_back_rounded,
                  color: AppColors.text,
                  size: 22,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text('Drive', style: BrandText.display(size: 26))),
          _buildStatusIndicator(),
        ],
      ),
    );
  }

  Widget _buildImuOnlyLayout() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopBar(),
        const Spacer(),
        _buildHero(),
        const Spacer(),
        _buildHint(),
        _buildStatisticsCard(),
        _buildControlButtons(),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildPortraitLayout() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopBar(),
        Expanded(child: _buildCameraPreview()),
        _buildStatisticsCard(),
        _buildControlButtons(),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildLandscapeLayout() {
    return Row(
      children: [
        Expanded(flex: 3, child: _buildCameraPreview(isLandscape: true)),
        Expanded(
          flex: 2,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildTopBar(),
                _buildStatisticsCard(),
                _buildControlButtons(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// The ring in the middle: driving time while recording, "Ready" before.
  Widget _buildHero() {
    final vehicle = context.watch<VehicleProvider>().selectedVehicle;
    final plate = vehicle?.registration.trim() ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildRing(),
        const SizedBox(height: 6),
        Text(
          vehicle == null
              ? 'Pick a car in Garage'
              : CarAvatarStore.instance.nameFor(vehicle),
          style: BrandText.display(size: 26),
        ),
        if (plate.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            plate,
            style: TextStyle(
              fontSize: 13,
              letterSpacing: 1.2,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRing() {
    final started = _trip.startedAt;
    final elapsed =
        isCollecting && started != null
            ? DateTime.now().toUtc().difference(started)
            : Duration.zero;
    final vehicle = context.watch<VehicleProvider>().selectedVehicle;
    return Center(
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          final t = _pulse.value;
          return SizedBox(
            width: 290,
            height: 290,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (isCollecting)
                  Container(
                    width: 224 + 52 * t,
                    height: 224 + 52 * t,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.heroTeal.withValues(
                          alpha: 0.45 * (1 - t),
                        ),
                        width: 1.5,
                      ),
                    ),
                  ),
                Container(
                  width: 224,
                  height: 224,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.cardFill,
                    gradient:
                        isCollecting
                            ? RadialGradient(
                              colors: [
                                AppColors.brandTeal.withValues(alpha: 0.28),
                                AppColors.cardFill,
                              ],
                              radius: 0.9,
                            )
                            : null,
                    border: Border.all(
                      color:
                          isCollecting
                              ? AppColors.heroTeal.withValues(alpha: 0.7)
                              : AppColors.cardBorder,
                      width: 1.5,
                    ),
                    boxShadow: [
                      if (isCollecting)
                        BoxShadow(
                          color: AppColors.brandTeal.withValues(alpha: 0.35),
                          blurRadius: 60,
                        ),
                    ],
                  ),
                  child:
                      isCollecting
                          ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.sensors_rounded,
                                size: 24,
                                color: AppColors.heroTeal,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                _clockText(elapsed),
                                style: BrandText.metric(size: 50),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'driving time',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          )
                          : Padding(
                            padding: const EdgeInsets.all(26),
                            child:
                                vehicle == null
                                    ? Icon(
                                      Icons.directions_car_filled_rounded,
                                      size: 56,
                                      color: AppColors.textMuted,
                                    )
                                    : CarAvatar(vehicle: vehicle),
                          ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static String _clockText(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  /// One quiet line of advice above the numbers.
  Widget _buildHint() {
    final text =
        isCollecting
            ? 'You can lock your phone. The trip keeps recording.'
            : 'Put your phone in a holder, then start.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
      ),
    );
  }

  Widget _previewFrame(Widget child) => Container(
    margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
    decoration: BoxDecoration(
      color: AppColors.cardFill,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: AppColors.cardBorder),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );

  Widget _buildCameraPreview({bool isLandscape = false}) {
    if (_cameraService.isReady && _cameraService.controller != null) {
      final aspectRatio =
          isLandscape
              ? _cameraService.controller!.value.aspectRatio
              : 1 / _cameraService.controller!.value.aspectRatio;
      return _previewFrame(
        Center(
          child: AspectRatio(
            aspectRatio: aspectRatio,
            child: CameraPreview(_cameraService.controller!),
          ),
        ),
      );
    }
    return _previewFrame(
      Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              widget.useCamera
                  ? Icons.videocam_outlined
                  : Icons.videocam_off_outlined,
              size: 40,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 8),
            Text(
              widget.useCamera ? 'Starting camera…' : 'Camera off',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatisticsCard() {
    final speed = _trip.speedKmh;
    final km = _trip.distanceKm;
    final pending = _cameraService.pendingFramesCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Row(
        children: [
          _buildStatCard(
            Icons.speed_rounded,
            'Speed',
            isCollecting && speed != null ? speed.round().toString() : '–',
            'km/h',
          ),
          const SizedBox(width: 10),
          _buildStatCard(
            Icons.route_rounded,
            'Distance',
            isCollecting ? km.toStringAsFixed(km < 10 ? 2 : 1) : '–',
            'km',
          ),
          const SizedBox(width: 10),
          widget.useCamera
              ? _buildStatCard(
                Icons.photo_camera_outlined,
                'Images',
                _compact(_cameraService.uploadedCount),
                pending > 0 ? '$pending left' : 'sent',
              )
              : _buildStatCard(
                Icons.sensors_rounded,
                'Readings',
                isCollecting ? _compact(_trip.uploadedCount) : '–',
                'saved',
              ),
        ],
      ),
    );
  }

  static String _compact(int n) =>
      n >= 1000 ? '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}k' : '$n';

  Widget _buildControlButtons() {
    final canUpload = _cameraService.pendingFramesCount > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: BrandButton(
              label:
                  isStopping
                      ? 'Stopping…'
                      : (isCollecting ? 'Stop drive' : 'Start drive'),
              icon:
                  isCollecting ? Icons.stop_rounded : Icons.play_arrow_rounded,
              loading: isStopping || _isStarting,
              secondary: isCollecting,
              onPressed:
                  (isCollecting && !isStopping)
                      ? stopCollection
                      : (!isCollecting ? startCollection : null),
            ),
          ),
          if (widget.useCamera) ...[
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: BrandButton(
                label: 'Upload',
                icon: Icons.cloud_upload_outlined,
                secondary: true,
                onPressed:
                    canUpload
                        ? () async {
                          await _cameraService.uploadBatch();
                          if (mounted) {
                            CustomSnackBar.showSuccess(
                              context,
                              'Upload started',
                            );
                          }
                        }
                        : null,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatusIndicator() {
    final color = isCollecting ? AppColors.liveGreen : AppColors.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.cardFill,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow:
                  isCollecting
                      ? [BoxShadow(color: color, blurRadius: 8)]
                      : null,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            isCollecting ? 'Recording' : 'Stopped',
            style: TextStyle(color: AppColors.textBody, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    IconData icon,
    String title,
    String value,
    String unit,
  ) {
    return Expanded(
      child: GlassCard(
        radius: 20,
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: AppColors.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(value, style: BrandText.metric(size: 28)),
                  const SizedBox(width: 4),
                  Text(
                    unit,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
