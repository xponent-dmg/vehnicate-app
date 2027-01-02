// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:camera/camera.dart';
import 'package:vehnway/Providers/imu_collection_controller.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Widgets/car_avatar.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/Widgets/drive_vehicle_marker.dart';
import 'package:vehnway/config/config.dart';
import 'package:vehnway/services/camera_service_rgb.dart';
import 'package:vehnway/services/device_id_service.dart';
import 'package:vehnway/services/hazard_speech_service.dart';
import 'package:vehnway/services/proximity_alert_service.dart';
import 'package:vehnway/services/sensor_service.dart';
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
  final SensorService _sensorService = SensorService();
  final ProximityAlertService _proximityAlertService = ProximityAlertService();
  final HazardSpeechService _hazardSpeechService = HazardSpeechService();
  late final ImuCollectionController _trip;

  StreamSubscription<HazardAlert>? _hazardAlertSubscription;
  StreamSubscription<dynamic>? _gpsMapSubscription;
  Timer? _hazardBannerTimer;
  HazardAlert? _activeHazardAlert;
  int _proximitySessionToken = 0;

  // Google Maps-style driving UI state (used when !widget.useCamera)
  final MapController _mapController = MapController();
  LatLng _driverLocation = const LatLng(
    Config.defaultLatitude,
    Config.defaultLongitude,
  );
  double _driverBearing = 0.0;
  double _driverSpeedMps = 0.0;
  bool _followDriver = true;
  bool _mapReady = false;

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
    if (_trip.isCollecting) {
      unawaited(_startProximityMonitoring());
    }

    // Listen to camera service stats updates
    _cameraService.onStatsUpdated = () {
      if (mounted) setState(() {});
    };
  }

  /// The trip can also end from the notification or by itself.
  void _onTripChanged() {
    if (!mounted) return;
    if (!_wasCollecting && _trip.isCollecting) {
      unawaited(_startProximityMonitoring());
    } else if (_wasCollecting && !_trip.isCollecting) {
      unawaited(_stopProximityMonitoring());
      if (widget.useCamera) {
        unawaited(
          _cameraService.stopStreaming().catchError((Object e, StackTrace st) {
            AppLogger.error('Failed to stop camera', e, st);
          }),
        );
        unawaited(WakelockPlus.disable());
      }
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

      if (!widget.useCamera) {
        final pos =
            await Geolocator.getLastKnownPosition() ??
            await Geolocator.getCurrentPosition(
              desiredAccuracy: LocationAccuracy.high,
            );
        if (mounted) {
          setState(() {
            _driverLocation = LatLng(pos.latitude, pos.longitude);
            _driverBearing = pos.heading;
            _driverSpeedMps = pos.speed < 0 ? 0.0 : pos.speed;
          });
          if (_mapReady && _followDriver) {
            _mapController.move(_driverLocation, 17.0);
          }
        }
      }
    } catch (e) {
      if (mounted)
        CustomSnackBar.showError(context, 'Location initialization failed: $e');
    }
  }

  Future<Map> _waitForFirstGpsFix() async {
    final event = await _sensorService.sensorStream
        .firstWhere((event) {
          if (event is! Map || event['type'] != 'gps') return false;

          final latitude = event['latitude'];
          final longitude = event['longitude'];

          return latitude is num &&
              longitude is num &&
              latitude.isFinite &&
              longitude.isFinite &&
              latitude >= -90 &&
              latitude <= 90 &&
              longitude >= -180 &&
              longitude <= 180;
        })
        .timeout(const Duration(seconds: 15));

    return event as Map;
  }

  void _listenForGpsUpdates() {
    _gpsMapSubscription?.cancel();
    _gpsMapSubscription = _sensorService.sensorStream.listen((event) {
      if (!mounted || event is! Map || event['type'] != 'gps') return;
      final lat = event['latitude'];
      final lon = event['longitude'];
      if (lat is! num || lon is! num || !lat.isFinite || !lon.isFinite) return;

      final speed = (event['speed'] as num?)?.toDouble() ?? 0.0;
      final bearing = (event['bearing'] as num?)?.toDouble() ?? _driverBearing;
      final nextLocation = LatLng(lat.toDouble(), lon.toDouble());

      setState(() {
        _driverLocation = nextLocation;
        _driverSpeedMps = speed < 0 ? 0.0 : speed;
        if (speed > 1.0 && bearing.isFinite) {
          _driverBearing = bearing;
        }
      });

      if (_mapReady && _followDriver && !widget.useCamera) {
        _mapController.move(nextLocation, 17.0);
      }
    });
  }

  void _listenForHazardAlerts() {
    _hazardAlertSubscription?.cancel();
    _hazardAlertSubscription = _proximityAlertService.alerts.listen(
      (alert) {
        if (!mounted) return;
        _hazardBannerTimer?.cancel();
        setState(() => _activeHazardAlert = alert);
        _hazardBannerTimer = Timer(const Duration(seconds: 8), () {
          if (mounted) {
            setState(() => _activeHazardAlert = null);
          }
        });
        unawaited(_hazardSpeechService.announceHazard(alert));
      },
      onError: (Object error, StackTrace stackTrace) {
        AppLogger.error('Proximity alert stream failed', error, stackTrace);
      },
    );
  }

  Future<void> _startProximityMonitoring() async {
    final token = ++_proximitySessionToken;
    try {
      _listenForGpsUpdates();
      _listenForHazardAlerts();
      unawaited(_hazardSpeechService.initialize());
      final gpsEvent = await _waitForFirstGpsFix();
      if (!mounted || token != _proximitySessionToken) return;

      await _proximityAlertService.start(
        latitude: (gpsEvent['latitude'] as num).toDouble(),
        longitude: (gpsEvent['longitude'] as num).toDouble(),
      );
      if (mounted) setState(() {});
    } catch (e, stackTrace) {
      AppLogger.warning(
        'Proximity monitoring unavailable for this drive',
        e,
        stackTrace,
      );
    }
  }

  Future<void> _stopProximityMonitoring() async {
    _proximitySessionToken++;
    _hazardBannerTimer?.cancel();
    _hazardBannerTimer = null;
    await _gpsMapSubscription?.cancel();
    _gpsMapSubscription = null;
    await _hazardAlertSubscription?.cancel();
    _hazardAlertSubscription = null;
    await _proximityAlertService.stop();
    await _hazardSpeechService.stop();
    if (mounted) setState(() => _activeHazardAlert = null);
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
    _hazardBannerTimer?.cancel();
    _gpsMapSubscription?.cancel();
    _hazardAlertSubscription?.cancel();
    unawaited(_proximityAlertService.dispose());
    unawaited(_hazardSpeechService.dispose());
    _mapController.dispose();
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
    if (!widget.useCamera) {
      return _buildGoogleMapsDriveScaffold();
    }

    return PopScope(
      canPop: true,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: AppColors.darkBackground,
        body: BrandBackground(
          child: SafeArea(
            child: Stack(
              children: [
                OrientationBuilder(
                  builder: (context, orientation) {
                    return orientation == Orientation.landscape
                        ? _buildLandscapeLayout()
                        : _buildPortraitLayout();
                  },
                ),
                if (_activeHazardAlert != null)
                  Positioned(
                    top: 8,
                    left: 56,
                    right: 16,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: _buildHazardAlertBanner(_activeHazardAlert!),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGoogleMapsDriveScaffold() {
    final hazards = _proximityAlertService.monitoredHazards;
    final speedKmh =
        _trip.speedKmh?.round() ?? (_driverSpeedMps * 3.6).round();

    return PopScope(
      canPop: true,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _driverLocation,
                initialZoom: 17.0,
                minZoom: 4.0,
                maxZoom: 19.0,
                onMapReady: () {
                  _mapReady = true;
                  if (_followDriver) {
                    _mapController.move(_driverLocation, 17.0);
                  }
                },
                onPositionChanged: (_, hasGesture) {
                  if (hasGesture && _followDriver) {
                    setState(() => _followDriver = false);
                  }
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: Config.cartoPositronUrl,
                  userAgentPackageName: 'com.vehnway.app',
                ),
                MarkerLayer(
                  markers: [
                    ...hazards.map((hazard) {
                      final isActiveAlert =
                          _activeHazardAlert?.hazard.id == hazard.id;
                      final dotColor = _getEventColor(hazard.parameter);
                      final size = isActiveAlert ? 18.0 : 12.0;
                      return Marker(
                        point: LatLng(hazard.latitude, hazard.longitude),
                        width: size,
                        height: size,
                        child: Container(
                          decoration: BoxDecoration(
                            color: dotColor.withOpacity(0.9),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isActiveAlert ? Colors.white : dotColor,
                              width: isActiveAlert ? 2.5 : 1.5,
                            ),
                            boxShadow:
                                isActiveAlert
                                    ? const [
                                      BoxShadow(
                                        color: Colors.black45,
                                        blurRadius: 6,
                                      ),
                                    ]
                                    : null,
                          ),
                        ),
                      );
                    }),
                    Marker(
                      point: _driverLocation,
                      width: 64,
                      height: 64,
                      child: DriveVehicleMarker(
                        vehicleType:
                            context
                                .watch<VehicleProvider>()
                                .selectedVehicle
                                ?.vehicleType,
                        bearingDegrees: _driverBearing,
                        isMoving: isCollecting && _driverSpeedMps > 0.5,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_activeHazardAlert != null)
                      _buildHazardAlertBanner(_activeHazardAlert!)
                    else
                      Row(
                        children: [
                          Material(
                            color: const Color(0xFF1E2230).withOpacity(0.92),
                            shape: const CircleBorder(),
                            elevation: 4,
                            child: IconButton(
                              icon: const Icon(
                                Icons.arrow_back_ios_new_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                              onPressed: () => Navigator.maybePop(context),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF1E2230,
                                ).withOpacity(0.92),
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 8,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color:
                                          isCollecting
                                              ? const Color(0xFF34A853)
                                              : Colors.amber,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      isCollecting
                                          ? 'Driving • ${hazards.length} hazards nearby'
                                          : 'Ready to start drive',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            if (!_followDriver)
              Positioned(
                right: 16,
                bottom: 112,
                child: FloatingActionButton.small(
                  heroTag: 'recenter_drive_map',
                  backgroundColor: const Color(0xFF1E2230),
                  foregroundColor: Colors.white,
                  onPressed: () {
                    setState(() => _followDriver = true);
                    _mapController.move(_driverLocation, 17.0);
                  },
                  child: const Icon(Icons.my_location_rounded),
                ),
              ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                padding: EdgeInsets.fromLTRB(
                  20,
                  14,
                  20,
                  MediaQuery.of(context).padding.bottom + 14,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF181B26),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.45),
                      blurRadius: 16,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$speedKmh',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              height: 1.0,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'km/h',
                            style: TextStyle(
                              color: Colors.white60,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isCollecting ? 'Collecting drive' : 'Drive paused',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'IMU: ${_trip.processedCount} pts • Synced: ${_trip.uploadedCount}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (!isCollecting)
                      ElevatedButton.icon(
                        onPressed:
                            (_isStarting || isStopping) ? null : startCollection,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Start'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1A73E8),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                        ),
                      )
                    else
                      ElevatedButton.icon(
                        onPressed: isStopping ? null : stopCollection,
                        icon: const Icon(Icons.close_rounded),
                        label: const Text('End Ride'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.danger,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getEventColor(double parameter) {
    final value = parameter.clamp(0.0, 1.0);
    if (value < 0.3) {
      final x = math.pow(value / 0.3, 2);
      return Color.fromARGB(255, 0, (120 + 135 * x).round(), 0);
    }
    if (value < 0.5) {
      final x = math.pow((value - 0.3) / 0.2, 2);
      return Color.fromARGB(255, 255, (140 - 90 * x).round(), 0);
    }
    final x = math.pow((value - 0.5) / 0.5, 2);
    return Color.fromARGB(255, 255, (50 * (1 - x)).round(), 0);
  }

  Widget _buildHazardAlertBanner(HazardAlert alert) {
    final categoryLabel = alert.hazard.categoryLabel;
    final severity = alert.hazard.severity;
    final distanceText = '${alert.distanceMeters.round()} m';

    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFB71C1C).withOpacity(0.96),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.amberAccent, width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Colors.black54,
              blurRadius: 14,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.22),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                color: Colors.amberAccent,
                size: 34,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        distanceText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 22,
                          height: 1.0,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: severity.color,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          severity.label.toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$categoryLabel ahead',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  const Text(
                    'ROAD HAZARD AHEAD',
                    style: TextStyle(
                      color: Colors.amberAccent,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Dismiss alert',
              constraints: const BoxConstraints(),
              padding: const EdgeInsets.all(6),
              onPressed: () {
                _hazardBannerTimer?.cancel();
                setState(() => _activeHazardAlert = null);
              },
              icon: const Icon(Icons.close, color: Colors.white, size: 22),
            ),
          ],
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

  // ignore: unused_element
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
