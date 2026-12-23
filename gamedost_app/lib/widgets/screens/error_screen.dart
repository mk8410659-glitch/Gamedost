import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../utils/routes/routes_import.gr.dart';

Widget getErrorScreen(FlutterErrorDetails errorDetails) {
  return const ErrorScreen();
}

class ErrorScreen extends StatelessWidget {
  const ErrorScreen({super.key});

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
                // 1. Full-Bleed Butter-Yellow Hero Zone with Custom Vector Icon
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
                              'UNEXPECTED ERROR',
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

                      // Glossy 3D Something Went Wrong Icon
                      SizedBox(
                        width: 190.w,
                        height: 170.h,
                        child: Image.asset(
                          'assets/icons/Something Went Wrong.png',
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
                          'Something Went Wrong!',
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
                          'An unexpected error occurred while processing your request. Please try refreshing or restart the app.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF6B6A75),
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w500,
                            height: 1.45,
                          ),
                        ),

                        SizedBox(height: 24.h),

                        // Info Card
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
                                  Icons.bolt_rounded,
                                  color: const Color(0xFFD97706),
                                  size: 22.sp,
                                ),
                              ),
                              SizedBox(width: 12.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Quick Recovery',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF451010),
                                        fontSize: 13.5.sp,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(height: 2.h),
                                    Text(
                                      'Tap refresh to safely reload your session',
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

                        // Dark Charcoal Refresh Action Button
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            AutoRouter.of(context).replaceAll([const SplashScreenRoute()]);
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
                                  Icons.refresh_rounded,
                                  color: const Color(0xFFFFCC00),
                                  size: 20.sp,
                                ),
                                SizedBox(width: 8.w),
                                Text(
                                  'Refresh Application',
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
// CUSTOM VECTOR ILLUSTRATION FOR ERROR SCREEN
// ---------------------------------------------------------------------------
class _WarmErrorIllustrationPainter extends CustomPainter {
  const _WarmErrorIllustrationPainter();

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
      Rect.fromCenter(center: Offset(cx, h * 0.87), width: w * 0.56, height: 12),
      Paint()..color = const Color(0xFF451010).withValues(alpha: 0.08),
    );

    // 3. Tilted App Window Card
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(-0.07);

    final cardRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w * 0.66, height: h * 0.56),
      const Radius.circular(18),
    );
    canvas.drawRRect(cardRect, Paint()..color = Colors.white);
    canvas.drawRRect(
      cardRect,
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2,
    );

    // Header Bar inside Card
    final headerPath = Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(-w * 0.33, -h * 0.28, w * 0.66, h * 0.14),
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
        ),
      );
    canvas.drawPath(headerPath, Paint()..color = const Color(0xFFFFFDF9));

    // Three window dots
    final dotColors = [
      const Color(0xFFEF4444),
      const Color(0xFFF59E0B),
      const Color(0xFF22C55E),
    ];
    for (int i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(-w * 0.23 + i * 12, -h * 0.21),
        3.5,
        Paint()..color = dotColors[i],
      );
    }

    // Header separator line
    canvas.drawLine(
      Offset(-w * 0.33, -h * 0.14),
      Offset(w * 0.33, -h * 0.14),
      Paint()
        ..color = const Color(0xFF451010)
        ..strokeWidth = 2.0,
    );

    // Sad/Oops Eyes (X  X) inside card
    final eyePaint = Paint()
      ..color = const Color(0xFF451010)
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    // Left X
    canvas.drawLine(Offset(-22, -4), Offset(-12, 6), eyePaint);
    canvas.drawLine(Offset(-12, -4), Offset(-22, 6), eyePaint);
    // Right X
    canvas.drawLine(Offset(12, -4), Offset(22, 6), eyePaint);
    canvas.drawLine(Offset(22, -4), Offset(12, 6), eyePaint);

    // Wavy Oops Mouth
    final mouthPath = Path()
      ..moveTo(-14, 22)
      ..quadraticBezierTo(-7, 15, 0, 22)
      ..quadraticBezierTo(7, 29, 14, 22);
    canvas.drawPath(
      mouthPath,
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );

    canvas.restore();

    // 4. Floating Amber Warning Badge (Top-Right of card)
    final badgeCenter = Offset(cx + w * 0.28, cy - h * 0.24);
    canvas.drawCircle(badgeCenter, 22, Paint()..color = const Color(0xFF451010));
    canvas.drawCircle(badgeCenter, 18.5, Paint()..color = const Color(0xFFFFCC00));

    // Exclamation mark inside badge
    final exclPaint = Paint()
      ..color = const Color(0xFF451010)
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(badgeCenter.dx, badgeCenter.dy - 8),
      Offset(badgeCenter.dx, badgeCenter.dy + 2),
      exclPaint,
    );
    canvas.drawCircle(
      Offset(badgeCenter.dx, badgeCenter.dy + 8.5),
      2.2,
      Paint()..color = const Color(0xFF451010),
    );

    // 5. Decorative Floating Accent Dots & Plus Sparkle
    canvas.drawCircle(
      Offset(w * 0.14, h * 0.24),
      5,
      Paint()..color = const Color(0xFFD97706),
    );
    canvas.drawCircle(
      Offset(w * 0.87, h * 0.60),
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
    final sy = h * 0.44;
    canvas.drawLine(Offset(sx - 6, sy), Offset(sx + 6, sy), sparklePaint);
    canvas.drawLine(Offset(sx, sy - 6), Offset(sx, sy + 6), sparklePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
