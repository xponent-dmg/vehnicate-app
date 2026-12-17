// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:camera/camera.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/config/config.dart';
import 'package:vehnway/services/camera_service_rgb.dart';
import 'package:vehnway/services/device_id_service.dart';
import 'package:vehnway/services/hazard_speech_service.dart';
import 'package:vehnway/services/sensor_service.dart';
import 'package:vehnway/services/proximity_alert_service.dart';
import 'package:location/location.dart' as loc;
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/core/constants/app_config.dart';
import 'package:vehnway/utils/app_logger.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(MyTaskHandler());
}

class MyTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isBackground) async {}

  @override
  void onNotificationPressed() {
    FlutterForegroundTask.launchApp();
  }

  @override
  void onNotificationButtonPressed(String id) {
    if (id == 'stop_collection') {
      FlutterForegroundTask.sendDataToMain({'action': 'stop_collection'});
    }
  }

  @override
  void onNotificationDismissed() {
    FlutterForegroundTask.updateService(
      notificationTitle: 'vehnWay',
      notificationText: 'IMU data collection is active',
      notificationButtons: const [
        NotificationButton(id: 'stop_collection', text: 'Stop'),
      ],
    );
  }
}

class ImuCollector extends StatefulWidget {
  const ImuCollector({super.key, this.useCamera = true});

  final bool useCamera;

  @override
  State<ImuCollector> createState() => _ImuCollectorState();
}

class _ImuCollectorState extends State<ImuCollector>
    with WidgetsBindingObserver {
  final SensorService _sensorService = SensorService();
  final ProximityAlertService _proximityAlertService = ProximityAlertService();
  final HazardSpeechService _hazardSpeechService = HazardSpeechService();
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
  final CameraServiceRGB _cameraService = CameraServiceRGB();
  final DeviceIdService _deviceIdService = DeviceIdService();
  final supabase = Supabase.instance.client;

  // Collection state
  bool isCollecting = false;
  bool isStopping = false;

  // Data collection state
  int _imuDataCount = 0;
  int _uploadedImuCount = 0;

  // Time tracking
  DateTime? _driveStartTime;
  DateTime? _driveEndTime;

  // Config
  String _deviceId = 'pending...';
  String _sessionId = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations(
      widget.useCamera
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown],
    );
    AppLogger.info('ImuCollector initialized');
    isCollecting = _sensorService.isCollecting;
    _imuDataCount = _sensorService.processedCount;
    _uploadedImuCount = _sensorService.uploadedCount;
    _sensorService.setDataCountCallback(_updateDataCounts);
    _initForegroundTask();
    FlutterForegroundTask.addTaskDataCallback(_onTaskData);
    _initAll();

    // Listen to camera service stats updates
    _cameraService.onStatsUpdated = () {
      if (mounted) setState(() {});
    };
  }

  void _onTaskData(Object data) {
    if (data is Map && data['action'] == 'stop_collection' && isCollecting) {
      stopCollection();
    }
  }

  void _updateDataCounts(int processed, int uploaded) {
    if (mounted) {
      setState(() {
        _imuDataCount = processed;
        _uploadedImuCount = uploaded;
      });
    }
  }

  void _initForegroundTask() {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'vehnicate_background',
        channelName: 'Vehnicate Data Collection',
        channelDescription: 'Keeps data collection running in the background',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: true,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(5000),
        autoRunOnBoot: false,
        allowWakeLock: false,
        allowWifiLock: false,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (widget.useCamera && isCollecting) {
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
            _driverSpeedMps = pos.speed;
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

  void startCollection() async {
    if (isCollecting) return;

    // 1. Request Location Service (Gated)
    // Use location package to trigger the native Google Play Services popup
    final loc.Location location = loc.Location();
    bool serviceEnabled = await location.serviceEnabled();
    if (!serviceEnabled) {
      serviceEnabled = await location.requestService();
      if (!serviceEnabled) {
        if (mounted) {
          CustomSnackBar.showError(
            context,
            'Location services are required to start collection.',
          );
        }
        return;
      }
    }

    // 2. Enable Wakelock
    if (widget.useCamera) {
      await WakelockPlus.enable();
    }

    if (!mounted) return;
    final vehicleId = context.read<VehicleProvider>().vehicleId;
    if (vehicleId == null) {
      if (mounted) {
        CustomSnackBar.showError(
          context,
          'Error: No vehicle selected. Please go to Garage and select a vehicle.',
        );
      }
      if (widget.useCamera) await WakelockPlus.disable();
      return;
    }

    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        throw Exception('User not logged in');
      }

      // Capture start time
      _driveStartTime = DateTime.now().toUtc();

      // Generate session UUID
      _sessionId = const Uuid().v4();

      // Create session in database first (so frames can reference it)
      await supabase.from(AppConfig.tableSessions).insert({
        'session_id': _sessionId,
        'user_id': currentUser.uid,
        'vehicle_id': vehicleId,
        'start_time': _driveStartTime!.toIso8601String(),
        'status': 'active',
        'distance': 0.0,
        'imu_only': !widget.useCamera,
      });

      // Start Sensor collection
      if (!mounted) return;
      await _sensorService.start(
        context: context,
        sessionId: _sessionId,
        onDataCountUpdate: _updateDataCounts,
      );

      if (widget.useCamera) {
        await _cameraService.startStreaming(
          vehicleId: vehicleId.toString(),
          deviceId: _deviceId,
          sessionId: _sessionId,
        );
      }

      setState(() => isCollecting = true);

      // Start proximity monitoring without blocking drive start on GPS lock.
      unawaited(_startProximityMonitoring());

      if (!widget.useCamera) {
        if (await FlutterForegroundTask.isRunningService == false) {
          final result = await FlutterForegroundTask.startService(
            notificationTitle: 'vehnWay',
            notificationText: 'IMU data collection is active',
            notificationButtons: const [
              NotificationButton(id: 'stop_collection', text: 'Stop'),
            ],
            callback: startCallback,
          );
          if (result is ServiceRequestFailure) {
            throw Exception(result.error);
          }
        }
      }
      // CustomSnackBar.showSuccess(context, 'Data collection started!');
    } catch (e, st) {
      try {
        await _stopProximityMonitoring();
        await _sensorService.stop(context);
      } catch (cleanupError, cleanupStackTrace) {
        AppLogger.error(
          'Failed to clean up after drive startup failure',
          cleanupError,
          cleanupStackTrace,
        );
      }
      AppLogger.error('Failed to start collection', e, st);
      if (mounted) {
        CustomSnackBar.showError(context, 'Failed to start collection: $e');
      }
      _driveStartTime = null; // Reset if failed
      // CustomSnackBar.showError(context, 'Failed to start collection: $e');
      if (widget.useCamera) await WakelockPlus.disable();
    }
  }

  Future<void> stopCollection() async {
    if (isStopping) return;

    setState(() {
      isStopping = true;
    });

    try {
      // Capture end time
      _driveEndTime = DateTime.now().toUtc();
      final isShortRide =
          _driveStartTime == null ||
          _driveEndTime!.difference(_driveStartTime!) <
              const Duration(minutes: 1);

      // Stop proximity monitoring before its underlying GPS stream stops.
      await _stopProximityMonitoring();

      // Stop Sensor collection and Camera streaming in parallel.
      final stopTasks = <Future<void>>[
        _sensorService.stop(context, isShortRide),
      ];
      if (widget.useCamera) {
        stopTasks.add(_cameraService.stopStreaming(discard: isShortRide));
      }
      await Future.wait(stopTasks);

      // Send start and end times to backend
      if (_driveStartTime != null && _driveEndTime != null) {
        await _saveDriveSession(discard: isShortRide);
      }

      if (mounted) {
        setState(() {
          isCollecting = false;
          isStopping = false;
        });
      }

      if (widget.useCamera) await WakelockPlus.disable();

      if (!widget.useCamera) {
        await FlutterForegroundTask.stopService();
        FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
      }

      // CustomSnackBar.showSuccess(context, 'Data collection stopped!');
    } catch (e, st) {
      AppLogger.error('Error stopping collection', e, st);
      if (mounted) {
        setState(() {
          isStopping = false;
        });
        CustomSnackBar.showError(context, 'Failed to end ride: $e');
      }
      if (widget.useCamera) await WakelockPlus.disable();
      if (!widget.useCamera) {
        await FlutterForegroundTask.stopService();
        FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
      }
    }
  }

  Future<void> _endRide() async {
    if (!isCollecting || isStopping) return;

    await stopCollection();
    if (mounted && !isCollecting && !isStopping) {
      Navigator.maybePop(context);
    }
  }

  Future<void> _saveDriveSession({required bool discard}) async {
    if (_driveStartTime == null ||
        _driveEndTime == null ||
        _sessionId.isEmpty) {
      throw StateError('Cannot end ride without an active session');
    }

    final updatedRows = await supabase
        .from(AppConfig.tableSessions)
        .update({
          'end_time': _driveEndTime!.toIso8601String(),
          'status': discard ? 'discarded' : 'completed',
        })
        .eq('session_id', _sessionId)
        .select('session_id');

    if (updatedRows.isEmpty) {
      throw StateError('No matching session was updated');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (!isCollecting) {
      FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
    }
    _hazardBannerTimer?.cancel();
    _gpsMapSubscription?.cancel();
    _hazardAlertSubscription?.cancel();
    unawaited(_proximityAlertService.dispose());
    unawaited(_hazardSpeechService.dispose());
    _mapController.dispose();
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
        backgroundColor: Colors.transparent,
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: ElevatedButton.icon(
            onPressed: (isCollecting && !isStopping) ? _endRide : null,
            icon: const Icon(Icons.flag_rounded),
            label: const Text('End Ride'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              disabledBackgroundColor: Colors.white24,
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white54,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        body: Container(
          decoration: const BoxDecoration(
            gradient: AppGradients.mainBackground,
          ),
          child: SafeArea(
            child: Stack(
              children: [
                OrientationBuilder(
                  builder: (context, orientation) {
                    if (!widget.useCamera) {
                      return _buildImuOnlyLayout();
                    }

                    if (orientation == Orientation.landscape) {
                      return _buildLandscapeLayout();
                    } else {
                      return _buildPortraitLayout();
                    }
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
                Positioned(
                  top: 8,
                  left: 8,
                  child: IconButton(
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: Colors.white,
                    ),
                    onPressed: () {
                      Navigator.maybePop(context);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ), // Close Scaffold
    ); // Close PopScope
  }

  Widget _buildGoogleMapsDriveScaffold() {
    final reports = _proximityAlertService.monitoredReports;
    final speedKmh = (_driverSpeedMps * 3.6).round();

    return PopScope(
      canPop: true,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            // 1. Full-screen live map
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
                    // Confirmed road hazard dots (matching drive_map.html)
                    ...reports.map((report) {
                      final isActiveAlert =
                          _activeHazardAlert?.report.id == report.id;
                      final dotColor = _getEventColor(
                        _proximityAlertService.parameterForReport(report),
                      );
                      final size = isActiveAlert ? 18.0 : 12.0;
                      return Marker(
                        point: LatLng(report.latitude, report.longitude),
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

                    // Driver navigation puck (rotates with bearing)
                    Marker(
                      point: _driverLocation,
                      width: 48,
                      height: 48,
                      child: Transform.rotate(
                        angle: _driverBearing * (math.pi / 180),
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A73E8),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFF1A73E8,
                                ).withOpacity(0.45),
                                blurRadius: 14,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.navigation_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // 2. Top Google Maps-style hazard banner OR cruising status pill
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
                                          ? 'Driving • ${reports.length} hazards nearby'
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

            // 3. Re-center button when user pans the map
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

            // 4. Google Maps-style bottom navigation bar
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
                    // Speedometer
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
                    // Telemetry summary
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
                            'IMU: $_imuDataCount pts • Synced: $_uploadedImuCount',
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
                    // Primary action button (Start or End Ride)
                    if (!isCollecting)
                      ElevatedButton.icon(
                        onPressed: isStopping ? null : startCollection,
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
                        onPressed: isStopping ? null : _endRide,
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
    final categoryLabel = alert.report.category.label;
    final severity = alert.report.severity;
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
            // Google Maps-style large direction/hazard icon box
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.22),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                alert.report.category.icon,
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
                      if (severity != null)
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

  Widget _buildImuOnlyLayout() {
    return Column(
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.09),
        _buildStatisticsCard(),
        _buildControlButtons(),
        const Spacer(),
        _buildStatusIndicator(),
      ],
    );
  }

  Widget _buildPortraitLayout() {
    return Column(
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.09),
        // Camera Preview
        _buildCameraPreview(height: 400, isLandscape: false),

        // Statistics Display
        _buildStatisticsCard(),

        // Control Buttons
        _buildControlButtons(),

        const Spacer(),

        // Status Indicator
        _buildStatusIndicator(),
      ],
    );
  }

  Widget _buildLandscapeLayout() {
    return Row(
      children: [
        // Left side: Camera Preview
        Expanded(
          flex: 3,
          child: Column(
            children: [
              Expanded(child: _buildCameraPreview(isLandscape: true)),
              _buildStatusIndicator(),
            ],
          ),
        ),

        // Right side: Statistics and Controls
        Expanded(
          flex: 2,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildStatisticsCard(),
                const SizedBox(height: 12),
                _buildControlButtons(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCameraPreview({double? height, bool isLandscape = false}) {
    if (!widget.useCamera) {
      return Container(
        height: height ?? 200,
        margin: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: AppColors.darkBackground,
          border: Border.all(color: Colors.white24, width: 2),
        ),
        child: const Center(
          child: Text(
            'Camera disabled for this drive',
            style: TextStyle(color: Colors.white60),
          ),
        ),
      );
    }

    if (_cameraService.isReady && _cameraService.controller != null) {
      // Use reciprocal aspect ratio for landscape mode
      final aspectRatio =
          isLandscape
              ? _cameraService.controller!.value.aspectRatio
              : 1 / _cameraService.controller!.value.aspectRatio;

      return Container(
        height: height,
        margin: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white24, width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.white24,
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: AspectRatio(
            aspectRatio: aspectRatio,
            child: CameraPreview(_cameraService.controller!),
          ),
        ),
      );
    } else {
      return Container(
        height: height ?? 200,
        margin: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: AppColors.darkBackground,
          border: Border.all(color: Theme.of(context).primaryColor, width: 2),
        ),
        child: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.camera_alt, size: 48, color: Colors.white38),
              SizedBox(height: 8),
              Text('Camera not ready', style: TextStyle(color: Colors.white60)),
            ],
          ),
        ),
      );
    }
  }

  Widget _buildStatisticsCard() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.darkBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).primaryColor.withOpacity(0.3),
        ),
      ),
      child: Column(
        children: [
          const Text(
            'Data Collection Statistics',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildStatCard(
                'IMU Data',
                '${_imuDataCount - _uploadedImuCount}',
                '$_uploadedImuCount',
              ),
              _buildStatCard(
                'Images',
                '${_cameraService.processedCount - _cameraService.uploadedCount}',
                '${_cameraService.uploadedCount}',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Pending Images: ${_cameraService.pendingFramesCount}',
            style: const TextStyle(fontSize: 14, color: Colors.white60),
          ),
        ],
      ),
    );
  }

  Widget _buildControlButtons() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed:
                  (isCollecting && !isStopping)
                      ? stopCollection
                      : (!isCollecting ? startCollection : null),
              icon:
                  isStopping
                      ? Container(
                        width: 24,
                        height: 24,
                        padding: const EdgeInsets.all(2.0),
                        child: const CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 3,
                        ),
                      )
                      : Icon(isCollecting ? Icons.stop : Icons.play_arrow),
              label: Text(
                isStopping
                    ? 'Stopping...'
                    : (isCollecting ? 'Stop Collection' : 'Start Collection'),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    isCollecting ? AppColors.danger : AppColors.success,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () async {
                await _cameraService.uploadBatch();
                if (mounted)
                  CustomSnackBar.showSuccess(context, 'Upload triggered');
              },
              icon: const Icon(Icons.upload),
              label: const Text('Upload Now'),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    (_cameraService.pendingFramesCount == 0)
                        ? Colors.grey
                        : AppColors.mutedPurple,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusIndicator() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color:
            isCollecting
                ? AppColors.success.withOpacity(0.2)
                : AppColors.darkBackground,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isCollecting ? AppColors.success : Colors.white24,
          width: 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isCollecting
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            color: isCollecting ? AppColors.success : Colors.white38,
          ),
          const SizedBox(width: 8),
          Text(
            isCollecting ? 'Data Collection Active' : 'Data Collection Stopped',
            style: TextStyle(
              color: isCollecting ? AppColors.success : Colors.white60,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String title, String processed, String uploaded) {
    return Column(
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 12, color: Colors.white60),
        ),
        const SizedBox(height: 4),
        Text(
          processed,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        Text(
          'Uploaded: $uploaded',
          style: const TextStyle(fontSize: 10, color: Colors.white38),
        ),
      ],
    );
  }
}
