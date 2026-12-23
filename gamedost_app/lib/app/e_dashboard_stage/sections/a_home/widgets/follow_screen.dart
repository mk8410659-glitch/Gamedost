import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../services/cloud_functions.dart';
import '../../../../../services/launch_url.dart';
import '../../../../../utils/constant/constant.dart';
import '../../../../b_splash_stage/splash_service.dart';
import '../../../provider/dashboard_provider.dart';

@RoutePage()
class FollowScreen extends HookConsumerWidget {
  const FollowScreen({super.key, this.userId = ''});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scrollController = useScrollController();

    // Auto-refresh config when screen opens
    useEffect(() {
      Future.microtask(() {
        ref.invalidate(SplashService.appDataProvider);
        if (userId.isNotEmpty) {
          ref.invalidate(DashboardService.userDataProvider(userId));
        }
      });
      return null;
    }, const []);

    final userDataAsync = ref.watch(DashboardService.userDataProvider(userId));
    final socialFollowed = userDataAsync.asData?.value.socialFollowed ?? [];
    ref.watch(SplashService.appDataProvider);
    final followCoins = SplashService.followCoins > 0 ? SplashService.followCoins : 50;

    final topPadding = MediaQuery.of(context).padding.top;
    final totalChannels = SocialMedia.values.length;
    final followedCount = SocialMedia.values
        .where((e) => socialFollowed.contains(e.name))
        .length;
    final progress = totalChannels > 0
        ? (followedCount / totalChannels).clamp(0.0, 1.0)
        : 0.0;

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
        body: RefreshIndicator(
          color: const Color(0xFF451010),
          backgroundColor: const Color(0xFFFAF6F0),
          edgeOffset: topPadding + 56.h,
          onRefresh: () async {
            ref.invalidate(SplashService.appDataProvider);
            if (userId.isNotEmpty) {
              ref.invalidate(DashboardService.userDataProvider(userId));
            }
          },
          child: SingleChildScrollView(
            controller: scrollController,
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Full-Bleed Butter-Yellow Hero Header Zone
                Container(
                  color: const Color(0xFFFFF8E1),
                  padding: EdgeInsets.fromLTRB(16.w, topPadding + 10.h, 16.w, 36.h),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header Bar
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              AutoRouter.of(context).maybePop();
                            },
                            child: Container(
                              width: 42.w,
                              height: 42.w,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14.r),
                                border: Border.all(
                                  color: const Color(0xFFFFCC00),
                                  width: 1,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.arrow_back_rounded,
                                color: const Color(0xFF451010),
                                size: 20.sp,
                              ),
                            ),
                          ),
                          SizedBox(width: 12.w),
                          Text(
                            'Follow Us',
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF451010),
                              fontSize: 19.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ],
                      ),

                      SizedBox(height: 18.h),

                      // Hero Reward Line
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'JOIN & EARN',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF6B6A75),
                                    fontSize: 10.sp,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.7,
                                  ),
                                ),
                                SizedBox(height: 4.h),
                                Text(
                                  'Follow official channels for updates & coins',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF451010),
                                    fontSize: 15.5.sp,
                                    fontWeight: FontWeight.w800,
                                    height: 1.25,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: 12.w),
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14.r),
                              border: Border.all(
                                color: const Color(0xFFFFCC00),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Image.asset(
                                  'assets/icons/money.png',
                                  width: 18.w,
                                  height: 18.w,
                                  fit: BoxFit.contain,
                                ),
                                SizedBox(width: 5.w),
                                Text(
                                  '+$followCoins',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF451010),
                                    fontSize: 15.sp,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      SizedBox(height: 14.h),

                      // Progress Bar Card
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16.r),
                          border: Border.all(
                            color: const Color(0xFFFFCC00),
                            width: 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Channels Followed',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF6B6A75),
                                    fontSize: 11.5.sp,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '$followedCount / $totalChannels',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF451010),
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 8.h),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6.r),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 7.h,
                                backgroundColor: const Color(0xFFFAF6F0),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Color(0xFF451010),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 2. Overlapping White Sheet with 2-Column Grid
                Transform.translate(
                  offset: Offset(0, -20.h),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(28.r),
                        topRight: Radius.circular(28.r),
                      ),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      16.w,
                      20.h,
                      16.w,
                      MediaQuery.of(context).padding.bottom + 28.h,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: EdgeInsets.zero,
                      itemCount: SocialMedia.values.length,
                      separatorBuilder: (_, __) => SizedBox(height: 12.h),
                      itemBuilder: (context, index) {
                        final String tag = SocialMedia.values[index].name;
                        final String link = SocialMedia.values[index].link;
                        final String title = SocialMedia.values[index].title;
                        final isFollowed = socialFollowed.contains(tag);

                        return _SocialPlatformCard(
                          tag: tag,
                          title: title,
                          link: link,
                          isFollowed: isFollowed,
                          rewardCoins: followCoins,
                          userId: userId,
                        );
                      },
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

// -------------------------------------------------------------
// SOCIAL PLATFORM CARD WITH 10-SEC VALIDATION & EXECUTIVE DESIGN
// -------------------------------------------------------------
class _SocialPlatformCard extends HookConsumerWidget {
  const _SocialPlatformCard({
    required this.tag,
    required this.title,
    required this.link,
    required this.isFollowed,
    required this.rewardCoins,
    required this.userId,
  });

  final String tag;
  final String title;
  final String link;
  final bool isFollowed;
  final int rewardCoins;
  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPressed = useState(false);
    final isVerifying = useState(false);
    final clickTimestamp = useRef<DateTime?>(null);

    String getButtonLabel() {
      switch (tag) {
        case 'youtube':
          return 'Subscribe';
        case 'whatsapp':
        case 'telegram':
          return 'Join';
        case 'instagram':
        default:
          return 'Follow';
      }
    }

    Color getPlatformBadgeBg() {
      switch (tag) {
        case 'whatsapp':
          return const Color(0xFFDCFCE7);
        case 'youtube':
          return const Color(0xFFFEE2E2);
        case 'telegram':
          return const Color(0xFFE0F2FE);
        case 'instagram':
          return const Color(0xFFFCE7F3);
        default:
          return const Color(0xFFF3E8FF);
      }
    }

    Color getPlatformIconColor() {
      switch (tag) {
        case 'whatsapp':
          return const Color(0xFF16A34A);
        case 'youtube':
          return const Color(0xFFDC2626);
        case 'telegram':
          return const Color(0xFF0284C7);
        case 'instagram':
          return const Color(0xFFDB2777);
        default:
          return const Color(0xFFAB31DE);
      }
    }

    String getFormattedLink(String platformTag, String rawLink) {
      String trimmed = rawLink.trim();
      if (trimmed.isEmpty) {
        switch (platformTag) {
          case 'whatsapp':
            return 'https://whatsapp.com';
          case 'youtube':
            return 'https://youtube.com';
          case 'telegram':
            return 'https://t.me';
          case 'instagram':
            return 'https://instagram.com';
          default:
            return 'https://google.com';
        }
      }
      if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
        return 'https://$trimmed';
      }
      return trimmed;
    }

    Future<void> handleFollowTap() async {
      HapticFeedback.lightImpact();

      final targetUrl = getFormattedLink(tag, link);

      if (isFollowed) {
        await LaunchUrl.inWeb(url: targetUrl, context: context);
        return;
      }

      if (isVerifying.value) return;

      isVerifying.value = true;
      clickTimestamp.value = DateTime.now();

      // Launch URL externally without blocking or prematurely resetting verification state
      LaunchUrl.inWeb(url: targetUrl, context: context);
    }

    useOnAppLifecycleStateChange((previous, current) {
      if (current == AppLifecycleState.resumed && isVerifying.value && !isFollowed) {
        final startTime = clickTimestamp.value;
        if (startTime != null) {
          final elapsed = DateTime.now().difference(startTime).inSeconds;
          if (elapsed < 10) {
            isVerifying.value = false;
            if (context.mounted) {
              _showFollowFailedPopup(
                context: context,
                title: 'Follow Incomplete',
                message: 'Please follow the channel to claim your coins!',
              );
            }
          } else {
            CloudFunctions.followReward(tag).then((_) {
              ref.invalidate(DashboardService.userDataProvider(userId));
              CloudFunctions.triggerBalanceRefresh();
              if (context.mounted) {
                _showFollowSuccessPopup(
                  context: context,
                  coins: rewardCoins,
                );
              }
            }).catchError((_) {});
            isVerifying.value = false;
          }
        }
      }
    });

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => isPressed.value = true,
      onTapUp: (_) {
        isPressed.value = false;
        handleFollowTap();
      },
      onTapCancel: () => isPressed.value = false,
      child: AnimatedScale(
        scale: isPressed.value ? 0.98 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeInOut,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
          decoration: BoxDecoration(
            color: isFollowed ? Colors.white : const Color(0xFFFAF6F0),
            borderRadius: BorderRadius.circular(18.r),
            border: Border.all(
              color: const Color(0xFFEDE6DA),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              // Left: Brand Logo + Optional Check Badge
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 48.w,
                    height: 48.w,
                    decoration: BoxDecoration(
                      color: getPlatformBadgeBg(),
                      borderRadius: BorderRadius.circular(14.r),
                      border: Border.all(
                        color: getPlatformIconColor().withValues(alpha: 0.18),
                        width: 1,
                      ),
                    ),
                    padding: EdgeInsets.all(10.w),
                    child: Image.asset(
                      'assets/icons/$tag.png',
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Image.asset(
                        'assets/icons/$tag-follow.png',
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Icon(
                          Icons.share_rounded,
                          color: getPlatformIconColor(),
                          size: 22.sp,
                        ),
                      ),
                    ),
                  ),
                  if (isFollowed)
                    Positioned(
                      right: -4.w,
                      top: -4.h,
                      child: Container(
                        width: 18.w,
                        height: 18.w,
                        decoration: const BoxDecoration(
                          color: Color(0xFF16A34A),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 11.sp,
                        ),
                      ),
                    ),
                ],
              ),

              SizedBox(width: 12.w),

              // Middle: Title + Reward/Joined Pill
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title.tr(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF451010),
                        fontSize: 14.5.sp,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 5.h),
                    if (!isFollowed && rewardCoins > 0)
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8E1),
                          borderRadius: BorderRadius.circular(9.r),
                          border: Border.all(
                            color: const Color(0xFFFFCC00),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/icons/money.png',
                              width: 12.5.w,
                              height: 12.5.w,
                              fit: BoxFit.contain,
                            ),
                            SizedBox(width: 4.w),
                            Text(
                              '+$rewardCoins Coins',
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF451010),
                                fontSize: 11.sp,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 3.h),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2F6EC),
                          borderRadius: BorderRadius.circular(9.r),
                        ),
                        child: Text(
                          'Joined',
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF16A34A),
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              SizedBox(width: 10.w),

              // Right: Action Button
              if (isVerifying.value)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 9.h),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8E1),
                    borderRadius: BorderRadius.circular(12.r),
                    border: Border.all(
                      color: const Color(0xFFFFCC00),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 12.w,
                        height: 12.w,
                        child: const CircularProgressIndicator(
                          color: Color(0xFF451010),
                          strokeWidth: 2,
                        ),
                      ),
                      SizedBox(width: 6.w),
                      Text(
                        'Checking',
                        style: GoogleFonts.plusJakartaSans(
                          color: const Color(0xFF451010),
                          fontSize: 11.5.sp,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                )
              else if (!isFollowed)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 9.h),
                  decoration: BoxDecoration(
                    color: const Color(0xFF451010),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        getButtonLabel(),
                        style: GoogleFonts.plusJakartaSans(
                          color: Colors.white,
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(width: 4.w),
                      Icon(
                        Icons.arrow_outward_rounded,
                        color: const Color(0xFFFFCC00),
                        size: 13.5.sp,
                      ),
                    ],
                  ),
                )
              else
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12.r),
                    border: Border.all(
                      color: const Color(0xFFEDE6DA),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Open',
                        style: GoogleFonts.plusJakartaSans(
                          color: const Color(0xFF451010),
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(width: 4.w),
                      Icon(
                        Icons.open_in_new_rounded,
                        color: const Color(0xFF451010),
                        size: 12.sp,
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

// -------------------------------------------------------------
// WARM PASTEL POPUPS (FOLLOW SUCCESS & INCOMPLETE)
// -------------------------------------------------------------
Future<void> _showFollowSuccessPopup({
  required BuildContext context,
  required int coins,
}) async {
  if (!context.mounted) return;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, __) {
      return Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(maxWidth: 336.w),
            margin: EdgeInsets.symmetric(horizontal: 24.w),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28.r),
              border: Border.all(color: const Color(0xFFEDE6DA), width: 1),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF451010).withValues(alpha: 0.14),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28.r),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(20.w, 28.h, 20.w, 22.h),
                    color: const Color(0xFFE2F6EC),
                    child: Center(
                      child: Container(
                        width: 76.w,
                        height: 76.w,
                        padding: EdgeInsets.all(14.w),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFBDE8D1),
                            width: 2,
                          ),
                        ),
                        child: Image.asset(
                          'assets/icons/money.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(22.w, 18.h, 22.w, 22.h),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Coins Added!',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF451010),
                            fontSize: 21.sp,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          '+$coins Coins added successfully!',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF6B6A75),
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        SizedBox(height: 20.h),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            Navigator.of(ctx).pop();
                          },
                          child: Container(
                            height: 50.h,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: const Color(0xFF451010),
                              borderRadius: BorderRadius.circular(16.r),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'Great!',
                              style: GoogleFonts.plusJakartaSans(
                                color: Colors.white,
                                fontSize: 14.5.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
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
    },
    transitionBuilder: (_, anim, __, child) {
      return ScaleTransition(
        scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
        child: FadeTransition(opacity: anim, child: child),
      );
    },
  );
}

Future<void> _showFollowFailedPopup({
  required BuildContext context,
  required String title,
  required String message,
}) async {
  if (!context.mounted) return;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, __) {
      return Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(maxWidth: 336.w),
            margin: EdgeInsets.symmetric(horizontal: 24.w),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28.r),
              border: Border.all(color: const Color(0xFFEDE6DA), width: 1),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF451010).withValues(alpha: 0.14),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28.r),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(20.w, 28.h, 20.w, 22.h),
                    color: const Color(0xFFFFF8E1),
                    child: Center(
                      child: Container(
                        width: 76.w,
                        height: 76.w,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFFFCC00),
                            width: 2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.hourglass_top_rounded,
                          color: const Color(0xFFD97706),
                          size: 34.sp,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(22.w, 18.h, 22.w, 22.h),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF451010),
                            fontSize: 21.sp,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF6B6A75),
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        SizedBox(height: 20.h),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            Navigator.of(ctx).pop();
                          },
                          child: Container(
                            height: 50.h,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: const Color(0xFF451010),
                              borderRadius: BorderRadius.circular(16.r),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'Try Again',
                              style: GoogleFonts.plusJakartaSans(
                                color: Colors.white,
                                fontSize: 14.5.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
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
    },
    transitionBuilder: (_, anim, __, child) {
      return ScaleTransition(
        scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
        child: FadeTransition(opacity: anim, child: child),
      );
    },
  );
}
