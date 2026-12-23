import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/launch_url.dart';

class AccountBlockedScreen extends StatelessWidget {
  const AccountBlockedScreen({super.key, this.blockReason});

  final String? blockReason;

  @override
  Widget build(BuildContext context) {
    final String cleanReason = (blockReason ?? '').trim();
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
                // 1. Full-Bleed Soft Blush Hero Zone with Custom Blocked User Illustration
                Container(
                  color: const Color(0xFFFCE2E7),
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
                        'assets/icons/Locked Account Warning Icon.png',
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
                          'Account Blocked!',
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
                          'Your account has been suspended due to security policy violations or unusual activity. Please contact support to submit an appeal.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF6B6A75),
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w500,
                            height: 1.45,
                          ),
                        ),

                        SizedBox(height: 18.h),

                        if (cleanReason.isNotEmpty) ...[
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 14.h),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF5F6),
                              borderRadius: BorderRadius.circular(18.r),
                              border: Border.all(
                                color: const Color(0xFFF5B7C1),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 40.w,
                                  height: 40.w,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFCE2E7),
                                    borderRadius: BorderRadius.circular(12.r),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.report_problem_rounded,
                                    color: const Color(0xFFD6354B),
                                    size: 20.sp,
                                  ),
                                ),
                                SizedBox(width: 12.w),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Reason',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFFD6354B),
                                          fontSize: 11.5.sp,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                      SizedBox(height: 3.h),
                                      Text(
                                        cleanReason,
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF451010),
                                          fontSize: 13.sp,
                                          fontWeight: FontWeight.w600,
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: 12.h),
                        ],

                        // Info Card: Access Restricted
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
                                  color: const Color(0xFFFCE2E7),
                                  borderRadius: BorderRadius.circular(13.r),
                                  border: Border.all(
                                    color: const Color(0xFFF5B7C1),
                                    width: 1,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.lock_person_rounded,
                                  color: const Color(0xFFD6354B),
                                  size: 21.sp,
                                ),
                              ),
                              SizedBox(width: 12.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Access Restricted',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF451010),
                                        fontSize: 13.5.sp,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(height: 2.h),
                                    Text(
                                      'Reach out to our support team for help',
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

                        // Dark Charcoal Contact Support Button
                        GestureDetector(
                          onTap: () async {
                            HapticFeedback.lightImpact();
                            await LaunchUrl.openSupportContact(
                              context: context,
                              subject: 'Account Blocked Appeal - Game Dost',
                            );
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
                                  Icons.support_agent_rounded,
                                  color: const Color(0xFFFFCC00),
                                  size: 20.sp,
                                ),
                                SizedBox(width: 8.w),
                                Text(
                                  'Contact Support',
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
// CUSTOM VECTOR ILLUSTRATION FOR ACCOUNT BLOCKED SCREEN
// ---------------------------------------------------------------------------
class _WarmAccountBlockedPainter extends CustomPainter {
  const _WarmAccountBlockedPainter();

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
      Paint()..color = const Color(0xFFF5B7C1).withValues(alpha: 0.48),
    );
    canvas.drawCircle(
      Offset(cx, cy + 4),
      w * 0.32,
      Paint()..color = Colors.white.withValues(alpha: 0.78),
    );

    // 2. Soft Ground Shadow
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, h * 0.87), width: w * 0.46, height: 12),
      Paint()..color = const Color(0xFF451010).withValues(alpha: 0.08),
    );

    // 3. Outer User Card Circle
    canvas.drawCircle(Offset(cx, cy), 48, Paint()..color = Colors.white);
    canvas.drawCircle(
      Offset(cx, cy),
      48,
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2,
    );

    // Clip inside circle for silhouette
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: 46)),
    );

    // Shoulders
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 36), width: 64, height: 42),
      Paint()..color = const Color(0xFFFFFDF9),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 36), width: 64, height: 42),
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8,
    );

    // Head
    canvas.drawCircle(Offset(cx, cy - 8), 16, Paint()..color = const Color(0xFFFFFDF9));
    canvas.drawCircle(
      Offset(cx, cy - 8),
      16,
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8,
    );
    canvas.restore();

    // 4. Floating Ban Badge (Bottom-Right)
    final badgeCenter = Offset(cx + 34, cy + 28);
    canvas.drawCircle(badgeCenter, 22, Paint()..color = const Color(0xFF451010));
    canvas.drawCircle(badgeCenter, 18.5, Paint()..color = const Color(0xFFD6354B));
    final banPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(badgeCenter, 9.5, banPaint);
    canvas.drawLine(
      Offset(badgeCenter.dx - 6.5, badgeCenter.dy - 6.5),
      Offset(badgeCenter.dx + 6.5, badgeCenter.dy + 6.5),
      banPaint,
    );

    // 5. Decorative Dots & Plus Sparkle
    canvas.drawCircle(
      Offset(w * 0.14, h * 0.24),
      5,
      Paint()..color = const Color(0xFFD6354B),
    );
    canvas.drawCircle(
      Offset(w * 0.87, h * 0.26),
      4,
      Paint()..color = const Color(0xFF451010).withValues(alpha: 0.65),
    );
    canvas.drawCircle(
      Offset(w * 0.16, h * 0.72),
      3.5,
      Paint()..color = const Color(0xFF451010).withValues(alpha: 0.45),
    );

    final sparklePaint = Paint()
      ..color = const Color(0xFFD6354B)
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
