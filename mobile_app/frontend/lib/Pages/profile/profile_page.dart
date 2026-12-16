import 'dart:io';
import 'package:flutter/material.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:vehnway/services/start_drive_widget.dart';
import 'package:vehnway/core/theme/theme_controller.dart';
import 'package:vehnway/Pages/dashboard/widgets/home_widgets.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_cropper/image_cropper.dart';

import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:vehnway/Providers/user_provider.dart';
import 'package:vehnway/Widgets/avatar.dart';
import 'package:vehnway/services/auth_service.dart';
import 'package:vehnway/Widgets/form_overlay.dart';
import 'package:vehnway/Widgets/custom_dialogs.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/Pages/profile/constants/profile_constants.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/services/supabase/supabase_user_service.dart';

// Constants and Theme
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  // Form controllers for edit user details
  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();

  // Form controllers for edit vehicle details
  final _vehicleModelController = TextEditingController();
  final _registrationController = TextEditingController();
  final _insuranceController = TextEditingController();
  final _pucDateController = TextEditingController();

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _vehicleModelController.dispose();
    _registrationController.dispose();
    _insuranceController.dispose();
    _pucDateController.dispose();
    super.dispose();
  }

  Future<void> _showLogoutDialog(BuildContext context) {
    return showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return CustomConfirmationDialog(
          title: "Confirm Logout",
          content: "Are you sure you want to logout of this account?",
          confirmText: "Logout",
          confirmTextColor: ProfileConstants.deleteRed,
          onConfirm: () {
            Navigator.of(dialogContext).pop();
            _handleLogout();
          },
          titleStyle: ProfileConstants.nameStyle,
          contentStyle: ProfileConstants.labelStyle,
          backgroundColor: ProfileConstants.cardBackground,
        );
      },
    );
  }

  Future<void> _handleLogout() async {
    try {
      // Show loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return CustomLoadingDialog(
            message: 'Logging out...',
            backgroundColor: AppColors.background,
          );
        },
      );

      // Sign out
      await AuthService().signOut();

      // Check if widget is still mounted before using context
      if (mounted) {
        // Close loading dialog
        Navigator.of(context).pop();

        // Navigate to login page
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil("/login", (route) => false);
      }
    } catch (e) {
      // Check if widget is still mounted before using context
      if (mounted) {
        // Close loading dialog if it's open
        Navigator.of(context).pop();

        // Show error message
        CustomSnackBar.showError(context, 'Failed to logout: $e');
      }
    }
  }

  Future<void> _showDeleteAccountDialog(BuildContext context) {
    return showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return CustomConfirmationDialog(
          title: "Confirm deletion",
          content:
              "Are you sure you want to delete your account? This action cannot be undone and all your data will be lost.",
          confirmText: "Delete",
          confirmTextColor: ProfileConstants.deleteRed,
          onConfirm: () {
            Navigator.of(dialogContext).pop();
            _handleDeleteAccount();
          },
          contentStyle: ProfileConstants.labelStyle,
          backgroundColor: ProfileConstants.cardBackground,
        );
      },
    );
  }

  Future<void> _handleDeleteAccount() async {
    final firebaseUser = FirebaseAuth.instance.currentUser;
    if (firebaseUser == null) return;

    final isPasswordUser = firebaseUser.providerData.any(
      (userInfo) => userInfo.providerId == 'password',
    );

    if (isPasswordUser) {
      final passwordController = TextEditingController();
      FormOverlay.show(
        context: context,
        title: 'Confirm Password',
        fields: [
          FormFieldConfig(
            label: 'Password',
            hint: 'Enter your password',
            icon: Icons.lock,
            controller: passwordController,
            isPassword: true,
          ),
        ],
        submitButtonText: 'Verify & Delete',
        onSubmit: () async {
          await AuthService().reauthenticateWithPassword(
            passwordController.text,
          );
          await SupabaseUserService().deleteUser();
          await AuthService().deleteAccount();
        },
        onSuccess: () {
          if (mounted) {
            Navigator.of(
              context,
            ).pushNamedAndRemoveUntil("/login", (route) => false);
            CustomSnackBar.showSuccess(context, 'Account deleted successfully');
          }
        },
        onError: (error) {
          if (mounted) {
            String errorMessage = error.toString();
            if (errorMessage.startsWith('Exception: ')) {
              errorMessage = errorMessage.substring(11);
            }
            CustomSnackBar.showError(context, errorMessage);
          }
        },
      );
    } else {
      try {
        // Show loading dialog for Google Auth
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (BuildContext context) {
            return CustomLoadingDialog(
              message: 'Confirming login...',
              backgroundColor: AppColors.background,
            );
          },
        );

        await AuthService().reauthenticateWithGoogle();

        // 1. Delete from Supabase
        await SupabaseUserService().deleteUser();

        // 2. Delete from Firebase and sign out
        await AuthService().deleteAccount();

        if (mounted) {
          // Close loading dialog
          Navigator.of(context).pop();

          // Navigate to login page
          Navigator.of(
            context,
          ).pushNamedAndRemoveUntil("/login", (route) => false);

          CustomSnackBar.showSuccess(context, 'Account deleted successfully');
        }
      } catch (e) {
        if (mounted) {
          // Close loading dialog if open
          Navigator.of(context).pop();

          String errorMessage = e.toString();
          if (errorMessage.startsWith('Exception: ')) {
            errorMessage = errorMessage.substring(11);
          }

          CustomSnackBar.showError(context, errorMessage);
        }
      }
    }
  }

  Future<void> _pickAndUploadImage() async {
    File? croppedFileToDelete;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );

      if (result != null && result.files.single.path != null) {
        final File file = File(result.files.single.path!);

        // Crop Image
        final croppedFile = await ImageCropper().cropImage(
          sourcePath: file.path,
          uiSettings: [
            AndroidUiSettings(
              toolbarTitle: 'Crop Image',
              toolbarColor: AppColors.background,
              toolbarWidgetColor: Colors.white,
              initAspectRatio: CropAspectRatioPreset.square,
              lockAspectRatio: true,
              aspectRatioPresets: [CropAspectRatioPreset.square],
            ),
            IOSUiSettings(
              title: 'Crop Image',
              aspectRatioLockEnabled: true,
              resetAspectRatioEnabled: false,
              aspectRatioPickerButtonHidden: true,
              rotateButtonsHidden: true,
              rotateClockwiseButtonHidden: true,
            ),
          ],
        );

        if (croppedFile == null) return; // User cancelled cropping

        final File finalFile = File(croppedFile.path);
        croppedFileToDelete = finalFile;

        if (!mounted) return;
        final userProvider = Provider.of<UserProvider>(context, listen: false);
        final user = userProvider.currentUser;

        if (user == null) {
          CustomSnackBar.showError(context, 'User not logged in');
          return;
        }

        // Show loading indicator
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (BuildContext context) {
            return CustomLoadingDialog(
              message: 'Uploading profile picture...',
              backgroundColor: AppColors.background,
            );
          },
        );

        final imageUrl = await SupabaseUserService().uploadProfilePicture(
          finalFile,
          user.firebaseUid,
        );

        await SupabaseUserService().updateUserProfile(
          fullName: user.name,
          username: user.username,
          profilePictureUrl: imageUrl,
        );

        if (mounted) {
          Navigator.of(context).pop();
        }
        await userProvider.refresh();
        if (mounted) {
          CustomSnackBar.showSuccess(
            context,
            'Profile picture updated successfully!',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        // Close loading dialog if open
        Navigator.of(context).maybePop();
        CustomSnackBar.showError(
          context,
          'Failed to update profile picture: $e',
        );
      }
    } finally {
      // Clean up the temporary cropped file
      if (croppedFileToDelete != null) {
        try {
          if (await croppedFileToDelete.exists()) {
            await croppedFileToDelete.delete();
          }
        } catch (e) {
          debugPrint('Failed to clean up temporary file: $e');
        }
      }
    }
  }

  void _showEditUserDetailsOverlay(BuildContext context) {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final user = userProvider.currentUser;

    // Pre-fill controllers with current values
    _nameController.text = user?.name ?? '';
    _usernameController.text = user?.username ?? '';
    _phoneController.text = user?.phone ?? '';
    _addressController.text = user?.address ?? '';

    FormOverlay.show(
      context: context,
      title: 'Edit Profile',
      fields: [
        FormFieldConfig(
          label: 'Name',
          hint: 'Enter your full name',
          icon: Icons.person,
          controller: _nameController,
        ),
        FormFieldConfig(
          label: 'Username',
          hint: 'Enter your username',
          icon: Icons.alternate_email,
          controller: _usernameController,
        ),
        FormFieldConfig(
          label: 'Phone',
          hint: 'Enter your phone number',
          icon: Icons.phone,
          controller: _phoneController,
          isRequired: false,
        ),
        FormFieldConfig(
          label: 'Address',
          hint: 'Enter your address',
          icon: Icons.location_on,
          controller: _addressController,
          isRequired: false,
        ),
      ],
      submitButtonText: 'Update Profile',
      onSubmit: () async {
        final firebaseUser = FirebaseAuth.instance.currentUser;
        if (firebaseUser == null) {
          throw Exception('User not logged in');
        }

        await SupabaseUserService().updateUserProfile(
          fullName: _nameController.text.trim(),
          username: _usernameController.text.trim(),
          phone:
              _phoneController.text.trim().isEmpty
                  ? null
                  : _phoneController.text.trim(),
          address:
              _addressController.text.trim().isEmpty
                  ? null
                  : _addressController.text.trim(),
        );

        // Refresh user data
        await userProvider.refresh();
      },
      onSuccess: () {
        if (mounted) {
          CustomSnackBar.showSuccess(context, 'Profile updated successfully!');
        }
      },
      onError: (error) {
        if (mounted) {
          CustomSnackBar.showError(
            context,
            'Failed to update profile: ${error.toString()}',
          );
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: BrandBackground(
        child: SafeArea(
          child: StarRefreshIndicator(
            onRefresh: () async {
              await Provider.of<UserProvider>(context, listen: false).refresh();
            },
            child: Consumer<UserProvider>(
              builder: (context, userProvider, _) {
                final user = userProvider.currentUser;
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    4,
                    16,
                    MediaQuery.paddingOf(context).bottom + 32,
                  ),
                  children: [
                    // ── Top bar ──────────────────────────────────────────
                    Row(
                      children: [
                        _CircleButton(
                          icon: Icons.arrow_back_ios_new_rounded,
                          onTap: () => Navigator.pop(context),
                        ),
                        Expanded(
                          child: Text(
                            'Profile',
                            textAlign: TextAlign.center,
                            style: BrandText.display(size: 22),
                          ),
                        ),
                        const SizedBox(width: 44),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // ── Identity ─────────────────────────────────────────
                    Center(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Hero(
                            tag: 'profile-avatar',
                            child: Avatar(
                              imageUrl: user?.profilePictureUrl,
                              size: 104,
                            ),
                          ),
                          Positioned(
                            right: -2,
                            bottom: -2,
                            child: Material(
                              shape: const CircleBorder(
                                side: BorderSide(color: Colors.black, width: 3),
                              ),
                              color: AppColors.brandPink,
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: _pickAndUploadImage,
                                child: const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: Icon(
                                    Icons.camera_alt_rounded,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      user?.name ?? 'Guest',
                      textAlign: TextAlign.center,
                      style: BrandText.display(size: 28),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '@${user?.username ?? 'guest'}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: SizedBox(
                        width: 160,
                        child: BrandButton(
                          label: 'Edit profile',
                          icon: Icons.edit_outlined,
                          height: 44,
                          secondary: true,
                          onPressed: () => _showEditUserDetailsOverlay(context),
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    const StatsStrip(),
                    const SizedBox(height: 28),

                    // ── Account ──────────────────────────────────────────
                    const _GroupTitle('Account'),
                    _Group(
                      children: [
                        _Row(
                          icon: Icons.mail_outline_rounded,
                          label: 'Email',
                          value: user?.email ?? 'Not provided',
                        ),
                        _Row(
                          icon: Icons.phone_outlined,
                          label: 'Phone',
                          value: user?.phone ?? 'Not provided',
                          onTap: () => _showEditUserDetailsOverlay(context),
                        ),
                        _Row(
                          icon: Icons.home_outlined,
                          label: 'Address',
                          value: user?.address ?? 'Not provided',
                          onTap: () => _showEditUserDetailsOverlay(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // ── Preferences ──────────────────────────────────────
                    const _GroupTitle('Preferences'),
                    _Group(
                      children: [
                        _Row(
                          icon: Icons.notifications_none_rounded,
                          label: 'Notifications',
                          trailing: Switch(
                            value: false,
                            onChanged:
                                (_) => CustomSnackBar.showInfo(
                                  context,
                                  'Feature not yet implemented',
                                ),
                          ),
                        ),
                        _Row(
                          icon: Icons.dark_mode_outlined,
                          label: 'Dark mode',
                          trailing: Switch(
                            value: !AppColors.isLight,
                            onChanged:
                                (dark) => ThemeController.setLight(!dark),
                          ),
                        ),
                        if (StartDriveWidget.isSupported)
                          _Row(
                            icon: Icons.widgets_outlined,
                            label: 'Add start drive widget',
                            onTap: () async {
                              final shown = await StartDriveWidget.requestPin();
                              if (!shown && context.mounted) {
                                CustomSnackBar.showInfo(
                                  context,
                                  'Long-press your home screen, tap Widgets, then pick vehnWay.',
                                );
                              }
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // ── Session ──────────────────────────────────────────
                    _Group(
                      children: [
                        _Row(
                          icon: Icons.logout_rounded,
                          label: 'Log out',
                          danger: true,
                          onTap: () => _showLogoutDialog(context),
                        ),
                        _Row(
                          icon: Icons.delete_outline_rounded,
                          label: 'Delete account',
                          danger: true,
                          onTap: () => _showDeleteAccountDialog(context),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardFill,
      shape: CircleBorder(side: BorderSide(color: AppColors.border)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Icon(icon, size: 18, color: AppColors.textBody),
        ),
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
      child: Text(
        text,
        style: TextStyle(
          color: AppColors.textMuted,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      radius: 20,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(height: 1, indent: 62, color: AppColors.border),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    this.value,
    this.trailing,
    this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final accent = danger ? AppColors.error : AppColors.lightPurple;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: accent),
            ),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(
                color: danger ? AppColors.error : AppColors.text,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child:
                  value == null
                      ? const SizedBox()
                      : Text(
                        value!,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 14,
                        ),
                      ),
            ),
            if (trailing != null)
              trailing!
            else if (onTap != null)
              Padding(
                padding: EdgeInsets.only(left: 6),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textMuted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
