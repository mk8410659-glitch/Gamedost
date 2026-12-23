import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../app/b_splash_stage/model.dart';
import '../../app/b_splash_stage/splash_service.dart';
import '../../services/launch_url.dart';
import 'internet_image.dart';

/// Supported Status Popup Types
enum StatusPopupType {
  success,
  failed,
  inProgress,
  warning,
  info,
  permission,
}

/// Universal Status Popup Dialog (Matching Luxury Center-Notched UI with Multi-Type Support)
class CustomStatusPopup extends StatelessWidget {
  const CustomStatusPopup({
    super.key,
    this.type = StatusPopupType.success,
    this.isSuccess,
    this.tag,
    this.title,
    this.message,
    this.customBody,
    this.centerIcon,
    this.orbSize,
    this.primaryButtonText,
    this.primaryButtonColor,
    this.primaryButtonGradient,
    this.primaryBadgeText,
    this.onPrimaryTap,
    this.secondaryButtonText,
    this.onSecondaryTap,
    this.onClose,
  });

  final StatusPopupType type;
  final bool? isSuccess;
  final String? tag;
  final String? title;
  final String? message;
  final Widget? customBody;
  final Widget? centerIcon;
  final double? orbSize;
  final String? primaryButtonText;
  final Color? primaryButtonColor;
  final Gradient? primaryButtonGradient;
  final String? primaryBadgeText;
  final VoidCallback? onPrimaryTap;
  final String? secondaryButtonText;
  final VoidCallback? onSecondaryTap;
  final VoidCallback? onClose;

  StatusPopupType get resolvedType {
    if (isSuccess != null) {
      return isSuccess! ? StatusPopupType.success : StatusPopupType.failed;
    }
    return type;
  }

  /// 1. Static Helper: Universal show
  static Future<T?> show<T>({
    required BuildContext context,
    StatusPopupType type = StatusPopupType.success,
    bool? isSuccess,
    String? tag,
    String? title,
    String? message,
    Widget? customBody,
    Widget? centerIcon,
    double? orbSize,
    String? primaryButtonText,
    Color? primaryButtonColor,
    Gradient? primaryButtonGradient,
    String? primaryBadgeText,
    VoidCallback? onPrimaryTap,
    String? secondaryButtonText,
    VoidCallback? onSecondaryTap,
    VoidCallback? onClose,
    bool isDismissible = true,
  }) {
    if (!context.mounted) return Future.value(null);

    return showModalBottomSheet<T>(
      context: context,
      isDismissible: isDismissible,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      barrierColor: Colors.black.withValues(alpha: 0.70),
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: AnimatedPadding(
            padding: MediaQuery.of(ctx).viewInsets,
            duration: const Duration(milliseconds: 100),
            child: CustomStatusPopup(
              type: type,
              isSuccess: isSuccess,
              tag: tag,
              title: title,
              message: message,
              customBody: customBody,
              centerIcon: centerIcon,
              orbSize: orbSize,
              primaryButtonText: primaryButtonText,
              primaryButtonColor: primaryButtonColor,
              primaryButtonGradient: primaryButtonGradient,
              primaryBadgeText: primaryBadgeText,
              onPrimaryTap: onPrimaryTap,
              secondaryButtonText: secondaryButtonText,
              onSecondaryTap: onSecondaryTap,
              onClose: onClose,
            ),
          ),
        );
      },
    );
  }

  /// 2. Static Shortcut: Success Dialog
  static Future<T?> showSuccess<T>({
    required BuildContext context,
    String? tag = 'Congratulations',
    String title = 'Success!',
    String? message,
    Widget? customBody,
    String primaryButtonText = 'DONE',
    String? primaryBadgeText,
    VoidCallback? onPrimaryTap,
    String? secondaryButtonText,
    VoidCallback? onSecondaryTap,
    VoidCallback? onClose,
    bool isDismissible = true,
  }) {
    return show<T>(
      context: context,
      type: StatusPopupType.success,
      tag: tag,
      title: title,
      message: message,
      customBody: customBody,
      primaryButtonText: primaryButtonText,
      primaryBadgeText: primaryBadgeText,
      onPrimaryTap: onPrimaryTap,
      secondaryButtonText: secondaryButtonText,
      onSecondaryTap: onSecondaryTap,
      onClose: onClose,
      isDismissible: isDismissible,
    );
  }

  /// 3. Static Shortcut: Failed / Incomplete Dialog
  static Future<T?> showFailed<T>({
    required BuildContext context,
    String? tag = 'Oops!',
    String title = 'Failed!',
    String? message,
    Widget? customBody,
    String primaryButtonText = 'TRY LATER',
    VoidCallback? onPrimaryTap,
    String? secondaryButtonText,
    VoidCallback? onSecondaryTap,
    VoidCallback? onClose,
    bool isDismissible = true,
  }) {
    return show<T>(
      context: context,
      type: StatusPopupType.failed,
      tag: tag,
      title: title,
      message: message,
      customBody: customBody,
      primaryButtonText: primaryButtonText,
      onPrimaryTap: onPrimaryTap,
      secondaryButtonText: secondaryButtonText,
      onSecondaryTap: onSecondaryTap,
      onClose: onClose,
      isDismissible: isDismissible,
    );
  }

  /// 4. Static Shortcut: In Progress / Processing / Pending Dialog
  static Future<T?> showInProgress<T>({
    required BuildContext context,
    String? tag = 'Please Wait',
    String title = 'Processing...',
    String? message = 'Your request is in progress. Please check back shortly.',
    Widget? customBody,
    String primaryButtonText = 'GOT IT',
    VoidCallback? onPrimaryTap,
    String? secondaryButtonText,
    VoidCallback? onSecondaryTap,
    VoidCallback? onClose,
    bool isDismissible = true,
  }) {
    return show<T>(
      context: context,
      type: StatusPopupType.inProgress,
      tag: tag,
      title: title,
      message: message,
      customBody: customBody,
      primaryButtonText: primaryButtonText,
      onPrimaryTap: onPrimaryTap,
      secondaryButtonText: secondaryButtonText,
      onSecondaryTap: onSecondaryTap,
      onClose: onClose,
      isDismissible: isDismissible,
    );
  }

  /// 5. Static Shortcut: Coming Soon / Under Development Dialog
  static Future<T?> showComingSoon<T>({
    required BuildContext context,
    String? tag = 'Stay Tuned',
    String title = 'Coming Soon!',
    String? message = 'This feature is currently under active development and will be available very soon.',
    Widget? customBody,
    String primaryButtonText = 'GOT IT',
    VoidCallback? onPrimaryTap,
    String? secondaryButtonText,
    VoidCallback? onSecondaryTap,
    VoidCallback? onClose,
    bool isDismissible = true,
  }) {
    return show<T>(
      context: context,
      type: StatusPopupType.info,
      tag: tag,
      title: title,
      message: message,
      customBody: customBody,
      centerIcon: const Icon(
        Icons.rocket_launch_rounded,
        color: Colors.white,
        size: 34,
      ),
      primaryButtonText: primaryButtonText,
      onPrimaryTap: onPrimaryTap,
      secondaryButtonText: secondaryButtonText,
      onSecondaryTap: onSecondaryTap,
      onClose: onClose,
      isDismissible: isDismissible,
    );
  }

  /// 5. Static Shortcut: Warning / Notice Dialog
  static Future<T?> showWarning<T>({
    required BuildContext context,
    String? tag = 'Attention',
    String title = 'Notice!',
    String? message,
    Widget? customBody,
    String primaryButtonText = 'OK, GOT IT',
    Color? primaryButtonColor,
    VoidCallback? onPrimaryTap,
    String? secondaryButtonText,
    VoidCallback? onSecondaryTap,
    VoidCallback? onClose,
    bool isDismissible = true,
  }) {
    return show<T>(
      context: context,
      type: StatusPopupType.warning,
      tag: tag,
      title: title,
      message: message,
      customBody: customBody,
      primaryButtonText: primaryButtonText,
      primaryButtonColor: primaryButtonColor,
      onPrimaryTap: onPrimaryTap,
      secondaryButtonText: secondaryButtonText,
      onSecondaryTap: onSecondaryTap,
      onClose: onClose,
      isDismissible: isDismissible,
    );
  }

  /// 6. Static Shortcut: Info Dialog
  static Future<T?> showInfo<T>({
    required BuildContext context,
    String? tag = 'Information',
    String title = 'Did you know?',
    String? message,
    Widget? customBody,
    String primaryButtonText = 'UNDERSTOOD',
    VoidCallback? onPrimaryTap,
    String? secondaryButtonText,
    VoidCallback? onSecondaryTap,
    VoidCallback? onClose,
    bool isDismissible = true,
  }) {
    return show<T>(
      context: context,
      type: StatusPopupType.info,
      tag: tag,
      title: title,
      message: message,
      customBody: customBody,
      primaryButtonText: primaryButtonText,
      onPrimaryTap: onPrimaryTap,
      secondaryButtonText: secondaryButtonText,
      onSecondaryTap: onSecondaryTap,
      onClose: onClose,
      isDismissible: isDismissible,
    );
  }

  /// 7. Static Shortcut: App Usage Access Permission Dialog (Warm Pastel UI with Animated Toggle ON Preview)
  static Future<bool> showUsagePermission({
    required BuildContext context,
    required VoidCallback onAllow,
    VoidCallback? onDeny,
  }) async {
    if (!context.mounted) return false;

    bool allowed = false;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.45),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, __) {
        return Center(
          child: Material(
            color: Colors.transparent,
            child: _WarmUsagePermissionDialog(
              onAllow: () {
                allowed = true;
                Navigator.of(ctx).pop();
                onAllow();
              },
              onDeny: () {
                Navigator.of(ctx).pop();
                if (onDeny != null) onDeny();
              },
            ),
          ),
        );
      },
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.9, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );

    return allowed;
  }

  /// Shared Warm Pastel Confirm Dialog used by Logout, Delete Account & Exit popups
  static Future<bool> _showWarmConfirmDialog({
    required BuildContext context,
    required Color bandColor,
    required Color accentColor,
    required Color primaryBtnColor,
    required IconData icon,
    String? tag,
    required String title,
    required String message,
    required String primaryText,
    required String secondaryText,
    VoidCallback? onConfirm,
    VoidCallback? onCancel,
  }) async {
    if (!context.mounted) return false;

    final bool? result = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.45),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, __) {
        return Center(
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: double.infinity,
              constraints: BoxConstraints(maxWidth: 336.w),
              margin: EdgeInsets.symmetric(horizontal: 24.w),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28.r),
                border: Border.all(
                  color: const Color(0xFFEDE6DA),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF451010).withValues(alpha: 0.14),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28.r),
                child: Stack(
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Top Warm Pastel Band
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.fromLTRB(22.w, 26.h, 22.w, 18.h),
                          color: bandColor,
                          child: Column(
                            children: [
                              Container(
                                width: 64.w,
                                height: 64.w,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: accentColor.withValues(alpha: 0.18),
                                      blurRadius: 14,
                                      offset: const Offset(0, 5),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: Icon(
                                    icon,
                                    color: accentColor,
                                    size: 30.sp,
                                  ),
                                ),
                              ),
                              if (tag != null && tag.isNotEmpty) ...[
                                SizedBox(height: 10.h),
                                Container(
                                  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.h),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.9),
                                    borderRadius: BorderRadius.circular(12.r),
                                  ),
                                  child: Text(
                                    tag.toUpperCase(),
                                    style: GoogleFonts.outfit(
                                      color: accentColor,
                                      fontSize: 10.sp,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                              ],
                              SizedBox(height: 10.h),
                              Text(
                                title,
                                textAlign: TextAlign.center,
                                style: GoogleFonts.outfit(
                                  color: const Color(0xFF451010),
                                  fontSize: 20.sp,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Body + Actions
                        Padding(
                          padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 20.h),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                message,
                                textAlign: TextAlign.center,
                                style: GoogleFonts.outfit(
                                  color: const Color(0xFF4B4A52),
                                  fontSize: 13.sp,
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                ),
                              ),
                              SizedBox(height: 20.h),
                              Row(
                                children: [
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        Navigator.of(ctx).pop(false);
                                      },
                                      child: Container(
                                        height: 46.h,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFAF6F0),
                                          borderRadius: BorderRadius.circular(14.r),
                                          border: Border.all(
                                            color: const Color(0xFFEDE6DA),
                                            width: 1,
                                          ),
                                        ),
                                        child: Text(
                                          secondaryText,
                                          style: GoogleFonts.outfit(
                                            color: const Color(0xFF4B4A52),
                                            fontSize: 14.sp,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: 10.w),
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        Navigator.of(ctx).pop(true);
                                      },
                                      child: Container(
                                        height: 46.h,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: primaryBtnColor,
                                          borderRadius: BorderRadius.circular(14.r),
                                        ),
                                        child: Text(
                                          primaryText,
                                          style: GoogleFonts.outfit(
                                            color: Colors.white,
                                            fontSize: 14.sp,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    // Top Right Close Button
                    Positioned(
                      top: 12.h,
                      right: 12.w,
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.of(ctx).pop(false);
                        },
                        child: Container(
                          width: 30.w,
                          height: 30.w,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.9),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFEDE6DA),
                              width: 1,
                            ),
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16.sp,
                            color: const Color(0xFF451010),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (_, anim, __, child) {
        return ScaleTransition(
          scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
          child: FadeTransition(opacity: anim, child: child),
        );
      },
    );

    final bool confirmed = result == true;
    if (confirmed) {
      onConfirm?.call();
    } else {
      onCancel?.call();
    }
    return confirmed;
  }

  /// 8. Static Shortcut: Confirm Logout Dialog
  static Future<bool> showConfirmLogout({
    required BuildContext context,
    VoidCallback? onConfirm,
    VoidCallback? onCancel,
  }) {
    return _showWarmConfirmDialog(
      context: context,
      bandColor: const Color(0xFFFFF8E1),
      accentColor: const Color(0xFFD97706),
      primaryBtnColor: const Color(0xFF451010),
      icon: Icons.logout_rounded,
      title: 'Logout',
      message: 'Are you sure you want to logout from your account?',
      primaryText: 'Logout',
      secondaryText: 'Cancel',
      onConfirm: onConfirm,
      onCancel: onCancel,
    );
  }

  /// 9. Static Shortcut: Confirm Delete Account Dialog
  static Future<bool> showConfirmDeleteAccount({
    required BuildContext context,
    VoidCallback? onConfirm,
    VoidCallback? onCancel,
  }) {
    return _showWarmConfirmDialog(
      context: context,
      bandColor: const Color(0xFFFCE2E7),
      accentColor: const Color(0xFFE11D48),
      primaryBtnColor: const Color(0xFFDC2626),
      icon: Icons.delete_forever_rounded,
      title: 'Delete Account?',
      message:
          'Are you sure you want to permanently delete your account? All progress & balance will be lost.',
      primaryText: 'Delete',
      secondaryText: 'Cancel',
      onConfirm: onConfirm,
      onCancel: onCancel,
    );
  }

  /// 10. Static Shortcut: Exit App Dialog
  static Future<bool> showAppExit({
    required BuildContext context,
    VoidCallback? onExit,
    VoidCallback? onStay,
  }) {
    return _showWarmConfirmDialog(
      context: context,
      bandColor: const Color(0xFFFFF8E1),
      accentColor: const Color(0xFFD97706),
      primaryBtnColor: const Color(0xFF451010),
      icon: Icons.power_settings_new_rounded,
      tag: 'Leaving So Soon?',
      title: 'Exit App?',
      message: 'Are you sure you want to close and exit the application?',
      primaryText: 'Exit Now',
      secondaryText: 'Cancel',
      onConfirm: onExit ?? () => SystemNavigator.pop(),
      onCancel: onStay,
    );
  }

  /// 11. Static Shortcut: Disclaimer & Policy Disclosure Dialog (Warm Pastel UI)
  static Future<bool> showDisclosure(BuildContext context) async {
    if (!context.mounted) return false;

    bool accepted = false;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.45),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, __) {
        return Center(
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: double.infinity,
              constraints: BoxConstraints(maxWidth: 336.w),
              margin: EdgeInsets.symmetric(horizontal: 24.w),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28.r),
                border: Border.all(color: const Color(0xFFFFCC00), width: 1.4),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF451010).withValues(alpha: 0.16),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28.r),
                child: Stack(
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Home-Matched Golden Yellow Top Band
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.fromLTRB(20.w, 28.h, 20.w, 22.h),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFFFFCC00), Color(0xFFFFE58F)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                          child: Center(
                            child: Container(
                              width: 72.w,
                              height: 72.w,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF631818), Color(0xFF451010)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFFFFCC00),
                                  width: 2.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF451010)
                                        .withValues(alpha: 0.22),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.description_rounded,
                                color: const Color(0xFFFFCC00),
                                size: 32.sp,
                              ),
                            ),
                          ),
                        ),

                        // Content & Action Buttons
                        Padding(
                          padding: EdgeInsets.fromLTRB(22.w, 18.h, 22.w, 18.h),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Terms & Conditions',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF451010),
                                  fontSize: 20.sp,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              SizedBox(height: 8.h),
                              Text(
                                'By continuing, you acknowledge that rewards, tasks, and games are strictly intended for entertainment and follow all applicable guidelines.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF6B6A75),
                                  fontSize: 12.5.sp,
                                  fontWeight: FontWeight.w500,
                                  height: 1.45,
                                ),
                              ),
                              SizedBox(height: 14.h),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 14.w,
                                  vertical: 11.h,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFAF6F0),
                                  borderRadius: BorderRadius.circular(14.r),
                                  border: Border.all(
                                    color: const Color(0xFFEADFD5),
                                    width: 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                  children: [
                                    GestureDetector(
                                      onTap: () => LaunchUrl.inWeb(
                                        url: SplashService.urlConfig.privacyPolicy,
                                        context: context,
                                      ),
                                      child: Text(
                                        'Privacy Policy',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF451010),
                                          fontSize: 12.sp,
                                          fontWeight: FontWeight.w700,
                                          decoration: TextDecoration.underline,
                                          decorationColor: const Color(0xFF451010),
                                        ),
                                      ),
                                    ),
                                    Container(
                                      width: 1,
                                      height: 14.h,
                                      color: const Color(0xFFD0C7B9),
                                    ),
                                    GestureDetector(
                                      onTap: () => LaunchUrl.inWeb(
                                        url: SplashService.urlConfig.termsOfService,
                                        context: context,
                                      ),
                                      child: Text(
                                        'Terms of Service',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF451010),
                                          fontSize: 12.sp,
                                          fontWeight: FontWeight.w700,
                                          decoration: TextDecoration.underline,
                                          decorationColor: const Color(0xFF451010),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(height: 18.h),
                              GestureDetector(
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  accepted = true;
                                  Navigator.of(ctx).pop();
                                },
                                child: Container(
                                  height: 50.h,
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFF631818), Color(0xFF451010)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(16.r),
                                    border: Border.all(
                                      color: const Color(0xFFFFCC00),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        'Continue',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: Colors.white,
                                          fontSize: 14.5.sp,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      SizedBox(width: 8.w),
                                      Container(
                                        width: 22.w,
                                        height: 22.w,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFFFCC00),
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Icons.arrow_forward_rounded,
                                          color: const Color(0xFF451010),
                                          size: 13.sp,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              SizedBox(height: 4.h),
                              TextButton(
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  accepted = false;
                                  Navigator.of(ctx).pop();
                                },
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 16.w,
                                    vertical: 6.h,
                                  ),
                                ),
                                child: Text(
                                  'Decline',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF6B6A75),
                                    fontSize: 12.5.sp,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Positioned(
                      top: 12.h,
                      right: 12.w,
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          accepted = false;
                          Navigator.of(ctx).pop();
                        },
                        child: Container(
                          width: 30.w,
                          height: 30.w,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.9),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFEADFD5),
                              width: 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.close_rounded,
                            color: const Color(0xFF451010),
                            size: 16.sp,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (_, anim, __, child) {
        return ScaleTransition(
          scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
          child: FadeTransition(opacity: anim, child: child),
        );
      },
    );

    return accepted;
  }

  static Future<bool> showGuestDisclosure(BuildContext context) async {
    if (!context.mounted) return false;

    bool accepted = false;
    await show<void>(
      context: context,
      type: StatusPopupType.permission,
      tag: null,
      title: 'Guest Account Notice',
      orbSize: 76.w,
      centerIcon: Center(
        child: Container(
          width: 44.w,
          height: 44.w,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF631818), Color(0xFF451010)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
            border: Border.all(
              color: const Color(0xFFFFCC00),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF451010).withValues(alpha: 0.2),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.explore_rounded,
            color: const Color(0xFFFFCC00),
            size: 24.sp,
          ),
        ),
      ),
      customBody: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'A Guest account is only for exploration. Since it is a temporary account, your progress, coins, and rewards are not securely saved and can be lost if you clear app cache, uninstall the app, or change devices.',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              color: const Color(0xFF475569),
              fontSize: 12.5.sp,
              fontWeight: FontWeight.w500,
              height: 1.45,
            ),
          ),
          SizedBox(height: 12.h),
          Text(
            'To securely save your actual data and rewards, we highly recommend signing in with Google.',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              color: const Color(0xFF451010),
              fontSize: 12.5.sp,
              fontWeight: FontWeight.w700,
              height: 1.45,
            ),
          ),
        ],
      ),
      primaryButtonText: 'CONTINUE GUEST',
      onPrimaryTap: () {
        accepted = true;
      },
      secondaryButtonText: 'CANCEL',
      onSecondaryTap: () {
        accepted = false;
      },
      onClose: () {
        accepted = false;
      },
      isDismissible: true,
    );

    return accepted;
  }

  /// 12. Static Shortcut: Welcome Popup Dialog (Clean Warm Pastel UI)
  static Future<void> showWelcomePopup({
    required BuildContext context,
    required WelcomePopupConfig welcomePopup,
    required String userId,
  }) {
    if (!context.mounted) return Future.value(null);

    final bool hasImage = welcomePopup.imageUrl.isNotEmpty;
    final String btnText = welcomePopup.buttonName.isNotEmpty
        ? welcomePopup.buttonName
        : 'Continue';

    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.52),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (dialogCtx, animation, secondaryAnimation) {
        return Center(
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: double.infinity,
              margin: EdgeInsets.symmetric(horizontal: 26.w),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24.r),
                border: Border.all(
                  color: const Color(0xFFFFCC00),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF451010).withValues(alpha: 0.18),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Top Banner Image or Clean Icon Header
                  if (hasImage)
                    Stack(
                      children: [
                        InternetImage(
                          url: welcomePopup.imageUrl,
                          height: 175.h,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                        Positioned(
                          top: 10.h,
                          right: 10.w,
                          child: GestureDetector(
                            onTap: () => Navigator.of(dialogCtx).pop(),
                            child: Container(
                              width: 30.w,
                              height: 30.w,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.close_rounded,
                                color: Colors.white,
                                size: 17.sp,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Container(
                      width: double.infinity,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFFFFCC00), Color(0xFFFFE58F)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                      padding: EdgeInsets.fromLTRB(20.w, 18.h, 20.w, 18.h),
                      child: Stack(
                        children: [
                          Center(
                            child: Column(
                              children: [
                                Container(
                                  width: 56.w,
                                  height: 56.w,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFF631818), Color(0xFF451010)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0xFFFFCC00),
                                      width: 1.8,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF451010).withValues(alpha: 0.2),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.card_giftcard_rounded,
                                    color: const Color(0xFFFFCC00),
                                    size: 28.sp,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Positioned(
                            top: -4.h,
                            right: -4.w,
                            child: GestureDetector(
                              onTap: () => Navigator.of(dialogCtx).pop(),
                              child: Container(
                                width: 30.w,
                                height: 30.w,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFFEADFD5),
                                    width: 1.0,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.close_rounded,
                                  color: const Color(0xFF451010),
                                  size: 16.sp,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Body Content
                  Padding(
                    padding: EdgeInsets.fromLTRB(22.w, 20.h, 22.w, 22.h),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (welcomePopup.title.isNotEmpty) ...[
                          Text(
                            welcomePopup.title,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF451010),
                              fontSize: 19.sp,
                              fontWeight: FontWeight.w800,
                              height: 1.25,
                            ),
                          ),
                          SizedBox(height: 8.h),
                        ],
                        if (welcomePopup.message.isNotEmpty) ...[
                          Text(
                            welcomePopup.message,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF78716C),
                              fontSize: 13.sp,
                              fontWeight: FontWeight.w500,
                              height: 1.45,
                            ),
                          ),
                          SizedBox(height: 20.h),
                        ] else
                          SizedBox(height: 12.h),

                        // Primary Action Button
                        SizedBox(
                          width: double.infinity,
                          height: 46.h,
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.of(dialogCtx).pop();
                              if (welcomePopup.buttonClickUrl.isNotEmpty) {
                                String finalUrl = welcomePopup.buttonClickUrl;
                                if (finalUrl.contains('{UserId}')) {
                                  finalUrl = finalUrl.replaceAll('{UserId}', userId);
                                }
                                if (finalUrl.contains('{userId}')) {
                                  finalUrl = finalUrl.replaceAll('{userId}', userId);
                                }
                                LaunchUrl.inWeb(url: finalUrl, context: context);
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF451010),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              side: const BorderSide(
                                color: Color(0xFFFFCC00),
                                width: 1.4,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14.r),
                              ),
                            ),
                            child: Text(
                              btnText,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13.5.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
      transitionBuilder: (ctx, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  /// 12. Static Shortcut: Finish To Unlock / Instructions Dialog with Steps & Actions
  static Future<T?> showFinishToUnlock<T>({
    required BuildContext context,
    String? tag = 'Super Mission',
    String title = 'Finish To Unlock',
    String? description,
    List<String>? steps,
    String primaryButtonText = 'WATCH AD',
    IconData primaryButtonIcon = Icons.play_circle_fill_rounded,
    VoidCallback? onHowTo,
    Future<void> Function(BuildContext dialogContext)? onWatchAd,
    VoidCallback? onClose,
    bool isDismissible = false,
  }) {
    if (!context.mounted) return Future.value(null);

    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: isDismissible,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.80),
      transitionDuration: const Duration(milliseconds: 360),
      pageBuilder: (dialogContext, anim1, anim2) {
        bool isAdLoading = false;
        return StatefulBuilder(
          builder: (ctx, setStateSheet) {
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding:
                  EdgeInsets.symmetric(horizontal: 22.w, vertical: 24.h),
              child: CustomStatusPopup(
                type: StatusPopupType.success,
                tag: tag,
                title: title,
                orbSize: 76.w,
                centerIcon: Center(
                  child: Container(
                    width: 44.w,
                    height: 44.w,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.28),
                        width: 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.lock_open_rounded,
                      color: Colors.white,
                      size: 22.sp,
                    ),
                  ),
                ),
                customBody: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (description != null && description.isNotEmpty) ...[
                      Text(
                        description,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 12.5.sp,
                          color: const Color(0xFFCBD5E1),
                          fontWeight: FontWeight.w400,
                          height: 1.4,
                        ),
                      ),
                      SizedBox(height: 14.h),
                    ],
                    if (steps != null) ...[
                      for (int i = 0; i < steps.length; i++)
                        _buildStepCard('${i + 1}', steps[i]),
                    ],
                    SizedBox(height: 10.h),
                    Row(
                      children: [
                        // 1. HOW TO ? BUTTON
                        if (onHowTo != null) ...[
                          Expanded(
                            flex: 2,
                            child: _PopScaleButton(
                              onTap: onHowTo,
                              child: Container(
                                height: 48.h,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF140F2D),
                                  borderRadius: BorderRadius.circular(14.r),
                                  border: Border.all(
                                    color: const Color(0xFF8B5CF6)
                                        .withValues(alpha: 0.50),
                                    width: 1.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF7C3AED)
                                          .withValues(alpha: 0.20),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.help_outline_rounded,
                                      color: const Color(0xFFDDD6FE),
                                      size: 16.sp,
                                    ),
                                    SizedBox(width: 5.w),
                                    Text(
                                      'HOW TO ?',
                                      style: GoogleFonts.poppins(
                                        color: const Color(0xFFDDD6FE),
                                        fontSize: 12.5.sp,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: 10.w),
                        ],
                        // 2. WATCH AD BUTTON
                        Expanded(
                          flex: 3,
                          child: _PopScaleButton(
                            onTap: isAdLoading || onWatchAd == null
                                ? () {}
                                : () async {
                                    setStateSheet(() {
                                      isAdLoading = true;
                                    });
                                    try {
                                      await onWatchAd(dialogContext);
                                    } finally {
                                      if (dialogContext.mounted) {
                                        setStateSheet(() {
                                          isAdLoading = false;
                                        });
                                      }
                                    }
                                  },
                            child: Container(
                              width: double.infinity,
                              height: 48.h,
                              decoration: BoxDecoration(
                                color: const Color(0xFF451010),
                                borderRadius: BorderRadius.circular(14.r),
                              ),
                              child: Center(
                                child: isAdLoading
                                    ? SizedBox(
                                        height: 18.w,
                                        width: 18.w,
                                        child: const CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                  Colors.white),
                                        ),
                                      )
                                    : FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Padding(
                                          padding: EdgeInsets.symmetric(
                                              horizontal: 8.w),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                primaryButtonIcon,
                                                color: Colors.white,
                                                size: 18.sp,
                                              ),
                                              SizedBox(width: 6.w),
                                              Text(
                                                primaryButtonText,
                                                style: GoogleFonts.outfit(
                                                  color: Colors.white,
                                                  fontSize: 14.sp,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.4,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                primaryButtonText: '',
                onClose: onClose,
              ),
            );
          },
        );
      },
      transitionBuilder: (ctx, anim, secondaryAnim, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInBack,
        );

        return ScaleTransition(
          alignment: Alignment.center,
          scale: Tween<double>(begin: 0.2, end: 1.0).animate(curved),
          child: FadeTransition(
            opacity: CurvedAnimation(
              parent: anim,
              curve: const Interval(0.0, 0.65, curve: Curves.easeOut),
            ),
            child: child,
          ),
        );
      },
    );
  }

  static Widget _buildStepCard(String index, String title) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 9.h),
      margin: EdgeInsets.only(bottom: 8.h),
      decoration: BoxDecoration(
        color: const Color(0xFF140F2D),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color: const Color(0xFFBA4FFF).withValues(alpha: 0.28),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 24.w,
            height: 24.w,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFA855F7), Color(0xFF7E10C8)],
              ),
              shape: BoxShape.circle,
            ),
            child: Text(
              index,
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: 12.sp,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Text(
              title,
              style: GoogleFonts.poppins(
                color: const Color(0xFFE2E8F0),
                fontSize: 12.sp,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  @override
  Widget build(BuildContext context) {
    final curType = resolvedType;

    // Palette per status type matching user reference image 1-to-1
    final Color iconBgLight;
    final Color iconBgInner;
    final Color iconColor;
    final IconData iconData;
    Color primaryBtnColor;
    final String defaultTag;
    final String defaultTitle;
    final String defaultButtonText;

    switch (curType) {
      case StatusPopupType.success:
        iconBgLight = const Color(0xFFF0FDF4); // Softest green
        iconBgInner = const Color(0xFFDCFCE7); // Light green ring
        iconColor = const Color(0xFF22C55E); // Green checkmark
        iconData = Icons.check_rounded;
        primaryBtnColor = const Color(0xFF451010);
        defaultTag = '';
        defaultTitle = 'Success!';
        defaultButtonText = 'Continue';
        break;

      case StatusPopupType.failed:
        iconBgLight = const Color(0xFFFEF2F2); // Softest red
        iconBgInner = const Color(0xFFFEE2E2); // Light red ring
        iconColor = const Color(0xFFEF4444); // Red cross
        iconData = Icons.close_rounded;
        primaryBtnColor = const Color(0xFF451010);
        defaultTag = '';
        defaultTitle = 'Error!';
        defaultButtonText = 'Try Again';
        break;

      case StatusPopupType.inProgress:
        iconBgLight = const Color(0xFFFFFBEB); // Softest amber
        iconBgInner = const Color(0xFFFEF3C7); // Light amber ring
        iconColor = const Color(0xFFF59E0B);
        iconData = Icons.hourglass_top_rounded;
        primaryBtnColor = const Color(0xFFF59E0B);
        defaultTag = '';
        defaultTitle = 'Processing...';
        defaultButtonText = 'Got It';
        break;

      case StatusPopupType.warning:
        iconBgLight = const Color(0xFFFEF2F2); // Soft pink/red
        iconBgInner = const Color(0xFFFEE2E2);
        iconColor = const Color(0xFFEF4444); // Red warning !
        iconData = Icons.priority_high_rounded;
        primaryBtnColor = const Color(0xFF451010);
        defaultTag = '';
        defaultTitle = 'Confirm Action?';
        defaultButtonText = 'Confirm';
        break;

      case StatusPopupType.info:
      case StatusPopupType.permission:
        iconBgLight = const Color(0xFFFFF8E1);
        iconBgInner = const Color(0xFFFFE58F);
        iconColor = const Color(0xFF451010);
        iconData = Icons.info_outline_rounded;
        primaryBtnColor = const Color(0xFF451010);
        defaultTag = '';
        defaultTitle = 'Notice';
        defaultButtonText = 'Understand';
        break;
    }

    if (primaryButtonColor != null) {
      primaryBtnColor = primaryButtonColor!;
    }

    final effectiveTag = tag ?? defaultTag;
    final effectiveTitle = title ?? defaultTitle;
    final effectiveButtonText = primaryButtonText ?? defaultButtonText;

    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28.r),
        border: Border.all(color: const Color(0xFFFFCC00), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF451010).withValues(alpha: 0.16),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28.r),
        child: Stack(
          children: [
            // Top Right Close (X) Button
            Positioned(
              top: 14.h,
              right: 14.w,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  final navigator = Navigator.of(context);
                  final modalRoute = ModalRoute.of(context);
                  if (onClose != null) {
                    onClose!();
                  }
                  if (navigator.mounted && modalRoute != null && modalRoute.isCurrent && navigator.canPop()) {
                    navigator.pop();
                  }
                },
                child: Container(
                  width: 32.w,
                  height: 32.w,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Colors.transparent,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    size: 20.sp,
                    color: const Color(0xFF94A3B8),
                  ),
                ),
              ),
            ),

            // Content
            Padding(
              padding: EdgeInsets.fromLTRB(20.w, 24.h, 20.w, 20.h + bottomInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // 1. Center Glowing Icon Orb Aura (Matching mockup 1-to-1)
                  centerIcon ??
                      Container(
                        width: orbSize ?? 80.w,
                        height: orbSize ?? 80.w,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: iconBgLight,
                        ),
                        padding: EdgeInsets.all(8.w),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: iconBgInner,
                          ),
                          child: Icon(
                            iconData,
                            color: iconColor,
                            size: 38.sp,
                          ),
                        ),
                      ),

                  SizedBox(height: 16.h),

                  // 2. Tag / Subtitle (if present)
                  if (effectiveTag.isNotEmpty) ...[
                    Text(
                      effectiveTag,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF94A3B8),
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.3,
                      ),
                    ),
                    SizedBox(height: 4.h),
                  ],

                  // 3. Main Title Text
                  Text(
                    effectiveTitle,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(
                      color: const Color(0xFF451010),
                      fontSize: 20.sp,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),

                  // 4. Description Message (if present)
                  if (message != null && message!.isNotEmpty) ...[
                    SizedBox(height: 6.h),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6.w),
                      child: Text(
                        message!,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF64748B),
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w400,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],

                  // 5. Custom Body Widget (if present)
                  if (customBody != null) ...[
                    SizedBox(height: 12.h),
                    customBody!,
                  ],

                  SizedBox(height: 20.h),

                  // 6. Action Buttons Row (Dual Side-by-Side vs Single Full Width)
                  if (secondaryButtonText != null && secondaryButtonText!.isNotEmpty) ...[
                    Row(
                      children: [
                        // Secondary / Cancel Button (White with subtle border)
                        Expanded(
                          child: _PopScaleButton(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              final navigator = Navigator.of(context);
                              final modalRoute = ModalRoute.of(context);
                              if (onSecondaryTap != null) {
                                onSecondaryTap!();
                              }
                              if (navigator.mounted && modalRoute != null && modalRoute.isCurrent && navigator.canPop()) {
                                navigator.pop();
                              }
                            },
                            child: Container(
                              height: 46.h,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14.r),
                                border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
                              ),
                              child: Text(
                                secondaryButtonText!,
                                style: GoogleFonts.outfit(
                                  color: const Color(0xFF64748B),
                                  fontSize: 14.sp,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),

                        SizedBox(width: 12.w),

                        // Primary / Confirm Button (Solid Vibrant Color)
                        Expanded(
                          child: _PopScaleButton(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              final navigator = Navigator.of(context);
                              final modalRoute = ModalRoute.of(context);
                              if (onPrimaryTap != null) {
                                onPrimaryTap!();
                              }
                              if (navigator.mounted && modalRoute != null && modalRoute.isCurrent && navigator.canPop()) {
                                navigator.pop();
                              }
                            },
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  height: 46.h,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: primaryButtonGradient == null ? primaryBtnColor : null,
                                    gradient: primaryButtonGradient,
                                    borderRadius: BorderRadius.circular(14.r),
                                    boxShadow: primaryButtonGradient != null
                                        ? [
                                            BoxShadow(
                                              color: (primaryButtonColor ?? const Color(0xFF451010)).withValues(alpha: 0.3),
                                              blurRadius: 8,
                                              offset: const Offset(0, 3),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Text(
                                    effectiveButtonText,
                                    style: GoogleFonts.outfit(
                                      color: Colors.white,
                                      fontSize: 14.sp,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (primaryBadgeText != null && primaryBadgeText!.isNotEmpty)
                                  Positioned(
                                    top: -7.h,
                                    right: -4.w,
                                    child: Container(
                                      width: 24.w,
                                      height: 24.w,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: const LinearGradient(
                                          colors: [
                                            Color(0xFFFF3B30),
                                            Color(0xFFFF9500),
                                          ],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        border: Border.all(color: Colors.white, width: 2.w),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFFFF3B30).withValues(alpha: 0.45),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Text(
                                        primaryBadgeText!,
                                        style: GoogleFonts.outfit(
                                          color: Colors.white,
                                          fontSize: 10.sp,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else if (effectiveButtonText.isNotEmpty) ...[
                    // Single Full Width Action Button
                    _PopScaleButton(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        final navigator = Navigator.of(context);
                        final modalRoute = ModalRoute.of(context);
                        if (onPrimaryTap != null) {
                          onPrimaryTap!();
                        }
                        if (navigator.mounted && modalRoute != null && modalRoute.isCurrent && navigator.canPop()) {
                          navigator.pop();
                        }
                      },
                      child: Container(
                        width: double.infinity,
                        height: 46.h,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: primaryButtonGradient == null ? primaryBtnColor : null,
                          gradient: primaryButtonGradient,
                          borderRadius: BorderRadius.circular(14.r),
                          boxShadow: primaryButtonGradient != null
                              ? [
                                  BoxShadow(
                                    color: (primaryButtonColor ?? const Color(0xFF451010)).withValues(alpha: 0.3),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        child: Text(
                          effectiveButtonText,
                          style: GoogleFonts.outfit(
                            color: Colors.white,
                            fontSize: 14.5.sp,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PopScaleButton extends StatefulWidget {
  const _PopScaleButton({
    required this.onTap,
    required this.child,
  });

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_PopScaleButton> createState() => _PopScaleButtonState();
}

class _PopScaleButtonState extends State<_PopScaleButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.94).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        HapticFeedback.lightImpact();
        _controller.forward();
      },
      onTapUp: (_) {
        _controller.reverse();
        widget.onTap();
      },
      onTapCancel: () => _controller.reverse(),
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) => Transform.scale(
          scale: _scaleAnimation.value,
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

/// Warm pastel App Usage Access permission dialog with animated toggle ON preview.
class _WarmUsagePermissionDialog extends StatefulWidget {
  const _WarmUsagePermissionDialog({
    required this.onAllow,
    required this.onDeny,
  });

  final VoidCallback onAllow;
  final VoidCallback onDeny;

  @override
  State<_WarmUsagePermissionDialog> createState() =>
      _WarmUsagePermissionDialogState();
}

class _WarmUsagePermissionDialogState extends State<_WarmUsagePermissionDialog> {
  Timer? _loopTimer;
  bool _isToggleOn = false;

  @override
  void initState() {
    super.initState();
    // Flip ON shortly after dialog opens, then gently loop OFF -> ON
    Future.delayed(const Duration(milliseconds: 550), () {
      if (mounted) setState(() => _isToggleOn = true);
    });
    _loopTimer = Timer.periodic(const Duration(milliseconds: 2800), (_) {
      if (!mounted) return;
      setState(() => _isToggleOn = false);
      Future.delayed(const Duration(milliseconds: 650), () {
        if (mounted) setState(() => _isToggleOn = true);
      });
    });
  }

  @override
  void dispose() {
    _loopTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(maxWidth: 336.w),
      margin: EdgeInsets.symmetric(horizontal: 24.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28.r),
        border: Border.all(
          color: const Color(0xFFEDE6DA),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF451010).withValues(alpha: 0.14),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28.r),
        child: Stack(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Home-Matched Golden Yellow Top Band with Animated Toggle Mockup
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(20.w, 28.h, 20.w, 20.h),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFFFFCC00), Color(0xFFFFE58F)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Mini Settings Row Preview
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 14.w,
                          vertical: 12.h,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18.r),
                          border: Border.all(
                            color: const Color(0xFFEDE6DA),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF451010)
                                  .withValues(alpha: 0.06),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38.w,
                              height: 38.w,
                              decoration: BoxDecoration(
                                color: _isToggleOn
                                    ? const Color(0xFFE2F6EC)
                                    : const Color(0xFFFAF6F0),
                                borderRadius: BorderRadius.circular(12.r),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                _isToggleOn
                                    ? Icons.verified_user_rounded
                                    : Icons.shield_outlined,
                                color: _isToggleOn
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFFD97706),
                                size: 20.sp,
                              ),
                            ),
                            SizedBox(width: 11.w),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Usage Access',
                                    style: GoogleFonts.outfit(
                                      color: const Color(0xFF451010),
                                      fontSize: 13.5.sp,
                                      fontWeight: FontWeight.w800,
                                      height: 1.1,
                                    ),
                                  ),
                                  SizedBox(height: 2.h),
                                  AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 220),
                                    child: Text(
                                      _isToggleOn ? 'Allowed ✓' : 'Tap to allow',
                                      key: ValueKey<bool>(_isToggleOn),
                                      style: GoogleFonts.outfit(
                                        color: _isToggleOn
                                            ? const Color(0xFF16A34A)
                                            : const Color(0xFF6B6A75),
                                        fontSize: 11.sp,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // Animated Toggle Switch
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 360),
                              curve: Curves.easeOutCubic,
                              width: 52.w,
                              height: 30.h,
                              padding: EdgeInsets.all(3.w),
                              decoration: BoxDecoration(
                                color: _isToggleOn
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFFE5DFD3),
                                borderRadius: BorderRadius.circular(20.r),
                                boxShadow: _isToggleOn
                                    ? [
                                        BoxShadow(
                                          color: const Color(0xFF16A34A)
                                              .withValues(alpha: 0.35),
                                          blurRadius: 10,
                                          spreadRadius: 1,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: AnimatedAlign(
                                duration: const Duration(milliseconds: 360),
                                curve: Curves.easeOutBack,
                                alignment: _isToggleOn
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Container(
                                  width: 24.h,
                                  height: 24.h,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.14),
                                        blurRadius: 4,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: _isToggleOn
                                      ? Icon(
                                          Icons.check_rounded,
                                          color: const Color(0xFF16A34A),
                                          size: 13.sp,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 10.h),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.touch_app_rounded,
                            color: const Color(0xFF451010),
                            size: 13.sp,
                          ),
                          SizedBox(width: 4.w),
                          Text(
                            'Turn ON the switch in Settings',
                            style: GoogleFonts.outfit(
                              color: const Color(0xFF451010),
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Content & Action Buttons
                Padding(
                  padding: EdgeInsets.fromLTRB(22.w, 18.h, 22.w, 20.h),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Allow App Usage',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF451010),
                          fontSize: 20.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      SizedBox(height: 6.h),
                      Text(
                        'To verify your progress and reward eligibility, please allow usage access permission.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF6B6A75),
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w500,
                          height: 1.4,
                        ),
                      ),
                      SizedBox(height: 20.h),
                      // Full-width dark maroon Allow button
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          widget.onAllow();
                        },
                        child: Container(
                          height: 50.h,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF631818), Color(0xFF451010)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(16.r),
                            border: Border.all(
                              color: const Color(0xFFFFCC00),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF451010)
                                    .withValues(alpha: 0.24),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Allow Permission',
                                style: GoogleFonts.outfit(
                                  color: Colors.white,
                                  fontSize: 14.5.sp,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(width: 8.w),
                              Container(
                                width: 22.w,
                                height: 22.w,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFFFCC00),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.arrow_forward_rounded,
                                  color: const Color(0xFF451010),
                                  size: 13.sp,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: 8.h),
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          widget.onDeny();
                        },
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 16.w,
                            vertical: 6.h,
                          ),
                          child: Text(
                            'Not now',
                            style: GoogleFonts.outfit(
                              color: const Color(0xFF6B6A75),
                              fontSize: 13.sp,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            // Top-right close button
            Positioned(
              top: 10.h,
              right: 10.w,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  widget.onDeny();
                },
                child: Container(
                  width: 30.w,
                  height: 30.w,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.9),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.close_rounded,
                    color: const Color(0xFF451010),
                    size: 17.sp,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
