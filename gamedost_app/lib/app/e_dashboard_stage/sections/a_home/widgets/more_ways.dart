// ignore_for_file: unused_element_parameter
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../../services/ad_manager.dart';
import '../../../../../utils/constant/constant.dart';
import '../../../../../utils/routes/routes_import.gr.dart';
import '../../../../../widgets/common/custom_status_popup.dart';
import '../../../../b_splash_stage/splash_service.dart';

class MoreWaysSection extends StatelessWidget {
  const MoreWaysSection({
    super.key,
    required this.userId,
    required this.email,
    required this.country,
    required this.currentIndex,
  });

  final String userId;
  final String email;
  final String country;
  final ValueNotifier<int> currentIndex;

  @override
  Widget build(BuildContext context) {
    final bool hideRead = SplashService.isScreenHidden('readAndEarn') || SplashService.isScreenHidden('readTask');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header: "More Ways" matching new warm pastel Home theme
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 14.w),
          child: Row(
            children: [
              Container(
                width: 24.w,
                height: 24.w,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF631818), Color(0xFF451010)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(7.r),
                  border: Border.all(
                    color: const Color(0xFFFFCC00),
                    width: 1.3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF451010).withValues(alpha: 0.2),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(
                    Icons.explore_rounded,
                    color: const Color(0xFFFFCC00),
                    size: 14.5.sp,
                  ),
                ),
              ),
              SizedBox(width: 10.w),
              Text(
                'More Ways',
                maxLines: 1,
                softWrap: false,
                style: GoogleFonts.outfit(
                  color: const Color(0xFF262426),
                  fontSize: 18.sp,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),

        SizedBox(height: 12.h),

        // Vertical List of Soft Pastel Cards matching Our More Apps theme
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 14.w),
          child: Column(
            children: [
              // 1. Quick Reads (Read Task)
              if (!hideRead) ...[
                _buildListItemCard(
                  context: context,
                  title: 'Read Articles',
                  subtitle: 'Read articles & get coins',
                  iconPath: 'assets/icons/Glossy 3D Learning Rewards Icon.png',
                  fallbackIcon: Icons.menu_book_rounded,
                  themeColor: const Color(0xFF0EA5E9), // Soft Sky Blue
                  onTap: () {
                    HapticFeedback.lightImpact();
                    if (!SplashService.isScreenEnabled('readTask') && !SplashService.isScreenEnabled('readAndEarn')) {
                      CustomStatusPopup.showComingSoon(
                        context: context,
                        title: 'Read Articles Coming Soon!',
                        message: 'Read Articles feature is currently under active development and will be available very soon.',
                      );
                      return;
                    }
                    AdManager().handleButtonClickAd(
                      context: context,
                      isButtonEnabled: AdKeys.isReadArticleCardClickAdEnabled,
                      onProceed: () {
                        if (!context.mounted) return;
                        AutoRouter.of(context).push(
                          ReadTskScreenRoute(
                            userId: userId,
                          ),
                        );
                      },
                    );
                  },
                ),
                SizedBox(height: 8.h),
              ],

              // 3. Invite Friends
              _buildListItemCard(
                context: context,
                title: 'Invite Friends',
                subtitle: 'Invite your friends & get coins per referral!',
                iconPath: 'assets/icons/Refer and Earn Cartoon Promo.png',
                fallbackIcon: Icons.group_add_rounded,
                themeColor: const Color(0xFF10B981), // Soft Emerald Green
                onTap: () {
                  HapticFeedback.lightImpact();
                  currentIndex.value = 1;
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildListItemCard({
    required BuildContext context,
    required String title,
    required String subtitle,
    required String iconPath,
    required IconData fallbackIcon,
    required Color themeColor,
    required VoidCallback onTap,
  }) {
    final bgColor = Color.lerp(Colors.white, themeColor, 0.12)!;

    return _PopScaleButton(
      scaleDown: 0.97,
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22.r),
        child: Container(
          height: 86.h,
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF631818), Color(0xFF451010)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(22.r),
          ),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                left: -24.w,
                top: -18.h,
                bottom: -18.h,
                child: Image.asset(
                  'assets/icons/Ellipse 92.png',
                  width: 124.w,
                  fit: BoxFit.fill,
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
                child: Row(
                  children: [
            // Left: Direct Large Icon (No white box behind)
            SizedBox(
              width: 76.w,
              height: 76.w,
              child: Image.asset(
                iconPath,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Icon(
                  fallbackIcon,
                  color: themeColor,
                  size: 36.sp,
                ),
              ),
            ),

            SizedBox(width: 14.w),

            // Middle: Title & Subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      color: Colors.white,
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      color: Colors.white.withValues(alpha: 0.78),
                      fontSize: 10.5.sp,
                      fontWeight: FontWeight.w400,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),

            SizedBox(width: 10.w),

            // Right: Circular White Chevron Button with Dark Maroon Icon
            Container(
              width: 30.w,
              height: 30.w,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.chevron_right_rounded,
                color: const Color(0xFF451010),
                size: 19.sp,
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
  }
}

// Backward compatibility alias
typedef MoreWaysToEarnRewardsSection = MoreWaysSection;

class _PopScaleButton extends StatefulWidget {
  const _PopScaleButton({
    required this.onTap,
    required this.child,
    this.scaleDown = 0.94,
  });

  final VoidCallback onTap;
  final Widget child;
  final double scaleDown;

  @override
  State<_PopScaleButton> createState() => _PopScaleButtonState();
}

class _PopScaleButtonState extends State<_PopScaleButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        setState(() => _isPressed = true);
        HapticFeedback.lightImpact();
      },
      onTapUp: (_) {
        setState(() => _isPressed = false);
        widget.onTap();
      },
      onTapCancel: () {
        setState(() => _isPressed = false);
      },
      child: AnimatedScale(
        scale: _isPressed ? widget.scaleDown : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeInOutBack,
        child: widget.child,
      ),
    );
  }
}

class _LeftYellowArcPainter extends CustomPainter {
  const _LeftYellowArcPainter({required this.rightReach});

  final double rightReach;

  @override
  void paint(Canvas canvas, Size size) {
    final double h = size.height;
    final double edgeX = rightReach * 0.72;
    final Path path = Path()
      ..moveTo(0, 0)
      ..lineTo(edgeX, 0)
      ..quadraticBezierTo(rightReach, h * 0.5, edgeX, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFFCC00)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _LeftYellowArcPainter oldDelegate) =>
      oldDelegate.rightReach != rightReach;
}
