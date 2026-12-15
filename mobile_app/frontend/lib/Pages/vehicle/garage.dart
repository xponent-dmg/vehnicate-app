import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/car_avatar.dart';
import 'package:vehnway/Widgets/glass_lite_container.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:provider/provider.dart';
import 'package:vehnway/Providers/vehicle_provider.dart';
import 'package:vehnway/models/vehicle_model.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/Widgets/vehicle_location_text.dart';
import 'package:vehnway/services/supabase/supabase_vehicle_service.dart';
import 'package:vehnway/utils/vehicle_type_helper.dart';
import 'package:vehnway/utils/vehicle_validation.dart';

class GaragePage extends StatefulWidget {
  const GaragePage({super.key});
  @override
  State<GaragePage> createState() => GaragePageState();
}

class GaragePageState extends State<GaragePage> {
  final _vehicleModelController = TextEditingController();
  final _registrationController = TextEditingController();
  final _insuranceController = TextEditingController();
  final _pucDateController = TextEditingController();

  @override
  void dispose() {
    _vehicleModelController.dispose();
    _registrationController.dispose();
    _insuranceController.dispose();
    _pucDateController.dispose();
    super.dispose();
  }

  void showAddVehicleOverlay(BuildContext context) {
    String selectedType = 'sedan';
    String selectedFuelType = 'Petrol';
    bool isSubmitting = false;
    final formKey = GlobalKey<FormState>();
    final messenger = ScaffoldMessenger.of(context);
    final successColor = Theme.of(context).primaryColor;

    // Reuse these controllers if they are not disposed
    final vehicleModelController = TextEditingController();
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
                          _buildCustomTextField(
                            context,
                            'Model',
                            'e.g. Honda City',
                            Icons.directions_car,
                            vehicleModelController,
                            isRequired: true,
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
                                if (val != null)
                                  setState(() => selectedType = val);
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
                                if (val != null)
                                  setState(() => selectedFuelType = val);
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
                                        if (!formKey.currentState!.validate())
                                          return;
                                        setState(() => isSubmitting = true);
                                        var submitted = false;
                                        try {
                                          await SupabaseVehicleService()
                                              .createVehicle(
                                                model:
                                                    vehicleModelController.text
                                                        .trim(),
                                                registration:
                                                    registrationController.text
                                                        .trim()
                                                        .toUpperCase(),
                                                vehicleType: selectedType,
                                                fuelType:
                                                    selectedFuelType
                                                        .toLowerCase(),
                                                averageMileage: double.tryParse(
                                                  mileageController.text.trim(),
                                                ),
                                              );
                                          if (context.mounted) {
                                            await Provider.of<VehicleProvider>(
                                              context,
                                              listen: false,
                                            ).refresh();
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
                                          if (context.mounted)
                                            messenger.showSnackBar(
                                              SnackBar(
                                                content: Text('Failed: $e'),
                                                backgroundColor: Colors.red,
                                              ),
                                            );
                                        } finally {
                                          if (!submitted && context.mounted)
                                            setState(
                                              () => isSubmitting = false,
                                            );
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

  @override
  Widget build(BuildContext context) {
    return Consumer<VehicleProvider>(
      builder: (context, vehicleProvider, child) {
        return Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: StarRefreshIndicator(
              onRefresh: () async {
                await vehicleProvider.refresh();
              },
              child: _buildVehicleList(vehicleProvider),
            ),
          ),
        );
      },
    );
  }

  Widget _buildVehicleList(VehicleProvider vehicleProvider) {
    final vehicles = vehicleProvider.vehicles;

    if (vehicles.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final bottomNavigationOffset =
              MediaQuery.of(context).padding.bottom + 104.0;
          final visibleHeight = (constraints.maxHeight - bottomNavigationOffset)
              .clamp(0.0, constraints.maxHeight);

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            children: [
              SizedBox(
                height: visibleHeight,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.directions_car_filled_rounded,
                        color: AppColors.ink.withValues(alpha: 0.54),
                        size: 42,
                      ),
                      SizedBox(height: 14),
                      Text(
                        'Add your first car',
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Your garage will appear here once you add a vehicle.',
                        style: TextStyle(
                          color: AppColors.ink.withValues(alpha: 0.7),
                          fontSize: 14,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 10),
      itemCount: vehicles.length,
      itemBuilder: (context, index) {
        return _buildVehicleCard(vehicles[index]);
      },
    );
  }

  Widget _buildVehicleCard(Vehicle vehicle) {
    return GlassLiteContainer(
      margin: const EdgeInsets.only(bottom: 20),
      height: 150,
      backgroundColor: AppColors.darkGreyBackground,
      borderRadius: BorderRadius.circular(24),
      onTap: () {
        Navigator.pushNamed(context, "/vehicle-details", arguments: vehicle);
      },
      child: Stack(
        children: [
          // Content Row
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                // Car Image Area
                Hero(
                  tag: 'vehicle_image_${vehicle.id}',
                  child: SizedBox(
                    width: 110,
                    height: 100,
                    child: CarAvatar(vehicle: vehicle),
                  ),
                ),
                const SizedBox(width: 16),
                // Details Column
                Expanded(
                  flex: 5,
                  child: Padding(
                    padding: EdgeInsets.only(top: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: [
                        VehicleName(
                          vehicle,
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          vehicle.formattedRegistration,
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 13),
                        Row(
                          children: [
                            Icon(
                              Icons.location_on,
                              size: 13,
                              color: AppColors.buttonBlue,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: VehicleLocationText(
                                vehicleId: vehicle.id,
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // "Arrow"
          Positioned(
            right: 25,
            bottom: 60,

            child: Icon(
              Icons.arrow_right_rounded,
              color: AppColors.textMuted,
              size: 30,
            ),
          ),
        ],
      ),
    );
  }
}
