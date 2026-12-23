import 'package:app_settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

class VpnActiveScreen extends StatelessWidget {
  const VpnActiveScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
                // 1. Full-Bleed Butter-Yellow Hero Zone with Custom VPN Illustration
                Container(
                  color: const Color(0xFFFFF8E1),
                  padding: EdgeInsets.fromLTRB(
                    24.w,
                    MediaQuery.of(context).padding.top + 42.h,
                    24.w,
                    50.h,
                  ),
                  child: Column(
                    children: [
                      // Compact Status Pill
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
                        decoration: BoxDecoration(
                          color: const Color(0xFF451010),
                          borderRadius: BorderRadius.circular(100.r),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7.w,
                              height: 7.w,
                              decoration: const BoxDecoration(
                                color: Color(0xFFFFCC00),
                                shape: BoxShape.circle,
                              ),
                            ),
                            SizedBox(width: 7.w),
                            Text(
                              'VPN DETECTED',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.sp,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                      ),

                      SizedBox(height: 28.h),

                      // Glossy 3D VPN Security Warning Icon
                      SizedBox(
                        width: 190.w,
                        height: 170.h,
                        child: Image.asset(
                          'assets/icons/Glossy VPN Security Warning Icon.png',
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                    ],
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
                          'VPN Detected!',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF451010),
                            fontSize: 24.sp,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),

                        SizedBox(height: 10.h),

                        Text(
                          'You are currently connected to a VPN or proxy service. Please turn off your VPN connection to continue safely.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF6B6A75),
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w500,
                            height: 1.45,
                          ),
                        ),

                        SizedBox(height: 24.h),

                        // Security Policy Info Card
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
                                  Icons.vpn_lock_rounded,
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
                                      'Security Policy',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF451010),
                                        fontSize: 13.5.sp,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(height: 2.h),
                                    Text(
                                      'VPNs & proxies are strictly prohibited',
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

                        SizedBox(height: 28.h),

                        // Dark Charcoal Check Settings Button
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            AppSettings.openAppSettings(type: AppSettingsType.vpn);
                          },
                          child: Container(
                            height: 54.h,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: const Color(0xFF451010),
                              borderRadius: BorderRadius.circular(27.r),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.settings_rounded,
                                  color: const Color(0xFFFFCC00),
                                  size: 20.sp,
                                ),
                                SizedBox(width: 8.w),
                                Text(
                                  'Check Settings',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: Colors.white,
                                    fontSize: 15.sp,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        SizedBox(height: 10.h),

                        // Close App Option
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
// CUSTOM VECTOR ILLUSTRATION FOR VPN DETECTED SCREEN
// ---------------------------------------------------------------------------
class _WarmVpnIllustrationPainter extends CustomPainter {
  const _WarmVpnIllustrationPainter();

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
      Paint()..color = const Color(0xFFFFCC00).withValues(alpha: 0.45),
    );
    canvas.drawCircle(
      Offset(cx, cy + 4),
      w * 0.32,
      Paint()..color = Colors.white.withValues(alpha: 0.72),
    );

    // 2. Soft Ground Shadow
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, h * 0.87), width: w * 0.48, height: 12),
      Paint()..color = const Color(0xFF451010).withValues(alpha: 0.08),
    );

    // 3. Shield Body
    final shieldPath = Path()
      ..moveTo(cx, h * 0.14)
      ..lineTo(cx + w * 0.25, h * 0.24)
      ..lineTo(cx + w * 0.23, h * 0.50)
      ..quadraticBezierTo(cx + w * 0.21, h * 0.72, cx, h * 0.82)
      ..quadraticBezierTo(cx - w * 0.21, h * 0.72, cx - w * 0.23, h * 0.50)
      ..lineTo(cx - w * 0.25, h * 0.24)
      ..close();

    canvas.drawPath(shieldPath, Paint()..color = Colors.white);
    canvas.drawPath(
      shieldPath,
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeJoin = StrokeJoin.round,
    );

    // Inner subtle beige shield trim
    final innerShield = Path()
      ..moveTo(cx, h * 0.20)
      ..lineTo(cx + w * 0.19, h * 0.28)
      ..lineTo(cx + w * 0.17, h * 0.49)
      ..quadraticBezierTo(cx + w * 0.15, h * 0.66, cx, h * 0.74)
      ..quadraticBezierTo(cx - w * 0.15, h * 0.66, cx - w * 0.17, h * 0.49)
      ..lineTo(cx - w * 0.19, h * 0.28)
      ..close();
    canvas.drawPath(innerShield, Paint()..color = const Color(0xFFFFFDF9));

    // 4. Padlock inside Shield
    final shacklePaint = Paint()
      ..color = const Color(0xFF451010)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx, cy - 6), width: 22, height: 22),
      3.14159,
      3.14159,
      false,
      shacklePaint,
    );

    final lockRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy + 8), width: 34, height: 28),
      const Radius.circular(8),
    );
    canvas.drawRRect(lockRect, Paint()..color = const Color(0xFFFFCC00));
    canvas.drawRRect(
      lockRect,
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8,
    );

    // Keyhole
    canvas.drawCircle(
      Offset(cx, cy + 6),
      3.4,
      Paint()..color = const Color(0xFF451010),
    );
    canvas.drawLine(
      Offset(cx, cy + 8),
      Offset(cx, cy + 14),
      Paint()
        ..color = const Color(0xFF451010)
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round,
    );

    // 5. Floating Block Slash Badge (Top-Right)
    final badgeCenter = Offset(cx + w * 0.25, cy - h * 0.22);
    canvas.drawCircle(badgeCenter, 20, Paint()..color = const Color(0xFF451010));
    canvas.drawCircle(badgeCenter, 16.5, Paint()..color = const Color(0xFFFCE2E7));
    final slashPaint = Paint()
      ..color = const Color(0xFFD6354B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(badgeCenter, 8.5, slashPaint);
    canvas.drawLine(
      Offset(badgeCenter.dx - 5.5, badgeCenter.dy - 5.5),
      Offset(badgeCenter.dx + 5.5, badgeCenter.dy + 5.5),
      slashPaint,
    );

    // 6. Decorative Dots & Plus Sparkle
    canvas.drawCircle(
      Offset(w * 0.14, h * 0.26),
      5,
      Paint()..color = const Color(0xFFD97706),
    );
    canvas.drawCircle(
      Offset(w * 0.86, h * 0.62),
      4,
      Paint()..color = const Color(0xFF451010).withValues(alpha: 0.7),
    );
    canvas.drawCircle(
      Offset(w * 0.16, h * 0.72),
      3.5,
      Paint()..color = const Color(0xFF451010).withValues(alpha: 0.45),
    );

    final sparklePaint = Paint()
      ..color = const Color(0xFFD97706)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    final sx = w * 0.12;
    final sy = h * 0.46;
    canvas.drawLine(Offset(sx - 6, sy), Offset(sx + 6, sy), sparklePaint);
    canvas.drawLine(Offset(sx, sy - 6), Offset(sx, sy + 6), sparklePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
