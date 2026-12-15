import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Providers/imu_collection_controller.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/car_avatar.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/models/vehicle_model.dart';

/// Home hero: selected vehicle's name, status and a swipeable car carousel.
class StartCard extends StatefulWidget {
  const StartCard({
    super.key,
    required this.onSwap,
    required this.onAddVehicle,
  });

  final VoidCallback onSwap;
  final VoidCallback onAddVehicle;

  @override
  State<StartCard> createState() => _StartCardState();
}

class _StartCardState extends State<StartCard> {
  PageController? _pager;

  @override
  void dispose() {
    _pager?.dispose();
    super.dispose();
  }

  PageController _controllerFor(List<Vehicle> vehicles, Vehicle? selected) {
    final idx =
        selected == null
            ? 0
            : vehicles.indexWhere((v) => v.id == selected.id).clamp(0, 999);
    if (_pager == null) {
      _pager = PageController(initialPage: idx);
    } else if (_pager!.hasClients && _pager!.page?.round() != idx) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pager!.hasClients) {
          _pager!.animateToPage(
            idx,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    }
    return _pager!;
  }

  @override
  Widget build(BuildContext context) {
    final collecting = context.watch<ImuCollectionController>().isCollecting;
    final vp = context.watch<VehicleProvider>();
    final vehicles = vp.vehicles;
    final vehicle = vp.selectedVehicle;

    if (vp.isLoading && vehicle == null) {
      return const SizedBox(
        height: 300,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (vehicle == null) {
      return GlassCard(
        radius: 24,
        padding: const EdgeInsets.all(22),
        onTap: widget.onAddVehicle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('No vehicle yet', style: BrandText.display(size: 26)),
            const SizedBox(height: 6),
            const Text(
              'Add your vehicle to start tracking drives.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 14),
            ),
            const SizedBox(height: 18),
            BrandButton(
              label: 'Add vehicle',
              icon: Icons.add_rounded,
              onPressed: widget.onAddVehicle,
            ),
          ],
        ),
      );
    }

    final pager = _controllerFor(vehicles, vehicle);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Name + status ──────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: () => showRenameVehicle(context, vehicle),
                      behavior: HitTestBehavior.opaque,
                      child: Row(
                        children: [
                          Flexible(
                            child: VehicleName(
                              vehicle,
                              style: BrandText.display(size: 30),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.edit_outlined,
                            size: 18,
                            color: AppColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      vehicle.formattedRegistration,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
              _StatusDot(
                label: collecting ? 'Recording' : 'Ready',
                color:
                    collecting ? AppColors.brandPinkSoft : AppColors.liveGreen,
              ),
            ],
          ),
        ),
        // ── Car carousel ───────────────────────────────────────────────
        SizedBox(
          height: 210,
          child: Stack(
            children: [
              // soft brand glow under the car
              Positioned(
                left: 40,
                right: 40,
                bottom: 18,
                height: 60,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        AppColors.brandPink.withValues(alpha: 0.35),
                        AppColors.brandPurple.withValues(alpha: 0.12),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              PageView.builder(
                controller: pager,
                itemCount: vehicles.length,
                onPageChanged:
                    (i) => context.read<VehicleProvider>().selectVehicle(
                      vehicles[i],
                    ),
                itemBuilder: (context, i) {
                  final v = vehicles[i];
                  return GestureDetector(
                    onTap:
                        () => Navigator.pushNamed(
                          context,
                          '/vehicle-details',
                          arguments: v,
                        ),
                    onLongPress: () => showCarAvatarPicker(context, v),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                      child: Hero(
                        tag: 'vehicle_image_${v.id}',
                        child: CarAvatar(vehicle: v),
                      ),
                    ),
                  );
                },
              ),
              Positioned(
                right: 4,
                top: 10,
                child: _MiniIconButton(
                  icon: Icons.palette_outlined,
                  tooltip: 'Change car look',
                  onTap: () => showCarAvatarPicker(context, vehicle),
                ),
              ),
            ],
          ),
        ),
        // ── Page dots ─────────────────────────────────────────────────
        if (vehicles.length > 1)
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final v in vehicles)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: v.id == vehicle.id ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      gradient: v.id == vehicle.id ? AppGradients.cta : null,
                      color:
                          v.id == vehicle.id
                              ? null
                              : Colors.white.withValues(alpha: 0.18),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: [BoxShadow(color: color, blurRadius: 8)],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(color: AppColors.textBody, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}

class _MiniIconButton extends StatelessWidget {
  const _MiniIconButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
  });
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.cardFill,
        shape: const CircleBorder(
          side: BorderSide(color: AppColors.cardBorder),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(9),
            child: Icon(icon, size: 18, color: AppColors.textBody),
          ),
        ),
      ),
    );
  }
}
