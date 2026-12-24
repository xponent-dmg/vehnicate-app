import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appFlavor;
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:vehnway/Widgets/glass_lite_container.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

class PermissionsPage extends StatelessWidget {
  const PermissionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.deepBlueBackground,
              Color(0xFF03080B),
              Color(0xFF06202A),
            ],
          ),
        ),
        child: const SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: PermissionsWidget(),
          ),
        ),
      ),
    );
  }
}

class PermissionsWidget extends StatefulWidget {
  const PermissionsWidget({
    super.key,
    this.compact = false,
    this.hideWhenGranted = false,
  });

  /// Home: show nothing once every permission is granted.
  final bool hideWhenGranted;

  final bool compact;

  @override
  State<PermissionsWidget> createState() => _PermissionsWidgetState();
}

class _PermissionsWidgetState extends State<PermissionsWidget>
    with WidgetsBindingObserver {
  late final List<_PermissionTileData> _permissions;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    _permissions = _buildPermissionList();
    _refreshStatuses();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Coming back from the phone's settings: show what changed there.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshStatuses();
  }

  List<_PermissionTileData> _buildPermissionList() {
    final items = <_PermissionTileData>[
      _PermissionTileData(
        title: 'Location',
        subtitle: 'Needed for live navigation and trip tracking.',
        icon: Icons.location_on_outlined,
        permission: Permission.location,
      ),
      _PermissionTileData(
        title: 'Camera',
        subtitle: 'Needed for drive analysis and camera-assisted features.',
        icon: Icons.camera_alt_outlined,
        permission: Permission.camera,
      ),
      if (Platform.isAndroid)
        _PermissionTileData(
          title: 'Run in the background',
          subtitle:
              'Stops the phone from pausing a trip to save battery. Tap Allow '
              'when asked.',
          icon: Icons.battery_charging_full_rounded,
          permission: Permission.ignoreBatteryOptimizations,
          request: () async {
            if (appFlavor == 'prod') {
              // Play limits the one-tap prompt's permission, so the store
              // build opens the battery settings list.
              await FlutterForegroundTask.openIgnoreBatteryOptimizationSettings();
            } else {
              // Android's own "Allow vehnWay to always run in the
              // background?" popup: one tap, nothing to find in a list.
              await FlutterForegroundTask.requestIgnoreBatteryOptimization();
            }
            return Permission.ignoreBatteryOptimizations.status;
          },
        ),
    ];
    return items;
  }

  Future<void> _refreshStatuses() async {
    for (final item in _permissions) {
      item.status = await item.permission.status;
    }
    _checked = true;

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _requestOne(_PermissionTileData item) async {
    final status = await (item.request?.call() ?? item.permission.request());
    item.status = status;

    if (mounted) {
      setState(() {});
      if (status.isPermanentlyDenied || status.isRestricted) {
        CustomSnackBar.showWarning(
          context,
          '"${item.title}" is blocked. Turn it on in your phone settings.',
        );
        openAppSettings();
      }
    }
  }

  Future<void> _requestAll() async {
    for (final item in _permissions) {
      await _requestOne(item);
    }
  }

  void _continueToApp() {
    Navigator.pushNamedAndRemoveUntil(context, '/home', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final grantedCount =
        _permissions
            .where((p) => p.status.isGranted || p.status.isLimited)
            .length;
    if (widget.hideWhenGranted &&
        (!_checked || grantedCount == _permissions.length)) {
      return const SizedBox.shrink();
    }

    return GlassLiteContainer(
      hasBorder: false,
      backgroundColor: AppColors.background,
      padding:
          widget.compact
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
              : const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.compact) ...[
            Text(
              'Choose App Permissions',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '$grantedCount of ${_permissions.length} granted',
              style: TextStyle(
                color: AppColors.ink.withValues(alpha: 0.75),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 14),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Permissions',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: openAppSettings,
                  tooltip: 'Settings',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 24,
                    height: 24,
                  ),
                  icon: Icon(
                    Icons.settings_rounded,
                    color: AppColors.ink.withValues(alpha: 0.7),
                    size: 16,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          // The card grows with its items: a fixed height cut the third one
          // off, and the list inside doesn't scroll.
          ListView.separated(
            padding: EdgeInsets.zero,
            itemCount: _permissions.length,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            separatorBuilder: (_, __) => const SizedBox(height: 6),
            itemBuilder: (context, index) {
              final item = _permissions[index];
              return widget.compact
                  ? _CompactPermissionTile(
                    item: item,
                    onRequest: () => _requestOne(item),
                  )
                  : _PermissionCard(
                    item: item,
                    onRequest: () => _requestOne(item),
                  );
            },
          ),
          if (!widget.compact) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _requestAll,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.text,
                  side: BorderSide(color: AppColors.ink.withValues(alpha: 0.5)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'Allow All Recommended',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _continueToApp,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.text,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'Continue to App',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                onPressed: openAppSettings,
                child: Text(
                  'Manage in system settings',
                  style: TextStyle(color: AppColors.ink.withValues(alpha: 0.7)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CompactPermissionTile extends StatelessWidget {
  const _CompactPermissionTile({required this.item, required this.onRequest});

  final _PermissionTileData item;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    final Color statusColor;
    final IconData statusIcon;

    if (item.status.isGranted || item.status.isLimited) {
      statusColor = const Color(0xFF88E39A); // green
      statusIcon = Icons.check_circle_rounded;
    } else if (item.status.isPermanentlyDenied || item.status.isRestricted) {
      statusColor = const Color(0xFFFF6B6B); // red
      statusIcon = Icons.error_rounded;
    } else {
      statusColor = AppColors.ink.withValues(alpha: 0.3); // grey
      statusIcon = Icons.radio_button_unchecked_rounded;
    }

    return InkWell(
      onTap: onRequest,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.ink.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.ink.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.ink.withValues(alpha: 0.08),
              ),
              child: Icon(item.icon, color: AppColors.text, size: 16),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                item.title,
                style: TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(statusIcon, color: statusColor, size: 18),
          ],
        ),
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({required this.item, required this.onRequest});

  final _PermissionTileData item;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    final statusLabel = _statusText(item.status);
    final isGranted = item.status.isGranted || item.status.isLimited;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.ink.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.ink.withValues(alpha: 0.16)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.ink.withValues(alpha: 0.12),
            ),
            child: Icon(item.icon, color: AppColors.text),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.subtitle,
                  style: TextStyle(
                    color: AppColors.ink.withValues(alpha: 0.78),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  statusLabel,
                  style: TextStyle(
                    color:
                        isGranted
                            ? const Color(0xFF88E39A)
                            : const Color(0xFFFFC67A),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            onPressed: onRequest,
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  isGranted ? const Color(0xFF2E7D32) : AppColors.primary,
              foregroundColor: AppColors.text,
            ),
            child: Text(isGranted ? 'Granted' : 'Allow'),
          ),
        ],
      ),
    );
  }

  static String _statusText(PermissionStatus status) {
    if (status.isGranted) return 'Granted';
    if (status.isLimited) return 'Limited access';
    if (status.isPermanentlyDenied) return 'Permanently denied';
    if (status.isRestricted) return 'Restricted';
    if (status.isDenied) return 'Not granted';
    if (status.isProvisional) return 'Provisional';
    return 'Unknown';
  }
}

class _PermissionTileData {
  _PermissionTileData({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.permission,
    this.request,
    // ignore: unused_element_parameter
    this.status = PermissionStatus.denied,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Permission permission;

  /// Asks for it some other way than [Permission.request].
  final Future<PermissionStatus> Function()? request;
  PermissionStatus status;
}
