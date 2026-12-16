// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:camera/camera.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/services/camera_service_rgb.dart';
import 'package:vehnway/services/device_id_service.dart';
import 'package:vehnway/services/sensor_service.dart';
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

  /// Whether a drive screen is currently on the navigation stack.
  static bool get isOpen => _open > 0;
  static int _open = 0;

  @override
  State<ImuCollector> createState() => _ImuCollectorState();
}

class _ImuCollectorState extends State<ImuCollector>
    with WidgetsBindingObserver {
  final SensorService _sensorService = SensorService();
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
    ImuCollector._open++;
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
    } catch (e) {
      if (mounted)
        CustomSnackBar.showError(context, 'Location initialization failed: $e');
    }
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
      AppLogger.error('Failed to start collection', e, st);
      if (mounted) {
        CustomSnackBar.showError(context, 'Failed to start collection: $e');
      }
      _driveStartTime = null; // Reset if failed
      // CustomSnackBar.showError(context, 'Failed to start collection: $e');
      if (widget.useCamera) await WakelockPlus.disable();
    }
  }

  void stopCollection() async {
    if (isStopping) return;

    setState(() {
      isStopping = true;
    });

    try {
      // Capture end time
      _driveEndTime = DateTime.now().toUtc();

      // Stop Sensor collection and Camera streaming in parallel
      final stopTasks = <Future<void>>[_sensorService.stop(context)];
      if (widget.useCamera) {
        stopTasks.add(_cameraService.stopStreaming());
      }
      await Future.wait(stopTasks);

      // Send start and end times to backend
      if (_driveStartTime != null && _driveEndTime != null) {
        await _saveDriveSession();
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
      }
      if (widget.useCamera) await WakelockPlus.disable();
      if (!widget.useCamera) {
        await FlutterForegroundTask.stopService();
        FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
      }
    }
  }

  Future<void> _saveDriveSession() async {
    try {
      if (_driveStartTime == null || _driveEndTime == null) {
        return;
      }

      // Update existing session
      await supabase
          .from(AppConfig.tableSessions)
          .update({
            'end_time': _driveEndTime!.toIso8601String(),
            'status': 'completed',
          })
          .eq('session_id', _sessionId);
    } catch (e, st) {
      AppLogger.error('Failed to save drive session times', e, st);
      if (mounted) {
        CustomSnackBar.showWarning(
          context,
          'Warning: Failed to save drive session times',
        );
      }
    }
  }

  @override
  void dispose() {
    ImuCollector._open--;
    WidgetsBinding.instance.removeObserver(this);
    if (!isCollecting) {
      FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
    }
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
        body: SafeArea(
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
        _buildPulse(),
        const Spacer(),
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

  /// Big soft ring shown when the camera is off.
  Widget _buildPulse() {
    return Center(
      child: Container(
        width: 180,
        height: 180,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: isCollecting ? AppGradients.cta : null,
          color: isCollecting ? null : AppColors.cardFill,
          border: Border.all(color: AppColors.cardBorder),
          boxShadow: [
            if (isCollecting)
              BoxShadow(
                color: AppColors.brandPink.withValues(alpha: 0.45),
                blurRadius: 50,
              ),
          ],
        ),
        child: Icon(
          isCollecting ? Icons.sensors_rounded : Icons.sensors_off_rounded,
          size: 64,
          color: isCollecting ? Colors.white : AppColors.textMuted,
        ),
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
    final pending = _cameraService.pendingFramesCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: _buildStatCard(
              Icons.sensors_rounded,
              'Sensor readings',
              '${_imuDataCount - _uploadedImuCount}',
              '$_uploadedImuCount uploaded',
            ),
          ),
          if (widget.useCamera) ...[
            const SizedBox(width: 10),
            Expanded(
              child: _buildStatCard(
                Icons.photo_camera_outlined,
                'Images',
                '${_cameraService.processedCount - _cameraService.uploadedCount}',
                pending > 0
                    ? '$pending waiting'
                    : '${_cameraService.uploadedCount} uploaded',
              ),
            ),
          ],
        ],
      ),
    );
  }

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
              loading: isStopping,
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
    String note,
  ) {
    return GlassCard(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: AppColors.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(value, style: BrandText.metric(size: 30)),
          const SizedBox(height: 4),
          Text(
            note,
            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}
