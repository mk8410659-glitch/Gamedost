import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../app/b_splash_stage/splash_service.dart';
import '../../services/launch_url.dart';
import '../../utils/constant/constant.dart';
import '../../utils/helper/helper.dart';

class UnderMaintenanceScreen extends StatelessWidget {
  const UnderMaintenanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final endTime = SplashService.maintenanceConfig.completedAt.toMaintenanceTime;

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
                // 1. Full-Bleed Butter-Yellow Hero Zone with Custom Maintenance Illustration
                Container(
                  color: const Color(0xFFFFF8E1),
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
                        'assets/icons/Maintenance Screen.png',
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
                          'We’ll Be Back Soon!',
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
                          'Our system is under scheduled maintenance to bring you a faster and smoother experience.\nPlease check back shortly.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF6B6A75),
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w500,
                            height: 1.45,
                          ),
                        ),

                        SizedBox(height: 24.h),

                        // Info Card 1: Estimated Time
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
                                  Icons.timer_outlined,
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
                                      'ESTIMATED TIME',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF6B6A75),
                                        fontSize: 10.5.sp,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                    SizedBox(height: 2.h),
                                    Text(
                                      endTime.isNotEmpty ? endTime : '30–60 Minutes',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF451010),
                                        fontSize: 14.sp,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        SizedBox(height: 12.h),

                        // Info Card 2: Patience Notice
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
                                  Icons.verified_user_rounded,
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
                                      'Thank you for your patience!',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF451010),
                                        fontSize: 13.5.sp,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(height: 2.h),
                                    Text(
                                      'We are working hard to serve you better.',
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

                        // Dark Charcoal Join Telegram Button
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            final link = SplashService.urlConfig.telegramLink.isNotEmpty
                                ? SplashService.urlConfig.telegramLink
                                : (AppConst.telegramLink.isNotEmpty
                                    ? AppConst.telegramLink
                                    : 'https://t.me/gamedost');
                            LaunchUrl.inWeb(url: link, context: context);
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
                                Container(
                                  width: 26.w,
                                  height: 26.w,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Image.asset(
                                    'assets/icons/telegram.png',
                                    width: 15.w,
                                    height: 15.w,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                                SizedBox(width: 10.w),
                                Text(
                                  'Join Telegram Channel',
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

                        SizedBox(height: 12.h),

                        // Warm Beige Outline "Try Later" Button
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            SystemNavigator.pop();
                          },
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
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.sync_rounded,
                                  color: const Color(0xFF451010),
                                  size: 18.sp,
                                ),
                                SizedBox(width: 8.w),
                                Text(
                                  'Try Later',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF451010),
                                    fontSize: 14.5.sp,
                                    fontWeight: FontWeight.w700,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// CUSTOM VECTOR ILLUSTRATION FOR MAINTENANCE SCREEN
// ---------------------------------------------------------------------------
class _WarmMaintenanceIllustrationPainter extends CustomPainter {
  const _WarmMaintenanceIllustrationPainter();

  void _drawGear(
    Canvas canvas,
    Offset center,
    double outerR,
    double innerR,
    int teeth,
    Color fill,
  ) {
    final path = Path();
    const double pi = 3.14159265359;
    final step = (2 * pi) / teeth;

    for (int i = 0; i < teeth; i++) {
      final a0 = i * step;
      final a1 = a0 + step * 0.22;
      final a2 = a0 + step * 0.34;
      final a3 = a0 + step * 0.66;
      final a4 = a0 + step * 0.78;

      final p0 = Offset(center.dx + innerR * _cos(a0), center.dy + innerR * _sin(a0));
      final p1 = Offset(center.dx + innerR * _cos(a1), center.dy + innerR * _sin(a1));
      final p2 = Offset(center.dx + outerR * _cos(a2), center.dy + outerR * _sin(a2));
      final p3 = Offset(center.dx + outerR * _cos(a3), center.dy + outerR * _sin(a3));
      final p4 = Offset(center.dx + innerR * _cos(a4), center.dy + innerR * _sin(a4));

      if (i == 0) {
        path.moveTo(p0.dx, p0.dy);
      } else {
        path.lineTo(p0.dx, p0.dy);
      }
      path.lineTo(p1.dx, p1.dy);
      path.lineTo(p2.dx, p2.dy);
      path.lineTo(p3.dx, p3.dy);
      path.lineTo(p4.dx, p4.dy);
    }
    path.close();

    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(center, innerR * 0.42, Paint()..color = const Color(0xFF451010));
    canvas.drawCircle(center, innerR * 0.26, Paint()..color = Colors.white);
  }

  double _cos(double rad) {
    // Taylor series approximation sufficient for 8-tooth gear
    double x = rad;
    const twoPi = 6.28318530718;
    const pi = 3.14159265359;
    while (x > pi) {
      x -= twoPi;
    }
    while (x < -pi) {
      x += twoPi;
    }
    final x2 = x * x;
    return 1 - x2 / 2 + (x2 * x2) / 24 - (x2 * x2 * x2) / 720;
  }

  double _sin(double rad) => _cos(rad - 1.57079632679);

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
      Rect.fromCenter(center: Offset(cx, h * 0.87), width: w * 0.52, height: 12),
      Paint()..color = const Color(0xFF451010).withValues(alpha: 0.08),
    );

    // 3. Large White Gear (Center-Left)
    _drawGear(canvas, Offset(cx - 14, cy + 8), 44, 34, 8, Colors.white);

    // 4. Small Butter-Yellow Gear (Top-Right)
    _drawGear(canvas, Offset(cx + 34, cy - 22), 27, 20, 7, const Color(0xFFFFCC00));

    // 5. Floating Wrench Badge (Bottom-Right)
    final badgeCenter = Offset(cx + 36, cy + 28);
    canvas.drawCircle(badgeCenter, 20, Paint()..color = const Color(0xFF451010));
    canvas.drawCircle(badgeCenter, 16.5, Paint()..color = const Color(0xFFE2F6EC));
    final wrenchPaint = Paint()
      ..color = const Color(0xFF16A34A)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(badgeCenter.dx - 6, badgeCenter.dy + 6),
      Offset(badgeCenter.dx + 5, badgeCenter.dy - 5),
      wrenchPaint,
    );
    canvas.drawCircle(
      Offset(badgeCenter.dx + 5.5, badgeCenter.dy - 5.5),
      3.5,
      Paint()..color = const Color(0xFF16A34A),
    );

    // 6. Decorative Dots & Plus Sparkle
    canvas.drawCircle(
      Offset(w * 0.14, h * 0.24),
      5,
      Paint()..color = const Color(0xFFD97706),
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
    final sx = w * 0.14;
    final sy = h * 0.44;
    canvas.drawLine(Offset(sx - 6, sy), Offset(sx + 6, sy), sparklePaint);
    canvas.drawLine(Offset(sx, sy - 6), Offset(sx, sy + 6), sparklePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
