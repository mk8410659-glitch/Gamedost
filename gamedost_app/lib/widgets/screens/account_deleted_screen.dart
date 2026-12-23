import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/launch_url.dart';

class AccountDeletedScreen extends StatelessWidget {
  const AccountDeletedScreen({super.key});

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
          backgroundColor: Colors.white,
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Full-Bleed Soft Blush Hero Zone with Custom Trash Illustration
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
                      child: const CustomPaint(
                        painter: _WarmAccountDeletedPainter(),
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
                          'Account Deleted',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF262426),
                            fontSize: 24.sp,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),

                        SizedBox(height: 10.h),

                        Text(
                          'This account and all associated user data have been permanently deleted from Game Dost. If you wish to use the app again, please sign up with a new account.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF6B6A75),
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w500,
                            height: 1.45,
                          ),
                        ),

                        SizedBox(height: 24.h),

                        // Info Card: Permanently Removed
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 14.h),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAF6F0),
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
                                  Icons.person_off_rounded,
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
                                      'Permanently Removed',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF262426),
                                        fontSize: 13.5.sp,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(height: 2.h),
                                    Text(
                                      'Reach out to our support team if this was unintentional',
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
                              subject: 'Account Deleted Inquiry - Game Dost',
                            );
                          },
                          child: Container(
                            height: 54.h,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: const Color(0xFF262426),
                              borderRadius: BorderRadius.circular(27.r),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.support_agent_rounded,
                                  color: const Color(0xFFFFE58F),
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
// CUSTOM VECTOR ILLUSTRATION FOR ACCOUNT DELETED SCREEN
// ---------------------------------------------------------------------------
class _WarmAccountDeletedPainter extends CustomPainter {
  const _WarmAccountDeletedPainter();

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
      Paint()..color = const Color(0xFF262426).withValues(alpha: 0.08),
    );

    final stroke = Paint()
      ..color = const Color(0xFF262426)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // 3. Trash Bin Body
    final binPath = Path()
      ..moveTo(cx - 28, cy - 16)
      ..lineTo(cx + 28, cy - 16)
      ..lineTo(cx + 22, cy + 42)
      ..quadraticBezierTo(cx + 21, cy + 48, cx + 14, cy + 48)
      ..lineTo(cx - 14, cy + 48)
      ..quadraticBezierTo(cx - 21, cy + 48, cx - 22, cy + 42)
      ..close();

    canvas.drawPath(binPath, Paint()..color = Colors.white);
    canvas.drawPath(binPath, stroke);

    // Bin vertical ribs
    for (final dx in [-11.0, 0.0, 11.0]) {
      canvas.drawLine(
        Offset(cx + dx, cy - 2),
        Offset(cx + dx * 0.82, cy + 34),
        Paint()
          ..color = const Color(0xFF262426)
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    }

    // 4. Tilted Lid (lifted slightly)
    canvas.save();
    canvas.translate(cx - 6, cy - 26);
    canvas.rotate(-0.18);

    final lidRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 68, height: 12),
      const Radius.circular(6),
    );
    canvas.drawRRect(lidRect, Paint()..color = const Color(0xFFFCE2E7));
    canvas.drawRRect(lidRect, stroke);

    // Handle on top of lid
    final handleRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(0, -10), width: 22, height: 9),
      const Radius.circular(4),
    );
    canvas.drawRRect(handleRect, Paint()..color = Colors.white);
    canvas.drawRRect(handleRect, stroke);
    canvas.restore();

    // 5. Floating Cross Badge (Top-Right)
    final badgeCenter = Offset(cx + 34, cy - 24);
    canvas.drawCircle(badgeCenter, 20, Paint()..color = const Color(0xFF262426));
    canvas.drawCircle(badgeCenter, 16.5, Paint()..color = const Color(0xFFD6354B));
    final crossPaint = Paint()
      ..color = Colors.white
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

    // 6. Decorative Dots & Plus Sparkle
    canvas.drawCircle(
      Offset(w * 0.14, h * 0.28),
      5,
      Paint()..color = const Color(0xFFD6354B),
    );
    canvas.drawCircle(
      Offset(w * 0.86, h * 0.62),
      4,
      Paint()..color = const Color(0xFF262426).withValues(alpha: 0.65),
    );
    canvas.drawCircle(
      Offset(w * 0.16, h * 0.72),
      3.5,
      Paint()..color = const Color(0xFF262426).withValues(alpha: 0.45),
    );

    final sparklePaint = Paint()
      ..color = const Color(0xFFD6354B)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    final sx = w * 0.12;
    final sy = h * 0.50;
    canvas.drawLine(Offset(sx - 6, sy), Offset(sx + 6, sy), sparklePaint);
    canvas.drawLine(Offset(sx, sy - 6), Offset(sx, sy + 6), sparklePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
