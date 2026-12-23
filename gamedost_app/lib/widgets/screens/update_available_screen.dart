import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../app/b_splash_stage/splash_service.dart';
import '../../services/launch_url.dart';
import '../../utils/constant/constant.dart';

class UpdateAvailableScreen extends StatelessWidget {
  const UpdateAvailableScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final updateMessage = SplashService.updateConfig.message.isNotEmpty
        ? SplashService.updateConfig.message
        : 'A new version of the app is available with latest features and performance improvements. Please update now to continue.';

    final latestVer = SplashService.updateConfig.latestVersion.isNotEmpty
        ? SplashService.updateConfig.latestVersion
        : 'Latest';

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
                // 1. Full-Bleed Butter-Yellow Hero Zone with Custom Update Illustration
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
                      // Glossy 3D Update Alert Icon
                      SizedBox(
                        width: 190.w,
                        height: 170.h,
                        child: Image.asset(
                          'assets/icons/Update Alert Icon.png',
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
                          'New Update Available!',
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
                          updateMessage,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF6B6A75),
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w500,
                            height: 1.45,
                          ),
                        ),

                        SizedBox(height: 24.h),

                        // Info Card 1: New Version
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
                                  Icons.rocket_launch_rounded,
                                  color: const Color(0xFFD97706),
                                  size: 20.sp,
                                ),
                              ),
                              SizedBox(width: 12.w),
                              Expanded(
                                child: Text(
                                  'NEW VERSION',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF6B6A75),
                                    fontSize: 11.sp,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              Container(
                                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10.r),
                                  border: Border.all(
                                    color: const Color(0xFFEDE6DA),
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  'v$latestVer',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF451010),
                                    fontSize: 13.sp,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        SizedBox(height: 12.h),

                        // Info Card 2: Improvements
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
                                  Icons.auto_awesome_rounded,
                                  color: const Color(0xFFD97706),
                                  size: 20.sp,
                                ),
                              ),
                              SizedBox(width: 12.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Exciting New Improvements',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF451010),
                                        fontSize: 13.5.sp,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(height: 2.h),
                                    Text(
                                      'Enhanced performance & latest features',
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

                        // Dark Charcoal Update Now Button
                        GestureDetector(
                          onTap: () async {
                            HapticFeedback.lightImpact();
                            final customUpdateUrl =
                                SplashService.updateConfig.updateUrl.trim();
                            final targetUrl = customUpdateUrl.isNotEmpty
                                ? customUpdateUrl
                                : (AppConst.appBaseUrl + SplashService.packageName);
                            await LaunchUrl.inWeb(
                              context: context,
                              url: targetUrl,
                            );
                            SystemNavigator.pop();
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
                                  Icons.download_rounded,
                                  color: const Color(0xFFFFCC00),
                                  size: 20.sp,
                                ),
                                SizedBox(width: 8.w),
                                Text(
                                  'Update Now',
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
// CUSTOM VECTOR ILLUSTRATION FOR UPDATE AVAILABLE SCREEN
// ---------------------------------------------------------------------------
class _WarmUpdateIllustrationPainter extends CustomPainter {
  const _WarmUpdateIllustrationPainter();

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
      Rect.fromCenter(center: Offset(cx, h * 0.87), width: w * 0.46, height: 12),
      Paint()..color = const Color(0xFF451010).withValues(alpha: 0.08),
    );

    // 3. Rocket Body (Tilted Up-Right)
    canvas.save();
    canvas.translate(cx, cy - 2);
    canvas.rotate(0.55);

    // Flame
    final flamePath = Path()
      ..moveTo(-11, 30)
      ..quadraticBezierTo(0, 58, 11, 30)
      ..close();
    canvas.drawPath(flamePath, Paint()..color = const Color(0xFFEA580C));
    final innerFlame = Path()
      ..moveTo(-6, 30)
      ..quadraticBezierTo(0, 46, 6, 30)
      ..close();
    canvas.drawPath(innerFlame, Paint()..color = const Color(0xFFFFCC00));

    // Left Fin
    final leftFin = Path()
      ..moveTo(-16, 12)
      ..lineTo(-30, 32)
      ..lineTo(-14, 28)
      ..close();
    canvas.drawPath(leftFin, Paint()..color = const Color(0xFFFFCC00));
    canvas.drawPath(
      leftFin,
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeJoin = StrokeJoin.round,
    );

    // Right Fin
    final rightFin = Path()
      ..moveTo(16, 12)
      ..lineTo(30, 32)
      ..lineTo(14, 28)
      ..close();
    canvas.drawPath(rightFin, Paint()..color = const Color(0xFFFFCC00));
    canvas.drawPath(
      rightFin,
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeJoin = StrokeJoin.round,
    );

    // Main Fuselage
    final bodyPath = Path()
      ..moveTo(0, -44)
      ..quadraticBezierTo(22, -20, 17, 28)
      ..lineTo(-17, 28)
      ..quadraticBezierTo(-22, -20, 0, -44)
      ..close();
    canvas.drawPath(bodyPath, Paint()..color = Colors.white);
    canvas.drawPath(
      bodyPath,
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeJoin = StrokeJoin.round,
    );

    // Nose Cone Accent
    final nosePath = Path()
      ..moveTo(0, -42)
      ..quadraticBezierTo(11, -30, 13, -18)
      ..lineTo(-13, -18)
      ..quadraticBezierTo(-11, -30, 0, -42)
      ..close();
    canvas.drawPath(nosePath, Paint()..color = const Color(0xFF451010));

    // Porthole Window
    canvas.drawCircle(const Offset(0, 0), 9.5, Paint()..color = const Color(0xFF451010));
    canvas.drawCircle(const Offset(0, 0), 6.5, Paint()..color = const Color(0xFFE2F6EC));

    canvas.restore();

    // 4. Floating Up-Arrow Badge (Top-Right)
    final badgeCenter = Offset(cx + w * 0.27, cy - h * 0.24);
    canvas.drawCircle(badgeCenter, 20, Paint()..color = const Color(0xFF451010));
    canvas.drawCircle(badgeCenter, 16.5, Paint()..color = const Color(0xFFE2F6EC));
    final arrowPaint = Paint()
      ..color = const Color(0xFF16A34A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(
      Offset(badgeCenter.dx, badgeCenter.dy + 7),
      Offset(badgeCenter.dx, badgeCenter.dy - 6),
      arrowPaint,
    );
    canvas.drawLine(
      Offset(badgeCenter.dx - 5.5, badgeCenter.dy - 1),
      Offset(badgeCenter.dx, badgeCenter.dy - 6.5),
      arrowPaint,
    );
    canvas.drawLine(
      Offset(badgeCenter.dx + 5.5, badgeCenter.dy - 1),
      Offset(badgeCenter.dx, badgeCenter.dy - 6.5),
      arrowPaint,
    );

    // 5. Decorative Dots & Plus Sparkle
    canvas.drawCircle(
      Offset(w * 0.14, h * 0.24),
      5,
      Paint()..color = const Color(0xFFD97706),
    );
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
