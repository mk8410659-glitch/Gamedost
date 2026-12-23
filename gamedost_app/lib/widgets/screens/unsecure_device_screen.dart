import 'package:app_settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/device_integrity_service.dart';
import '../../services/launch_url.dart';
import '../../services/security_service.dart';
import '../common/custom_toast.dart';

class UnsecureDeviceScreen extends HookWidget {
  final SecurityStatus status;
  final VoidCallback? onSecurityPassed;

  const UnsecureDeviceScreen({
    super.key,
    this.status = const SecurityStatus(isRooted: true),
    this.onSecurityPassed,
  });

  @override
  Widget build(BuildContext context) {
    final currentStatus = useState<SecurityStatus>(status);
    final isChecking = useState<bool>(false);
    final lifecycleState = useAppLifecycleState();

    // 🔄 Re-check security status
    final performSecurityCheck = useCallback(() async {
      if (isChecking.value) return;
      isChecking.value = true;
      try {
        final updated = await SecurityService.checkSecurity();
        currentStatus.value = updated;
        if (updated.isSecure && onSecurityPassed != null) {
          onSecurityPassed!();
        }
      } catch (_) {
      } finally {
        isChecking.value = false;
      }
    }, [onSecurityPassed]);

    // Auto re-check when user returns to app from settings or uninstaller
    useValueChanged<AppLifecycleState?, void>(lifecycleState, (_, __) {
      if (lifecycleState == AppLifecycleState.resumed) {
        performSecurityCheck();
      }
    });

    final sec = currentStatus.value;
    final isBanned = sec.isBannedAppInstalled;
    final isDev = sec.isDevModeEnabled;

    final String headline = isBanned
        ? 'Cloning App Detected!'
        : (isDev ? 'Developer Mode Detected!' : 'Unsecure Device Detected!');

    final String subtitle = isBanned
        ? 'Please uninstall "${sec.detectedBannedAppName ?? 'the unauthorized cloner app'}" to continue using Game Dost. Multi-accounts, dual spaces, and cloners are strictly prohibited.'
        : (isDev
            ? 'Developer Options or USB Debugging is active on your device. Please turn it off in device settings to continue.'
            : 'Your device does not meet our security policy. Rooted devices, emulators, or virtual spaces are not supported.');

    final Color heroBg = isBanned ? const Color(0xFFFCE2E7) : const Color(0xFFFFF8E1);
    final Color primaryBtnColor = isBanned ? const Color(0xFFD6354B) : const Color(0xFF451010);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        SystemNavigator.pop();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: Colors.white,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: const Color(0xFFFAF6F0),
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Full-Bleed Hero Zone with Custom Security Illustration
                Container(
                  color: heroBg,
                  padding: EdgeInsets.fromLTRB(
                    24.w,
                    MediaQuery.of(context).padding.top + 48.h,
                    24.w,
                    50.h,
                  ),
                  child: Center(
                    child: SizedBox(
                      width: 190.w,
                      height: 170.h,
                      child: Image.asset(
                        'assets/icons/Unsecured Device Warning Icon.png',
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                      ),
                    ),
                  ),
                ),

                // 2. Overlapping White Content Sheet
                Transform.translate(
                  offset: Offset(0, -24.h),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(28.r),
                        topRight: Radius.circular(28.r),
                      ),
                    ),
                    padding: EdgeInsets.fromLTRB(22.w, 28.h, 22.w, 24.h),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          headline,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF451010),
                            fontSize: 23.sp,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),

                        SizedBox(height: 10.h),

                        Text(
                          subtitle,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF6B6A75),
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w500,
                            height: 1.45,
                          ),
                        ),

                        SizedBox(height: 22.h),

                        // Detected Banned App Detail Card OR General Policy Card
                        if (isBanned && sec.detectedBannedPackage != null) ...[
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.all(14.w),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFCE2E7),
                              borderRadius: BorderRadius.circular(18.r),
                              border: Border.all(
                                color: const Color(0xFFF5B7C1),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 42.w,
                                  height: 42.w,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.delete_forever_rounded,
                                    color: const Color(0xFFD6354B),
                                    size: 22.sp,
                                  ),
                                ),
                                SizedBox(width: 12.w),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        sec.detectedBannedAppName ?? 'Cloner App',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF451010),
                                          fontSize: 14.sp,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      SizedBox(height: 2.h),
                                      Text(
                                        sec.detectedBannedPackage ?? '',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFFD6354B),
                                          fontSize: 11.5.sp,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: 20.h),
                        ] else ...[
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 14.h),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFDF9),
                              borderRadius: BorderRadius.circular(18.r),
                              border: Border.all(
                                color: const Color(0xFFEDE6DA),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 42.w,
                                  height: 42.w,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF8E1),
                                    borderRadius: BorderRadius.circular(13.r),
                                    border: Border.all(
                                      color: const Color(0xFFFFCC00),
                                      width: 1,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.gpp_bad_rounded,
                                    color: const Color(0xFFD97706),
                                    size: 21.sp,
                                  ),
                                ),
                                SizedBox(width: 12.w),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Security Policy Enforcement',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF451010),
                                          fontSize: 13.5.sp,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      SizedBox(height: 2.h),
                                      Text(
                                        isDev
                                            ? 'Turn off Developer Options in settings'
                                            : 'Standard authentic device required',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF6B6A75),
                                          fontSize: 11.5.sp,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: 24.h),
                        ],

                        // Primary Action Button
                        GestureDetector(
                          onTap: () async {
                            HapticFeedback.lightImpact();
                            if (isBanned && sec.detectedBannedPackage != null) {
                              final opened = await DeviceIntegrityService.openPlayStore(sec.detectedBannedPackage!);
                              if (!opened && context.mounted) {
                                final uninstalled = await DeviceIntegrityService.uninstallApp(sec.detectedBannedPackage!);
                                if (!uninstalled && context.mounted) {
                                  CustomToast.showToast(context, msg: 'Please uninstall from app settings');
                                  await AppSettings.openAppSettings(type: AppSettingsType.settings);
                                }
                              }
                            } else if (isDev) {
                              await AppSettings.openAppSettings(type: AppSettingsType.developer);
                            } else {
                              await LaunchUrl.openSupportMail(
                                context: context,
                                subject: 'Device Security Issue - Game Dost',
                              );
                            }
                          },
                          child: Container(
                            height: 54.h,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: primaryBtnColor,
                              borderRadius: BorderRadius.circular(27.r),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  isBanned
                                      ? Icons.shop_two_rounded
                                      : (isDev ? Icons.settings_rounded : Icons.support_agent_rounded),
                                  color: isBanned ? Colors.white : const Color(0xFFFFCC00),
                                  size: 20.sp,
                                ),
                                SizedBox(width: 8.w),
                                Text(
                                  isBanned
                                      ? 'UNINSTALL ON PLAY STORE'
                                      : (isDev ? 'OPEN DEV SETTINGS' : 'CONTACT SUPPORT'),
                                  style: GoogleFonts.plusJakartaSans(
                                    color: Colors.white,
                                    fontSize: 14.sp,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        SizedBox(height: 12.h),

                        // Secondary Re-check Button
                        GestureDetector(
                          onTap: performSecurityCheck,
                          child: Container(
                            height: 50.h,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFDF9),
                              borderRadius: BorderRadius.circular(25.r),
                              border: Border.all(
                                color: const Color(0xFFEDE6DA),
                                width: 1,
                              ),
                            ),
                            child: Center(
                              child: isChecking.value
                                  ? SizedBox(
                                      width: 20.w,
                                      height: 20.w,
                                      child: const CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Color(0xFF451010),
                                      ),
                                    )
                                  : Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.refresh_rounded,
                                          color: const Color(0xFF451010),
                                          size: 19.sp,
                                        ),
                                        SizedBox(width: 6.w),
                                        Text(
                                          'Re-check Security Status',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFF451010),
                                            fontSize: 14.sp,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ),

                        SizedBox(height: 8.h),

                        // Close Application Button
                        TextButton(
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            SystemNavigator.pop();
                          },
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
                          ),
                          child: Text(
                            'Close Application',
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
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// CUSTOM VECTOR ILLUSTRATION FOR UNSECURE DEVICE SCREEN
// ---------------------------------------------------------------------------
class _WarmUnsecureDevicePainter extends CustomPainter {
  final bool isBanned;
  const _WarmUnsecureDevicePainter({required this.isBanned});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;

    // 1. Soft Background Halos
    canvas.drawCircle(
      Offset(cx, cy + 4),
      w * 0.42,
      Paint()
        ..color = (isBanned ? const Color(0xFFF5B7C1) : const Color(0xFFFFCC00))
            .withValues(alpha: 0.48),
    );
    canvas.drawCircle(
      Offset(cx, cy + 4),
      w * 0.32,
      Paint()..color = Colors.white.withValues(alpha: 0.72),
    );

    // 2. Soft Ground Shadow
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, h * 0.87), width: w * 0.46, height: 12),
      Paint()..color = const Color(0xFF451010).withValues(alpha: 0.08),
    );

    // 3. Phone Body
    final phoneRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy), width: 72, height: 112),
      const Radius.circular(16),
    );
    canvas.drawRRect(phoneRect, Paint()..color = Colors.white);
    canvas.drawRRect(
      phoneRect,
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2,
    );

    // Phone screen inner fill
    final screenRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy), width: 58, height: 84),
      const Radius.circular(8),
    );
    canvas.drawRRect(screenRect, Paint()..color = const Color(0xFFFFFDF9));

    // Top speaker notch
    canvas.drawLine(
      Offset(cx - 8, cy - 49),
      Offset(cx + 8, cy - 49),
      Paint()
        ..color = const Color(0xFF451010)
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    // Home indicator dot
    canvas.drawCircle(
      Offset(cx, cy + 48.5),
      2.6,
      Paint()..color = const Color(0xFF451010),
    );

    // Warning triangle on screen
    final triPath = Path()
      ..moveTo(cx, cy - 18)
      ..lineTo(cx + 18, cy + 14)
      ..lineTo(cx - 18, cy + 14)
      ..close();
    canvas.drawPath(
      triPath,
      Paint()..color = isBanned ? const Color(0xFFFCE2E7) : const Color(0xFFFFCC00),
    );
    canvas.drawPath(
      triPath,
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeJoin = StrokeJoin.round,
    );

    // Exclamation inside triangle
    canvas.drawLine(
      Offset(cx, cy - 6),
      Offset(cx, cy + 4),
      Paint()
        ..color = const Color(0xFF451010)
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      Offset(cx, cy + 9),
      1.8,
      Paint()..color = const Color(0xFF451010),
    );

    // 4. Floating Alert Badge (Top-Right)
    final badgeCenter = Offset(cx + 38, cy - 36);
    canvas.drawCircle(badgeCenter, 20, Paint()..color = const Color(0xFF451010));
    canvas.drawCircle(
      badgeCenter,
      16.5,
      Paint()..color = isBanned ? const Color(0xFFFCE2E7) : const Color(0xFFFFCC00),
    );
    final crossPaint = Paint()
      ..color = isBanned ? const Color(0xFFD6354B) : const Color(0xFF451010)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(badgeCenter.dx - 5.5, badgeCenter.dy - 5.5),
      Offset(badgeCenter.dx + 5.5, badgeCenter.dy + 5.5),
      crossPaint,
    );
    canvas.drawLine(
      Offset(badgeCenter.dx + 5.5, badgeCenter.dy - 5.5),
      Offset(badgeCenter.dx - 5.5, badgeCenter.dy + 5.5),
      crossPaint,
    );

    // 5. Decorative Dots & Plus Sparkle
    final accentColor = isBanned ? const Color(0xFFD6354B) : const Color(0xFFD97706);
    canvas.drawCircle(Offset(w * 0.14, h * 0.24), 5, Paint()..color = accentColor);
    canvas.drawCircle(
      Offset(w * 0.87, h * 0.62),
      4,
      Paint()..color = const Color(0xFF451010).withValues(alpha: 0.7),
    );
    canvas.drawCircle(
      Offset(w * 0.16, h * 0.72),
      3.5,
      Paint()..color = const Color(0xFF451010).withValues(alpha: 0.45),
    );

    final sparklePaint = Paint()
      ..color = accentColor
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    final sx = w * 0.12;
    final sy = h * 0.46;
    canvas.drawLine(Offset(sx - 6, sy), Offset(sx + 6, sy), sparklePaint);
    canvas.drawLine(Offset(sx, sy - 6), Offset(sx, sy + 6), sparklePaint);
  }

  @override
  bool shouldRepaint(covariant _WarmUnsecureDevicePainter oldDelegate) =>
      oldDelegate.isBanned != isBanned;
}
