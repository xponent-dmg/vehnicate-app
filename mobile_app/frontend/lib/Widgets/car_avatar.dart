import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/models/vehicle_model.dart';

/// A selectable 3D vehicle render (CC-BY-4.0 models; see assets/images/vehicles/LICENSE.txt).
class CarAvatarOption {
  const CarAvatarOption(this.id, this.label, this.asset);
  final String id;
  final String label;
  final String asset;
}

const _dir = 'assets/images/vehicles';

const List<CarAvatarOption> carAvatarOptions = [
  CarAvatarOption('creta', 'Creta', '$_dir/creta23.webp'),
  CarAvatarOption('scorpio', 'Scorpio', '$_dir/scorpio.webp'),
  CarAvatarOption('tiago', 'Tiago', '$_dir/tiago.webp'),
  CarAvatarOption('spresso', 'S-Presso', '$_dir/spresso.webp'),
  CarAvatarOption('hatch', 'Hatchback', '$_dir/hatch2.webp'),
  CarAvatarOption('sedan', 'Sedan', '$_dir/sedan1.webp'),
  CarAvatarOption('sedan_dark', 'Sedan II', '$_dir/sedan3.webp'),
  CarAvatarOption('suv', 'SUV', '$_dir/suv1.webp'),
  CarAvatarOption('suv_green', 'SUV II', '$_dir/suv3.webp'),
  CarAvatarOption('auto', 'Auto', '$_dir/auto2.webp'),
  CarAvatarOption('enfield', 'Royal Enfield', '$_dir/royal_enfield.webp'),
  CarAvatarOption('motorcycle', 'Motorcycle', '$_dir/motorcycle.webp'),
  CarAvatarOption('scooter', 'Scooter', '$_dir/scooter.webp'),
];

/// Stores each vehicle's chosen avatar on the device only (no database).
class CarAvatarStore {
  CarAvatarStore._();
  static final CarAvatarStore instance = CarAvatarStore._();

  /// Bumped whenever a choice changes so widgets can rebuild.
  final ValueNotifier<int> changes = ValueNotifier(0);
  final Map<int, String> _cache = {};
  bool _loaded = false;

  static String _key(int vehicleId) => 'car_avatar_$vehicleId';

  Future<void> _load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys().where((k) => k.startsWith('car_avatar_'))) {
      final id = int.tryParse(k.substring('car_avatar_'.length));
      final v = prefs.getString(k);
      if (id != null && v != null) _cache[id] = v;
    }
    for (final k in prefs.getKeys().where((k) => k.startsWith('car_name_'))) {
      final id = int.tryParse(k.substring('car_name_'.length));
      final v = prefs.getString(k);
      if (id != null && v != null && v.isNotEmpty) _names[id] = v;
    }
    _loaded = true;
    changes.value++;
  }

  final Map<int, String> _names = {};

  /// Name shown for the vehicle: the user's own nickname (kept on this
  /// device), else the model, else the plate.
  String nameFor(Vehicle vehicle) {
    if (!_loaded) _load();
    final nick = _names[vehicle.id];
    if (nick != null && nick.isNotEmpty) return nick;
    final model = vehicle.model.trim();
    if (model.isNotEmpty && model != 'Unknown Model') return model;
    return 'My car';
  }

  Future<void> setName(int vehicleId, String name) async {
    final prefs = await SharedPreferences.getInstance();
    final clean = name.trim();
    if (clean.isEmpty) {
      _names.remove(vehicleId);
      await prefs.remove('car_name_$vehicleId');
    } else {
      _names[vehicleId] = clean;
      await prefs.setString('car_name_$vehicleId', clean);
    }
    changes.value++;
  }

  CarAvatarOption optionFor(Vehicle vehicle) {
    if (!_loaded) _load();
    final chosen = _cache[vehicle.id];
    if (chosen != null) {
      return carAvatarOptions.firstWhere(
        (o) => o.id == chosen,
        orElse: () => _defaultFor(vehicle.vehicleType),
      );
    }
    return _defaultFor(vehicle.vehicleType);
  }

  Future<void> set(int vehicleId, String optionId) async {
    _cache[vehicleId] = optionId;
    changes.value++;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(vehicleId), optionId);
  }

  static CarAvatarOption _defaultFor(String? type) {
    final id = switch (type?.toLowerCase()) {
      'suv' => 'suv',
      'sedan' => 'sedan',
      'hatchback' => 'hatch',
      'auto' => 'auto',
      'bike' || 'motorcycle' => 'motorcycle',
      'scooter' => 'scooter',
      _ => 'creta',
    };
    return carAvatarOptions.firstWhere((o) => o.id == id);
  }
}

/// Shows the vehicle's chosen avatar and rebuilds when it changes.
class CarAvatar extends StatelessWidget {
  const CarAvatar({super.key, required this.vehicle, this.size});
  final Vehicle vehicle;
  final double? size;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: CarAvatarStore.instance.changes,
      builder: (context, _, __) {
        final opt = CarAvatarStore.instance.optionFor(vehicle);
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          transitionBuilder:
              (child, a) => ScaleTransition(
                scale: Tween(begin: 0.85, end: 1.0).animate(a),
                child: FadeTransition(opacity: a, child: child),
              ),
          child: Image.asset(
            opt.asset,
            key: ValueKey(opt.id),
            width: size,
            height: size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
          ),
        );
      },
    );
  }
}

/// Bottom sheet that lets the user pick an avatar for [vehicle].
Future<void> showCarAvatarPicker(BuildContext context, Vehicle vehicle) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.background,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      return SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Choose your ride', style: BrandText.display(size: 22)),
                const SizedBox(height: 4),
                Text(
                  'Shown for ${CarAvatarStore.instance.nameFor(vehicle)} across the app',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                ),
                const SizedBox(height: 18),
                ValueListenableBuilder<int>(
                  valueListenable: CarAvatarStore.instance.changes,
                  builder: (context, _, __) {
                    final current =
                        CarAvatarStore.instance.optionFor(vehicle).id;
                    return GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 1.05,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        for (final o in carAvatarOptions)
                          _AvatarTile(
                            option: o,
                            selected: o.id == current,
                            onTap: () async {
                              await CarAvatarStore.instance.set(
                                vehicle.id,
                                o.id,
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _AvatarTile extends StatelessWidget {
  const _AvatarTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });
  final CarAvatarOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color:
              selected
                  ? AppColors.brandTeal.withValues(alpha: 0.16)
                  : AppColors.cardFill,
          border: Border.all(
            color: selected ? AppColors.brandTealSoft : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: [
            Expanded(child: Image.asset(option.asset, fit: BoxFit.contain)),
            const SizedBox(height: 6),
            Text(
              option.label,
              style: TextStyle(
                color: selected ? AppColors.text : AppColors.textMuted,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Vehicle name that updates when the user renames it.
class VehicleName extends StatelessWidget {
  const VehicleName(
    this.vehicle, {
    super.key,
    this.style,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign,
  });
  final Vehicle vehicle;
  final TextStyle? style;
  final int maxLines;
  final TextOverflow overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: CarAvatarStore.instance.changes,
    builder:
        (_, __, ___) => Text(
          CarAvatarStore.instance.nameFor(vehicle),
          maxLines: maxLines,
          overflow: overflow,
          textAlign: textAlign,
          style: style,
        ),
  );
}

/// Bottom sheet to give the vehicle a name.
Future<void> showRenameVehicle(BuildContext context, Vehicle vehicle) async {
  final controller = TextEditingController(
    text:
        CarAvatarStore.instance.nameFor(vehicle) == 'My car'
            ? ''
            : CarAvatarStore.instance.nameFor(vehicle),
  );
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      void save() {
        CarAvatarStore.instance.setName(vehicle.id, controller.text);
        Navigator.pop(ctx);
      }

      return Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Name your car', style: BrandText.display(size: 24)),
            const SizedBox(height: 6),
            Text(
              vehicle.formattedRegistration,
              style: TextStyle(
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: 24,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(hintText: 'e.g. Wagon R'),
              onSubmitted: (_) => save(),
            ),
            const SizedBox(height: 8),
            BrandButton(label: 'Save', onPressed: save),
          ],
        ),
      );
    },
  );
}
