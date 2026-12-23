import 'package:app_settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

class NoInternetScreen extends StatelessWidget {
  final VoidCallback? onRetry;

  const NoInternetScreen({
    super.key,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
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
              // 1. Full-Bleed Butter-Yellow Hero Zone with Custom Offline Illustration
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
                      'assets/icons/Glossy no internet connection icon.png',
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
                        'No Internet Connection',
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
                        'We couldn’t connect to the internet. Please check your Wi-Fi or mobile network connection and try again.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          color: const Color(0xFF6B6A75),
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w500,
                          height: 1.45,
                        ),
                      ),

                      SizedBox(height: 24.h),

                      // Info Card: Connection Offline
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
                                Icons.wifi_off_rounded,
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
                                    'Connection Offline',
                                    style: GoogleFonts.plusJakartaSans(
                                      color: const Color(0xFF451010),
                                      fontSize: 13.5.sp,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  SizedBox(height: 2.h),
                                  Text(
                                    'Please ensure mobile data or Wi-Fi is active',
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

                      // Primary Dark Charcoal Button (Retry or Open Settings)
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          if (onRetry != null) {
                            onRetry!();
                          } else {
                            AppSettings.openAppSettings(type: AppSettingsType.wireless);
                          }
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
                                onRetry != null ? Icons.refresh_rounded : Icons.wifi_find_rounded,
                                color: const Color(0xFFFFCC00),
                                size: 20.sp,
                              ),
                              SizedBox(width: 8.w),
                              Text(
                                onRetry != null ? 'Retry Connection' : 'Open Settings',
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

                      if (onRetry != null) ...[
                        SizedBox(height: 12.h),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            AppSettings.openAppSettings(type: AppSettingsType.wireless);
                          },
                          child: Container(
                            height: 48.h,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFDF9),
                              borderRadius: BorderRadius.circular(24.r),
                              border: Border.all(
                                color: const Color(0xFFEDE6DA),
                                width: 1,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'Open Network Settings',
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF451010),
                                fontSize: 13.5.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],

                      SizedBox(height: 8.h),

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
    );
  }
}

// ---------------------------------------------------------------------------
// CUSTOM VECTOR ILLUSTRATION FOR NO INTERNET SCREEN
// ---------------------------------------------------------------------------
class _WarmNoInternetPainter extends CustomPainter {
  const _WarmNoInternetPainter();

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
      Rect.fromCenter(center: Offset(cx, h * 0.87), width: w * 0.50, height: 12),
      Paint()..color = const Color(0xFF451010).withValues(alpha: 0.08),
    );

    // 3. Wi-Fi Waves Arcs
    final wavePaint = Paint()
      ..color = const Color(0xFF451010)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;

    final origin = Offset(cx, cy + 32);
    canvas.drawArc(
      Rect.fromCenter(center: origin, width: 98, height: 98),
      -2.38,
      1.62,
      false,
      wavePaint,
    );
    canvas.drawArc(
      Rect.fromCenter(center: origin, width: 64, height: 64),
      -2.38,
      1.62,
      false,
      wavePaint,
    );
    canvas.drawArc(
      Rect.fromCenter(center: origin, width: 32, height: 32),
      -2.38,
      1.62,
      false,
      wavePaint,
    );
    canvas.drawCircle(origin, 5.5, Paint()..color = const Color(0xFF451010));

    // 4. Diagonal Blush Slash Badge (Top-Right)
    final badgeCenter = Offset(cx + 34, cy - 26);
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

    // 5. Decorative Dots & Plus Sparkle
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
    final sy = h * 0.48;
    canvas.drawLine(Offset(sx - 6, sy), Offset(sx + 6, sy), sparklePaint);
    canvas.drawLine(Offset(sx, sy - 6), Offset(sx, sy + 6), sparklePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
