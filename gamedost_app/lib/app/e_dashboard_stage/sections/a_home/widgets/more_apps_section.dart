import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../services/launch_url.dart';
import '../../../../../utils/routes/routes_import.gr.dart';
import '../../../../b_splash_stage/splash_service.dart';
import '../more_apps/more_apps_model.dart';
import '../more_apps/more_apps_provider.dart';

class MoreAppsSection extends HookConsumerWidget {
  const MoreAppsSection({
    super.key,
    required this.userId,
  });

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (SplashService.isScreenHidden('moreApps')) {
      return const SizedBox.shrink();
    }

    final streamApps = ref.watch(moreAppsStreamProvider).value;
    final staticApps = ref.watch(moreAppsProvider);
    final apps = (streamApps != null && streamApps.isNotEmpty)
        ? streamApps
        : staticApps;

    // Rule: Visible only if apps are added, else hidden
    if (apps.isEmpty) {
      return const SizedBox.shrink();
    }

    final bool hasMoreThanThree = apps.length > 3;
    final displayApps = hasMoreThanThree ? apps.take(3).toList() : apps;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Header: Dual-tone diamond icon + "Our More Apps"
          Padding(
            padding: EdgeInsets.only(left: 2.w, bottom: 12.h),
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
                      Icons.apps_rounded,
                      color: const Color(0xFFFFCC00),
                      size: 15.sp,
                    ),
                  ),
                ),
                SizedBox(width: 10.w),
                Text(
                  'Our More Apps',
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

          // List of More App Cards (Exact matching screenshot design)
          ListView.separated(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: displayApps.length,
            separatorBuilder: (_, __) => SizedBox(height: 12.h),
            itemBuilder: (context, index) {
              final app = displayApps[index];
              return _MoreAppHomeCard(
                app: app,
                userId: userId,
                index: index,
              );
            },
          ),

          // Bottom Centered "View All" Button (matching Daily Task View All button)
          if (hasMoreThanThree) ...[
            SizedBox(height: 14.h),
            Center(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  AutoRouter.of(context).push(
                    MoreAppsScreenRoute(userId: userId),
                  );
                },
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.5.h),
                  decoration: BoxDecoration(
                    color: const Color(0xFF262426),
                    borderRadius: BorderRadius.circular(100.r),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 3 Horizontally Overlapping Round Circular App Icons
                      SizedBox(
                        width: 50.w,
                        height: 22.h,
                        child: Stack(
                          children: List.generate(
                            apps.length > 3 ? 3 : apps.length,
                            (index) {
                              final app = apps[index];
                              return Positioned(
                                left: index * 14.w,
                                child: Container(
                                  width: 22.w,
                                  height: 22.w,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white,
                                    border: Border.all(
                                      color: const Color(0xFF262426),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: ClipOval(
                                    child: app.appLogo.isNotEmpty
                                        ? (app.appLogo.startsWith('http')
                                            ? Image.network(
                                                app.appLogo,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) => _buildFallbackCircleIcon(index),
                                              )
                                            : Image.asset(
                                                app.appLogo,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) => _buildFallbackCircleIcon(index),
                                              ))
                                        : _buildFallbackCircleIcon(index),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Text(
                        'View All',
                        style: GoogleFonts.plusJakartaSans(
                          color: Colors.white,
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(width: 2.w),
                      const _AnimatedArrowIcon(color: Color(0xFFFFE58F)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFallbackCircleIcon(int index) {
    final icons = [
      Icons.sports_esports_rounded,
      Icons.extension_rounded,
      Icons.rocket_launch_rounded,
    ];
    final colors = [
      const Color(0xFF7C3AED),
      const Color(0xFFEC4899),
      const Color(0xFF3B82F6),
    ];
    return Container(
      color: colors[index % colors.length].withValues(alpha: 0.15),
      child: Icon(
        icons[index % icons.length],
        color: colors[index % colors.length],
        size: 12.sp,
      ),
    );
  }
}

class _MoreAppHomeCard extends StatefulWidget {
  const _MoreAppHomeCard({
    required this.app,
    required this.userId,
    required this.index,
  });

  final MoreAppsModel app;
  final String userId;
  final int index;

  @override
  State<_MoreAppHomeCard> createState() => _MoreAppHomeCardState();
}

class _MoreAppHomeCardState extends State<_MoreAppHomeCard> {
  bool _isPressed = false;

  void _handleTap() {
    HapticFeedback.lightImpact();
    if (widget.app.redirectionUrl.isNotEmpty) {
      final rawUrl = widget.app.redirectionUrl;
      final finalUrl = rawUrl.replaceAll(RegExp(r'\{(user_id|userid|user|uid|sub_id|subid)\}', caseSensitive: false), widget.userId);
      LaunchUrl.inWeb(url: finalUrl, context: context);
    }
  }

  static const List<({Color bg, Color accent})> _palettes = [
    (bg: Color(0xFFDCF5E8), accent: Color(0xFF1BA868)),
    (bg: Color(0xFFFDE4E8), accent: Color(0xFFD6354B)),
    (bg: Color(0xFFE9E3FF), accent: Color(0xFF7B6CF6)),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = _palettes[widget.index % _palettes.length];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        _handleTap();
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedScale(
        scale: _isPressed ? 0.98 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeInOutBack,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22.r),
          child: Container(
            height: 78.h,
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
                    width: 114.w,
                    fit: BoxFit.fill,
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
                  child: Row(
                    children: [
              // Left: White-bordered rounded-square App Icon
              Container(
                width: 48.w,
                height: 48.w,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15.r),
                  border: Border.all(
                    color: Colors.white,
                    width: 2.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13.r),
                  child: Image.network(
                    widget.app.appLogo,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: palette.bg,
                      child: Icon(
                        Icons.sports_esports_rounded,
                        color: palette.accent,
                        size: 24.sp,
                      ),
                    ),
                  ),
                ),
              ),

              SizedBox(width: 14.w),

              // Center: App Title & Subtitle
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            widget.app.appName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.outfit(
                              color: Colors.white,
                              fontSize: 16.sp,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                            ),
                          ),
                        ),
                        if (widget.app.isAd) ...[
                          SizedBox(width: 6.w),
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.5.h),
                            decoration: BoxDecoration(
                              color: palette.accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(4.r),
                            ),
                            child: Text(
                              'AD',
                              style: GoogleFonts.outfit(
                                color: palette.accent,
                                fontSize: 8.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      widget.app.subtitle,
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
      ),
    );
  }
}

class _AnimatedArrowIcon extends StatefulWidget {
  final Color color;
  const _AnimatedArrowIcon({this.color = Colors.white});

  @override
  State<_AnimatedArrowIcon> createState() => _AnimatedArrowIconState();
}

class _AnimatedArrowIconState extends State<_AnimatedArrowIcon>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _offsetAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);

    _offsetAnimation = Tween<double>(begin: 0.0, end: 4.w).animate(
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
    return AnimatedBuilder(
      animation: _offsetAnimation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(_offsetAnimation.value, 0),
          child: child,
        );
      },
      child: Padding(
        padding: EdgeInsets.only(left: 4.w),
        child: Icon(
          Icons.arrow_forward_ios_rounded,
          color: widget.color,
          size: 10.5.sp,
        ),
      ),
    );
  }
}

class _MoreAppOrganicBannerPainter extends CustomPainter {
  const _MoreAppOrganicBannerPainter({
    required this.backgroundColor,
    required this.accentColor,
  });

  final Color backgroundColor;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Wide organic notched banner silhouette matching the reference screenshot
    final bgPath = Path()
      ..moveTo(w * 0.04, h * 0.04)
      ..quadraticBezierTo(w * 0.36, h * 0.11, w * 0.68, h * 0.04)
      ..quadraticBezierTo(w * 0.90, h * 0.00, w * 0.96, h * 0.06)
      ..quadraticBezierTo(w * 0.99, h * 0.10, w * 0.99, h * 0.28)
      ..quadraticBezierTo(w * 0.955, h * 0.50, w * 0.99, h * 0.72)
      ..quadraticBezierTo(w * 0.99, h * 0.92, w * 0.95, h * 0.96)
      ..quadraticBezierTo(w * 0.68, h * 0.91, w * 0.36, h * 0.98)
      ..quadraticBezierTo(w * 0.10, h * 1.00, w * 0.04, h * 0.95)
      ..quadraticBezierTo(w * 0.01, h * 0.90, w * 0.01, h * 0.72)
      ..quadraticBezierTo(w * 0.045, h * 0.50, w * 0.01, h * 0.28)
      ..quadraticBezierTo(w * 0.01, h * 0.08, w * 0.04, h * 0.04)
      ..close();

    canvas.drawPath(bgPath, Paint()..color = backgroundColor);

    // Clip left curved swoosh behind the app icon
    canvas.save();
    canvas.clipPath(bgPath);

    final swooshPath = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(w * 0.22, h * 0.08, w * 0.19, h * 0.50)
      ..quadraticBezierTo(w * 0.17, h * 0.92, 0, h)
      ..close();

    final swooshPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          accentColor.withValues(alpha: 0.08),
          accentColor.withValues(alpha: 0.85),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w * 0.22, h));
    canvas.drawPath(swooshPath, swooshPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MoreAppOrganicBannerPainter oldDelegate) {
    return oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.accentColor != accentColor;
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
