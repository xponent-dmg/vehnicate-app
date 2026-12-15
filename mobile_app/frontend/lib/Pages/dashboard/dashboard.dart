import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/car_avatar.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/utils/ist_date_time.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Pages/onboarding/permissions_page.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/Widgets/glass_lite_container.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/Pages/dashboard/widgets/start_card.dart';
import 'package:vehnway/Pages/dashboard/widgets/home_widgets.dart';
import 'package:vehnway/utils/vehicle_type_helper.dart';
import 'package:vehnway/utils/vehicle_validation.dart';

// ─── Page ────────────────────────────────────────────────────────────────────

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: StarRefreshIndicator(
          onRefresh: () async {
            await Future.wait([
              Provider.of<UserProvider>(context, listen: false).refresh(),
              Provider.of<VehicleProvider>(context, listen: false).refresh(),
            ]);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StartCard(
                  onSwap: () => _showVehicleSelectionSheet(context),
                  onAddVehicle: () => _showAddVehicleOverlay(context),
                ),
                const SizedBox(height: 18),
                const _HomeStats(),
                const SizedBox(height: 26),
                SectionHeader(
                  'Recent drives',
                  action: 'View all',
                  onAction: () => Navigator.pushNamed(context, '/analyze'),
                ),
                const _RecentDrives(),
                const SizedBox(height: 16),
                const PermissionsWidget(compact: true),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── Add vehicle overlay ────────────────────────────────────────────────────

  void _showAddVehicleOverlay(BuildContext context) {
    String selectedType = 'sedan';
    String selectedFuelType = 'Petrol';
    bool isSubmitting = false;
    final formKey = GlobalKey<FormState>();
    final messenger = ScaffoldMessenger.of(context);
    final successColor = Theme.of(context).primaryColor;

    // Reuse these controllers if they are not disposed
    final vehicleNameController = TextEditingController();
    final registrationController = TextEditingController();
    final mileageController = TextEditingController();

    showGeneralDialog(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, anim1, anim2) {
        return StatefulBuilder(
          builder: (context, setState) {
            return Center(
              child: Dialog(
                backgroundColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                child: GlassLiteContainer(
                  backgroundColor: AppColors.darkBackground,
                  borderRadius: BorderRadius.circular(20),
                  hasBorder: true,
                  hasShadow: true,
                  padding: const EdgeInsets.all(24),
                  width: double.infinity,
                  child: SingleChildScrollView(
                    child: Form(
                      key: formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Add Vehicle',
                                style: TextStyle(
                                  color: AppColors.text,
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (!isSubmitting)
                                IconButton(
                                  icon: Icon(
                                    Icons.close,
                                    color: AppColors.ink.withValues(alpha: 0.7),
                                  ),
                                  onPressed: () {
                                    Navigator.pop(context);
                                  },
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          // Name
                          _buildCustomTextField(
                            context,
                            'Name',
                            'My Car',
                            Icons.edit,
                            vehicleNameController,
                            isRequired: false,
                          ),
                          const SizedBox(height: 16),
                          // Type Dropdown
                          Text(
                            'Vehicle Type *',
                            style: TextStyle(
                              color: AppColors.ink.withValues(alpha: 0.7),
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ButtonTheme(
                            alignedDropdown: true,
                            child: DropdownButtonFormField<String>(
                              value: selectedType,
                              isExpanded: true,
                              dropdownColor: AppColors.surface,
                              borderRadius: BorderRadius.circular(16),
                              icon: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: AppColors.ink.withValues(alpha: 0.7),
                              ),
                              elevation: 4,
                              style: TextStyle(
                                color: AppColors.text,
                                fontSize: 14,
                              ),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: AppColors.surface,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide.none,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide.none,
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide(
                                    color: Theme.of(context).primaryColor,
                                    width: 2,
                                  ),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                              ),
                              items:
                                  VehicleTypeHelper.types
                                      .map(
                                        (type) => DropdownMenuItem(
                                          value: type,
                                          child: Row(
                                            children: [
                                              Icon(
                                                VehicleTypeHelper.getIcon(type),
                                                size: 18,
                                                color: AppColors.ink.withValues(
                                                  alpha: 0.7,
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Text(
                                                VehicleTypeHelper.formatName(
                                                  type,
                                                ),
                                                style: TextStyle(
                                                  color: AppColors.text,
                                                  fontSize: 14,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      )
                                      .toList(),
                              selectedItemBuilder: (context) {
                                return VehicleTypeHelper.types
                                    .map(
                                      (type) => Row(
                                        children: [
                                          Icon(
                                            VehicleTypeHelper.getIcon(type),
                                            color:
                                                Theme.of(context).primaryColor,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              VehicleTypeHelper.formatName(
                                                type,
                                              ),
                                              style: TextStyle(
                                                color: AppColors.text,
                                                fontSize: 14,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                    .toList();
                              },
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => selectedType = val);
                                }
                              },
                            ),
                          ),
                          const SizedBox(height: 16),
                          // Fuel Type Dropdown
                          Text(
                            'Fuel Type *',
                            style: TextStyle(
                              color: AppColors.ink.withValues(alpha: 0.7),
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ButtonTheme(
                            alignedDropdown: true,
                            child: DropdownButtonFormField<String>(
                              value: selectedFuelType,
                              isExpanded: true,
                              dropdownColor: AppColors.surface,
                              borderRadius: BorderRadius.circular(16),
                              icon: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: AppColors.ink.withValues(alpha: 0.7),
                              ),
                              elevation: 4,
                              style: TextStyle(
                                color: AppColors.text,
                                fontSize: 14,
                              ),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: AppColors.surface,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide.none,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide.none,
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide(
                                    color: Theme.of(context).primaryColor,
                                    width: 2,
                                  ),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                              ),
                              items:
                                  ['Petrol', 'Diesel', 'CNG', 'Electric']
                                      .map(
                                        (type) => DropdownMenuItem(
                                          value: type,
                                          child: Text(
                                            type,
                                            style: TextStyle(
                                              color: AppColors.text,
                                              fontSize: 14,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => selectedFuelType = val);
                                }
                              },
                            ),
                          ),
                          const SizedBox(height: 16),
                          // Registration
                          _buildCustomTextField(
                            context,
                            'Registration Number',
                            'KA01AB1234',
                            Icons.confirmation_number,
                            registrationController,
                            validator: registrationNumberValidator,
                          ),
                          const SizedBox(height: 16),
                          // Average Mileage
                          _buildCustomTextField(
                            context,
                            'Average Mileage',
                            '15',
                            Icons.speed,
                            mileageController,
                            suffixText:
                                selectedFuelType == 'Electric'
                                    ? 'km/kWh'
                                    : 'km/L',
                            isNumber: true,
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed:
                                  isSubmitting
                                      ? null
                                      : () async {
                                        if (!formKey.currentState!.validate()) {
                                          return;
                                        }
                                        setState(() => isSubmitting = true);
                                        var submitted = false;
                                        try {
                                          await Provider.of<VehicleProvider>(
                                            context,
                                            listen: false,
                                          ).addVehicle(
                                            model:
                                                vehicleNameController.text
                                                    .trim(),
                                            registration:
                                                registrationController.text
                                                    .trim()
                                                    .toUpperCase(),
                                            vehicleType: selectedType,
                                            fuelType:
                                                selectedFuelType.toLowerCase(),
                                            averageMileage: double.tryParse(
                                              mileageController.text.trim(),
                                            ),
                                          );
                                          if (context.mounted) {
                                            submitted = true;
                                            Navigator.pop(context);
                                            messenger.showSnackBar(
                                              SnackBar(
                                                content: const Text(
                                                  'Vehicle added successfully!',
                                                ),
                                                backgroundColor: successColor,
                                              ),
                                            );
                                          }
                                        } catch (e) {
                                          if (context.mounted) {
                                            messenger.showSnackBar(
                                              SnackBar(
                                                content: Text('Failed: $e'),
                                                backgroundColor: Colors.red,
                                              ),
                                            );
                                          }
                                        } finally {
                                          if (!submitted && context.mounted) {
                                            setState(
                                              () => isSubmitting = false,
                                            );
                                          }
                                        }
                                      },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Theme.of(context).primaryColor,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child:
                                  isSubmitting
                                      ? SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          color: AppColors.text,
                                          strokeWidth: 2,
                                        ),
                                      )
                                      : Text(
                                        'Add Vehicle',
                                        style: TextStyle(
                                          color: AppColors.text,
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildCustomTextField(
    BuildContext context,
    String label,
    String hint,
    IconData icon,
    TextEditingController controller, {
    String? suffixText,
    bool isNumber = false,
    bool isRequired = true,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isRequired ? '$label *' : label,
          style: TextStyle(
            color: AppColors.ink.withValues(alpha: 0.7),
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          style: TextStyle(color: AppColors.text),
          keyboardType:
              isNumber
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : TextInputType.text,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: AppColors.ink.withValues(alpha: 0.24)),
            prefixIcon: Icon(
              icon,
              color: Theme.of(context).primaryColor,
              size: 20,
            ),
            suffixText: suffixText,
            suffixStyle: TextStyle(color: AppColors.ink.withValues(alpha: 0.7)),
            filled: true,
            fillColor: AppColors.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: Theme.of(context).primaryColor,
                width: 2,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.red, width: 1),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
          ),
          validator:
              validator ??
              (value) =>
                  isRequired && (value == null || value.trim().isEmpty)
                      ? 'Required'
                      : null,
        ),
      ],
    );
  }

  // ─── Vehicle selection bottom sheet ────────────────────────────────────────

  void _showVehicleSelectionSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return SafeArea(
          top: false,
          child: GlassLiteContainer(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(24),
              topRight: Radius.circular(24),
            ),
            backgroundColor: AppColors.background,
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            child: Consumer<VehicleProvider>(
              builder: (context, vehicleProvider, child) {
                final vehicles = vehicleProvider.vehicles;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(bottom: 16.0, left: 8.0),
                      child: Text(
                        'Select Vehicle',
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (vehicles.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16.0),
                        child: Center(
                          child: Text(
                            'No vehicles available',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ),
                      )
                    else
                      Wrap(
                        children:
                            vehicles.map((vehicle) {
                              final isSelected =
                                  vehicle.id ==
                                  vehicleProvider.selectedVehicle?.id;
                              return InkWell(
                                onTap: () {
                                  vehicleProvider.selectVehicle(vehicle);
                                  Navigator.pop(context);
                                },
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color:
                                        isSelected
                                            ? Theme.of(
                                              context,
                                            ).primaryColor.withOpacity(0.2)
                                            : Colors.transparent,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color:
                                          isSelected
                                              ? Theme.of(context).primaryColor
                                              : AppColors.ink.withValues(
                                                alpha: 0.12,
                                              ),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.directions_car,
                                        color: AppColors.ink.withValues(
                                          alpha: 0.7,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            VehicleName(
                                              vehicle,
                                              style: TextStyle(
                                                color: AppColors.text,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 16,
                                              ),
                                            ),
                                            Text(
                                              vehicle.formattedRegistration,
                                              style: TextStyle(
                                                color: AppColors.ink.withValues(
                                                  alpha: 0.54,
                                                ),
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isSelected)
                                        Icon(
                                          Icons.check_circle,
                                          color: Theme.of(context).primaryColor,
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                      ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

// ─── Home sections ───────────────────────────────────────────────────────────

class _HomeStats extends StatelessWidget {
  const _HomeStats();

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>().currentUser;
    final drives = context.watch<VehicleProvider>().drives;
    final recent = drives.take(14).toList().reversed.toList();
    final recentKm = recent.fold<double>(0, (a, d) => a + d.distance);

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: StatTile(
                icon: Icons.route_rounded,
                label: 'Distance',
                value: (user?.distance ?? 0).toStringAsFixed(0),
                unit: 'km',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatTile(
                icon: Icons.directions_car_filled_outlined,
                label: 'Drives',
                value: '${drives.length}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GlassCard(
          radius: 22,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.bar_chart_rounded,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    'Recent distance',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Last ${recent.length} drives',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    recentKm.toStringAsFixed(1),
                    style: BrandText.metric(size: 40),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'km',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 14),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              PillBarChart(
                values:
                    recent.isEmpty
                        ? List.filled(14, 0)
                        : [
                          ...List.filled(14 - recent.length, 0.0),
                          ...recent.map((d) => d.distance),
                        ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: StatTile(
                icon: Icons.water_drop_outlined,
                iconColor: AppColors.heroPink,
                label: 'Liquid Ellar',
                value: '${user?.liquidEllar ?? 0}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatTile(
                icon: Icons.ac_unit_rounded,
                iconColor: AppColors.lightPurple,
                label: 'Frozen Ellar',
                value: '${user?.frozenEllar ?? 0}',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RecentDrives extends StatelessWidget {
  const _RecentDrives();

  @override
  Widget build(BuildContext context) {
    final drives = context.watch<VehicleProvider>().drives.take(3).toList();
    if (drives.isEmpty) {
      return GlassCard(
        radius: 20,
        padding: EdgeInsets.all(18),
        child: Text(
          'No drives yet. Tap the play button to start one.',
          style: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
        ),
      );
    }
    return Column(
      children: [
        for (final d in drives) ...[
          GlassCard(
            radius: 20,
            padding: const EdgeInsets.all(14),
            onTap:
                () => Navigator.pushNamed(
                  context,
                  '/drive-details',
                  arguments: d,
                ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.ink.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.route_rounded,
                    color: AppColors.textBody,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${d.distance.toStringAsFixed(1)} km drive',
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${d.roadDefects} road defects · ${d.duration.inMinutes} min',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  DateFormat('d MMM').format(d.startTime.toIst()),
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
