import 'dart:async';
import 'dart:ui';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../utils/helper/helper.dart';
import '../../../../utils/routes/routes_import.gr.dart';
import '../../../../widgets/common/custom_status_popup.dart';
import '../../../../widgets/common/custom_loading.dart';
import '../../provider/dashboard_provider.dart';
import 'daily_task/daily_task_model.dart';
import 'daily_task/daily_task_provider.dart';
import 'widgets/daily_task_card.dart';
import 'widgets/daily_checkin_sheet.dart';

import '../../../b_splash_stage/splash_service.dart';
import '../../../../services/ad_manager.dart';
import '../../../../services/cloud_functions.dart';
import '../../../../services/launch_url.dart';
import '../../../../services/local_storage.dart';
import 'widgets/top_recommended_task_widget.dart';
import 'widgets/offer_partners_section.dart';
import 'widgets/more_ways.dart';
import 'widgets/more_apps_section.dart';
import 'widgets/home_screen_shimmer.dart';
import '../../../../utils/constant/constant.dart';
import '../../../../widgets/ads/topon_native_ad_card.dart';

import 'read_tsk/read_tsk_provider.dart';
import 'play_games/play_games_provider.dart';
import 'offerwall/model/offerwall_data_model.dart';
import 'offerwall/provider/offerwall_manager.dart';

class HomeBody extends HookConsumerWidget {
  const HomeBody({
    super.key,
    required this.coins,
    required this.gems,
    required this.userId,
    required this.country,
    required this.email,
    required this.name,
    required this.photoUrl,
    required this.socialFollowed,
    required this.currentIndex,
    required this.streak,
    required this.streakClaimed,
    required this.isGuest,
    required this.isLoading,
  });

  final double coins;
  final int gems;
  final String userId;
  final String country;
  final String email;
  final String name;
  final String photoUrl;
  final List<String> socialFollowed;
  final ValueNotifier<int> currentIndex;
  final int streak;
  final bool streakClaimed;
  final bool isGuest;
  final bool isLoading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useListenable(CloudFunctions.balanceRefreshNotifier);
    useEffect(() {
      return null;
    }, [userId]);

    final taskProvider = dailyTaskProvider((
      userId: userId,
      email: email,
      countryCode: country,
      offerType: DailyTaskType.dailyTask,
    ));

    final taskAsync = ref.watch(taskProvider);
    final effectiveLoading = isLoading || (!taskAsync.hasValue && taskAsync.isLoading);

    if (effectiveLoading) {
      return const HomeScreenShimmer();
    }

    final scrollController = useScrollController();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Stack(
      children: [
        // 1. Solid White Background
        Positioned.fill(
          child: Container(
            color: Colors.white,
          ),
        ),

        // 2. Foreground Content List
        Positioned.fill(
          child: RefreshIndicator(
            edgeOffset: 100.h,
            displacement: 35.h,
            color: const Color(0xFF262426),
            backgroundColor: Colors.white,
            onRefresh: () async {
              await Future.wait([
                ref.refresh(DashboardService.userDataProvider(userId).future).then((_) => null).catchError((_) => null),
                ref.refresh(taskProvider.future).then((_) => null).catchError((_) => null),
                ref.refresh(playGamesProvider(userId).future).then((_) => null).catchError((_) => null),
                ref.refresh(readTskProvider((userId: userId, appName: SplashService.appName.lows())).future).then((_) => null).catchError((_) => null),
              ]);
            },
            child: Stack(
              children: [
                // 1. SCROLLABLE FEED
                Positioned.fill(
                  top: 0,
                  child: SingleChildScrollView(
                    controller: scrollController,
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    child: Column(
                      children: [
                        // Curved Yellow Arch (Rectangle 88) + Balance Card (Rectangle 126 + Rectangle 125)
                        _HomeHeroBalanceSection(
                          userId: userId,
                          coins: coins,
                          country: country,
                          isGuest: isGuest,
                        ),

                        SizedBox(height: 6.h),

                          // Home Banner Slider
                          _ScrollRevealSection(
                            scrollController: scrollController,
                            child: const _HomeBannerSlider(),
                          ),

                          SizedBox(height: 14.h),

                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10.w),
                            child: Column(
                              children: [
                                if (!SplashService.isScreenHidden('dailyTasks'))
                                  taskAsync.when(
                                    data: (offers) {
                                      if (offers.isEmpty) {
                                        return const SizedBox.shrink();
                                      }
                                      return _ScrollRevealSection(
                                        scrollController: scrollController,
                                        child: Padding(
                                          padding: EdgeInsets.only(bottom: 16.h),
                                          child: HomeDailyTaskSection(
                                            offers: offers,
                                            userId: userId,
                                            email: email,
                                            country: country,
                                          ),
                                        ),
                                      );
                                    },
                                    error: (_, __) => const SizedBox.shrink(),
                                    loading: () => const SizedBox.shrink(),
                                  ),
                                _ScrollRevealSection(
                                  scrollController: scrollController,
                                  delayMs: 40,
                                  child: Padding(
                                    padding: EdgeInsets.only(bottom: 16.h),
                                    child: _HomeStaggeredCardsSection(userId: userId),
                                  ),
                                ),
                                if (!SplashService.isScreenHidden('promoCode'))
                                  _ScrollRevealSection(
                                    scrollController: scrollController,
                                    delayMs: 50,
                                    child: Padding(
                                      padding: EdgeInsets.only(bottom: 16.h),
                                      child: const _HomePromoCodeBannerCard(),
                                    ),
                                  ),
                                if (!(SplashService.isScreenHidden('dailyStreak') ||
                                    SplashService.isScreenHidden('streak')))
                                  _ScrollRevealSection(
                                    scrollController: scrollController,
                                    delayMs: 55,
                                    child: Padding(
                                      padding: EdgeInsets.only(bottom: 16.h),
                                      child: _HomeDailyCheckInCard(
                                        userId: userId,
                                        streak: streak,
                                        streakClaimed: streakClaimed,
                                        coins: coins,
                                      ),
                                    ),
                                  ),
                                _ScrollRevealSection(
                                  scrollController: scrollController,
                                  delayMs: 60,
                                  child: TopRecommendedTaskWidget(
                                    userId: userId,
                                    email: email,
                                    country: country,
                                    quickShortcutGridWidget: _HomeQuickShortcutGrid(
                                      userId: userId,
                                      email: email,
                                      country: country,
                                      currentIndex: currentIndex,
                                      streak: streak,
                                      streakClaimed: streakClaimed,
                                      coins: coins,
                                    ),
                                  ),
                                ),
                                SizedBox(height: 22.h),
                                _ScrollRevealSection(
                                  scrollController: scrollController,
                                  child: ToponNativeAdCard(
                                    isEnabled: AdKeys.isHomeNativeEnabled,
                                    margin: EdgeInsets.only(bottom: 20.h),
                                  ),
                                ),
                                _ScrollRevealSection(
                                  scrollController: scrollController,
                                  child: OfferPartnersSection(userId: userId, email: email, country: country),
                                ),
                                SizedBox(height: 14.h),
                                _ScrollRevealSection(
                                  scrollController: scrollController,
                                  child: MoreWaysSection(
                                    userId: userId,
                                    email: email,
                                    country: country,
                                    currentIndex: currentIndex,
                                  ),
                                ),
                                SizedBox(height: 24.h),
                                _ScrollRevealSection(
                                  scrollController: scrollController,
                                  child: MoreAppsSection(userId: userId),
                                ),
                                SizedBox(height: 24.h),
                                _ScrollRevealSection(
                                  scrollController: scrollController,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Positioned(
                                        left: -10.w,
                                        right: -10.w,
                                        top: -28.h,
                                        bottom: 0,
                                        child: const IgnorePointer(
                                          child: CustomPaint(
                                            painter: _SocialFooterBackdropPainter(),
                                          ),
                                        ),
                                      ),
                                      Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          _buildFollowUsCard(
                                            context: context,
                                            socialFollowed: socialFollowed,
                                          ),
                                          SizedBox(height: 100.h),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // 2. PINNED FIXED USER PROFILE HEADER (Transparent at top over Rectangle 88, solid yellow when scrolled)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: AnimatedBuilder(
                    animation: scrollController,
                    builder: (context, child) {
                      final scrolled = scrollController.hasClients && scrollController.offset > 12;
                      return Container(
                        color: scrolled ? const Color(0xFFFFCC00) : Colors.transparent,
                        child: child,
                      );
                    },
                    child: _HomeTopHeaderCard(
                      userId: userId,
                      name: name,
                      photoUrl: photoUrl,
                      coins: coins,
                      gems: gems,
                      country: country,
                      isGuest: isGuest,
                      streak: streak,
                      streakClaimed: streakClaimed,
                      currentIndex: currentIndex,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      ),
    );
  }

  Widget _buildFollowUsCard({
    required BuildContext context,
    required List<String> socialFollowed,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      child: _PopScaleButton(
        onTap: () {
          HapticFeedback.lightImpact();
          AutoRouter.of(context).push(
            FollowScreenRoute(userId: userId),
          );
        },
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(18.w, 16.h, 14.w, 16.h),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF631818), Color(0xFF451010)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(24.r),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.12),
              width: 1.0,
            ),
          ),
          child: Row(
            children: [
              // Left Section: Title + Subtitle + Yellow Capsule CTA
              Expanded(
                flex: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Join Our Social Media',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        color: Colors.white,
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      'Unlock daily giveaway codes & extra coins!',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 10.5.sp,
                        fontWeight: FontWeight.w400,
                        height: 1.25,
                      ),
                    ),
                    SizedBox(height: 12.h),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 7.h),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFCC00),
                        borderRadius: BorderRadius.circular(24.r),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Join Now',
                            style: GoogleFonts.outfit(
                              color: const Color(0xFF451010),
                              fontSize: 11.5.sp,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(width: 4.w),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: const Color(0xFF451010),
                            size: 16.sp,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(width: 10.w),

              // Right Section: Social Media Artwork
              Image.asset(
                'assets/icons/Glossy Social Media Phone Sticker.png',
                width: 96.w,
                height: 96.w,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.share_rounded,
                  color: const Color(0xFF2B2A2E),
                  size: 40.sp,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSocialBadge(String imageAsset) {
    return Container(
      width: 38.w,
      height: 38.w,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: EdgeInsets.all(7.w),
      child: Image.asset(
        imageAsset,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Icon(
          Icons.share_rounded,
          color: const Color(0xFF2B2A2E),
          size: 18.sp,
        ),
      ),
    );
  }

}


class _PopScaleButton extends StatefulWidget {
  const _PopScaleButton({
    required this.onTap,
    required this.child,
  });

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_PopScaleButton> createState() => _PopScaleButtonState();
}

class _PopScaleButtonState extends State<_PopScaleButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
      reverseDuration: const Duration(milliseconds: 140),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.93).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) {
        _controller.reverse();
        widget.onTap();
      },
      onTapCancel: () => _controller.reverse(),
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) => Transform.scale(
          scale: _scaleAnimation.value,
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}


// Fading gradient border painter
class _FadingCardBorderPainter extends CustomPainter {
  final double borderRadius;
  final Color borderColor;

  const _FadingCardBorderPainter({
    required this.borderRadius,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(borderRadius.r));

    final shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        borderColor,
        borderColor.withValues(alpha: 0.1),
        Colors.transparent,
      ],
      stops: const [0.0, 0.75, 1.0],
    ).createShader(rect);

    final paint = Paint()
      ..shader = shader
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _FadingCardBorderPainter oldDelegate) =>
      oldDelegate.borderColor != borderColor || oldDelegate.borderRadius != borderRadius;
}



class _HomeTopHeaderCard extends HookConsumerWidget {
  const _HomeTopHeaderCard({
    required this.userId,
    required this.name,
    required this.photoUrl,
    required this.coins,
    required this.gems,
    required this.country,
    required this.isGuest,
    required this.streak,
    required this.streakClaimed,
    required this.currentIndex,
  });

  final String userId;
  final String name;
  final String photoUrl;
  final double coins;
  final int gems;
  final String country;
  final bool isGuest;
  final int streak;
  final bool streakClaimed;
  final ValueNotifier<int> currentIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const maroonText = Color(0xFF3E0A0C);

    return Container(
      width: double.infinity,
      color: Colors.transparent,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(0, 6.h, 16.w, 6.h),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // ---------------- LEFT: FLUSH MENU PILL + GREETING & NAME ----------------
              Expanded(
                child: Row(
                  children: [
                    _PopScaleButton(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        currentIndex.value = 3; // Open Profile / Menu
                      },
                      child: ClipRect(
                        child: Transform.translate(
                          offset: Offset(-12.w, 0),
                          child: SizedBox(
                            width: 78.w,
                            height: 38.w,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Positioned.fill(
                                  child: Image.asset(
                                    'assets/icons/Rectangle 154.png',
                                    fit: BoxFit.fill,
                                  ),
                                ),
                                Padding(
                                  padding: EdgeInsets.only(left: 16.w),
                                  child: Icon(
                                    Icons.menu_rounded,
                                    color: Colors.white,
                                    size: 21.sp,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    SizedBox(width: 4.w),

                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => currentIndex.value = 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Hi,',
                              style: GoogleFonts.outfit(
                                color: maroonText,
                                fontSize: 15.sp,
                                fontWeight: FontWeight.w700,
                                height: 1.08,
                              ),
                            ),
                            Text(
                              name.isNotEmpty ? name : 'User',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                color: maroonText,
                                fontSize: 15.sp,
                                fontWeight: FontWeight.w700,
                                height: 1.12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(width: 8.w),

              // ---------------- RIGHT: NOTIFICATION BELL ----------------
              _PopScaleButton(
                onTap: () async {
                  HapticFeedback.lightImpact();
                  await AutoRouter.of(context).push(const NotificationScreenRoute());
                  LocalStorage.hasUnreadNotificationNotifier.value = LocalStorage.hasUnreadNotifications();
                },
                child: Container(
                  width: 42.w,
                  height: 42.w,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFF631818), Color(0xFF451010)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    border: Border.all(
                      color: const Color(0xFFFFD54F).withValues(alpha: 0.45),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF451010).withValues(alpha: 0.25),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          Icon(
                            Icons.notifications_rounded,
                            color: Colors.white,
                            size: 20.sp,
                          ),
                          ValueListenableBuilder<bool>(
                            valueListenable: LocalStorage.hasUnreadNotificationNotifier,
                            builder: (context, hasUnread, _) {
                              if (!hasUnread) return const SizedBox.shrink();
                              return Positioned(
                                top: 0,
                                right: 0,
                                child: Container(
                                  width: 7.5.w,
                                  height: 7.5.w,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0xFF430A0C),
                                      width: 1.2,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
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

class _HomeHeroBalanceSection extends StatelessWidget {
  const _HomeHeroBalanceSection({
    required this.userId,
    required this.coins,
    required this.country,
    required this.isGuest,
  });

  final String userId;
  final double coins;
  final String country;
  final bool isGuest;

  @override
  Widget build(BuildContext context) {
    final formattedCoins = coins
        .toInt()
        .toString()
        .replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');

    return Stack(
      alignment: Alignment.topCenter,
      children: [
        // 1. Curved Yellow Arch (Rectangle 88)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Image.asset(
              'assets/icons/Rectangle 88 (1).png',
              width: double.infinity,
              fit: BoxFit.fitWidth,
            ),
          ),
        ),

        // 2. Balance Card + Yellow Trapezoid Backing positioned over the white arch of Rectangle 88
        Padding(
          padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 74.h),
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              // Yellow trapezoid peeking at notch & bottom (Rectangle 126)
              IgnorePointer(
                child: Image.asset(
                  'assets/icons/Rectangle 126.png',
                  width: 248.w,
                  height: 118.h,
                  fit: BoxFit.fill,
                ),
              ),

              // Main Dark Maroon Card with Center Notch (Rectangle 125)
              Padding(
                padding: EdgeInsets.fromLTRB(14.w, 8.h, 14.w, 0),
                child: SizedBox(
                  width: double.infinity,
                  height: 98.h,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Image.asset(
                          'assets/icons/Rectangle 125.png',
                          fit: BoxFit.fill,
                        ),
                      ),

                      // Center notch chevron
                      Positioned(
                        top: 2.h,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Icon(
                            Icons.keyboard_arrow_up_rounded,
                            color: const Color(0xFF3E0A0C),
                            size: 20.sp,
                          ),
                        ),
                      ),

                      // Card Content: Balance (Left) + History Buttons (Right)
                      Positioned.fill(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(20.w, 16.h, 18.w, 12.h),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    AdManager().handleButtonClickAd(
                                      context: context,
                                      isButtonEnabled: AdKeys.isWalletCardClickAdEnabled,
                                      onProceed: () {
                                        if (!context.mounted) return;
                                        AutoRouter.of(context).push(
                                          RedeemScreenRoute(
                                            userId: userId,
                                            country: country,
                                            isGuest: isGuest,
                                          ),
                                        );
                                      },
                                    );
                                  },
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Your balance',
                                        style: GoogleFonts.outfit(
                                          color: Colors.white.withValues(alpha: 0.85),
                                          fontSize: 11.5.sp,
                                          fontWeight: FontWeight.w400,
                                          height: 1.1,
                                        ),
                                      ),
                                      SizedBox(height: 2.h),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: CrossAxisAlignment.center,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              formattedCoins,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.outfit(
                                                color: Colors.white,
                                                fontSize: 30.sp,
                                                fontWeight: FontWeight.w800,
                                                height: 1.05,
                                                letterSpacing: -0.5,
                                              ),
                                            ),
                                          ),
                                          SizedBox(width: 8.w),
                                          Image.asset(
                                            'assets/icons/money.png',
                                            width: 34.w,
                                            height: 34.w,
                                            fit: BoxFit.contain,
                                            filterQuality: FilterQuality.high,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              SizedBox(width: 8.w),

                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _BalanceActionButton(
                                    iconPath: 'assets/icons/hugeicons_reverse-withdrawal-02.png',
                                    label: 'History',
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      AutoRouter.of(context).push(
                                        RedeemHistoryScreenRoute(userId: userId),
                                      );
                                    },
                                  ),
                                  SizedBox(width: 12.w),
                                  _BalanceActionButton(
                                    iconPath: 'assets/icons/ic_baseline-manage-history.png',
                                    label: 'Coin\nHistory',
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      AutoRouter.of(context).push(
                                        TaskHistoryScreenRoute(userId: userId),
                                      );
                                    },
                                  ),
                                ],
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
      ],
    );
  }
}

class _BalanceActionButton extends StatelessWidget {
  const _BalanceActionButton({
    required this.iconPath,
    required this.label,
    required this.onTap,
  });

  final String iconPath;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _PopScaleButton(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38.w,
            height: 38.w,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Image.asset(
              iconPath,
              width: 19.w,
              height: 19.w,
              fit: BoxFit.contain,
            ),
          ),
          SizedBox(height: 4.h),
          Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 8.5.sp,
              fontWeight: FontWeight.w500,
              height: 1.15,
            ),
          ),
        ],
      ),
    );
  }
}

class _CoinPillShapePainter extends CustomPainter {
  const _CoinPillShapePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final shapePaint = Paint()
      ..color = const Color(0xFF4C1D95)
      ..style = PaintingStyle.fill;

    final path = Path();

    final humpX = w * 0.28;
    final r = h * 0.38;

    // 1. Top-left hump beside coin
    path.moveTo(humpX, 0);

    // 2. Top horizontal edge to right rounded corner
    path.lineTo(w - r, 0);
    path.quadraticBezierTo(w, 0, w, r);

    // 3. Right vertical edge
    path.lineTo(w, h - r);
    path.quadraticBezierTo(w, h, w - r, h);

    // 4. Bottom horizontal edge under coin
    path.lineTo(r, h);
    path.quadraticBezierTo(0, h, 0, h - r);

    // 5. Left edge behind coin
    path.lineTo(0, h * 0.48);

    // 6. Concave neck notch curving into top hump
    path.quadraticBezierTo(w * 0.05, h * 0.40, w * 0.12, h * 0.40);
    path.quadraticBezierTo(w * 0.22, h * 0.40, w * 0.25, h * 0.18);
    path.quadraticBezierTo(w * 0.26, 0, humpX, 0);

    path.close();

    canvas.drawPath(path, shapePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ===========================================================================
// PLAY GAMES HERO BANNER (Treasure Chest Featured Card)
// ===========================================================================
class _PlayGamesHeroBanner extends HookConsumerWidget {
  const _PlayGamesHeroBanner({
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
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      child: _PopScaleButton(
        onTap: () async {
          HapticFeedback.lightImpact();
          if (!SplashService.isScreenEnabled('dailyChallenge')) {
            CustomStatusPopup.showComingSoon(
              context: context,
              title: 'Daily Challenge Coming Soon!',
              message: 'Daily Challenge feature is currently under active development and will be available very soon.',
            );
            return;
          }
          await AutoRouter.of(context).push(const DailyChallengeScreenRoute());
          ref.invalidate(DashboardService.userDataProvider(userId));
        },
        child: SizedBox(
          width: double.infinity,
          height: 158.h,
          child: CustomPaint(
            painter: const _DailyChallengeOrganicCardPainter(
              backgroundColor: Color(0xFFFFF6D6),
              accentColor: Color(0xFFEAB308),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(22.w, 18.h, 14.w, 14.h),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Right-side 3D Daily Challenge artwork overlapping the curved swoosh
                  Positioned(
                    right: 4.w,
                    top: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      child: Center(
                        child: Image.asset(
                          'assets/icons/challnege.png',
                          width: 126.w,
                          height: 126.w,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),

                  // Left content column (wide, clean, zero overlap)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    right: 128.w,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Daily Challenge',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                color: const Color(0xFF262426),
                                fontSize: 21.sp,
                                fontWeight: FontWeight.w700,
                                height: 1.1,
                                letterSpacing: -0.2,
                              ),
                            ),
                            SizedBox(height: 4.h),
                            Text(
                              'Complete simple tasks and unlock rewards daily',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                color: const Color(0xFF4B4A52),
                                fontSize: 12.sp,
                                fontWeight: FontWeight.w400,
                                height: 1.22,
                              ),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFCEB9E),
                                borderRadius: BorderRadius.circular(24.r),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Image.asset(
                                    'assets/icons/money.png',
                                    width: 17.w,
                                    height: 17.w,
                                    fit: BoxFit.contain,
                                  ),
                                  SizedBox(width: 6.w),
                                  Flexible(
                                    child: Text(
                                      'Daily rewards',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.outfit(
                                        color: const Color(0xFF262426),
                                        fontSize: 11.sp,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: 10.h),
                            Container(
                              width: 30.w,
                              height: 30.w,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                color: Color(0xFFEAB308),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.chevron_right_rounded,
                                color: Colors.white,
                                size: 20.sp,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DailyChallengeOrganicCardPainter extends CustomPainter {
  const _DailyChallengeOrganicCardPainter({
    required this.backgroundColor,
    required this.accentColor,
  });

  final Color backgroundColor;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bgPath = Path()
      ..moveTo(w * 0.08, h * 0.03)
      ..quadraticBezierTo(w * 0.34, h * 0.09, w * 0.60, h * 0.03)
      ..quadraticBezierTo(w * 0.80, h * 0.00, w * 0.92, h * 0.04)
      ..quadraticBezierTo(w * 0.99, h * 0.06, w * 0.99, h * 0.28)
      ..quadraticBezierTo(w * 0.97, h * 0.52, w * 0.99, h * 0.78)
      ..quadraticBezierTo(w * 0.99, h * 0.97, w * 0.91, h * 0.97)
      ..quadraticBezierTo(w * 0.62, h * 0.92, w * 0.36, h * 0.97)
      ..quadraticBezierTo(w * 0.16, h * 1.00, w * 0.06, h * 0.96)
      ..quadraticBezierTo(w * 0.00, h * 0.93, w * 0.01, h * 0.72)
      ..quadraticBezierTo(w * 0.03, h * 0.48, w * 0.01, h * 0.24)
      ..quadraticBezierTo(w * 0.00, h * 0.02, w * 0.08, h * 0.03)
      ..close();

    canvas.drawPath(bgPath, Paint()..color = backgroundColor);

    canvas.save();
    canvas.clipPath(bgPath);

    final swooshPath = Path()
      ..moveTo(w * 0.56, h * 0.03)
      ..quadraticBezierTo(w * 0.96, h * 0.18, w * 0.99, h * 0.62)
      ..quadraticBezierTo(w * 0.96, h * 0.99, w * 0.54, h * 0.98)
      ..quadraticBezierTo(w * 0.76, h * 0.66, w * 0.56, h * 0.03)
      ..close();

    final swooshPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          accentColor.withValues(alpha: 0.06),
          accentColor.withValues(alpha: 0.85),
        ],
      ).createShader(Rect.fromLTWH(w * 0.5, 0, w * 0.5, h));
    canvas.drawPath(swooshPath, swooshPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DailyChallengeOrganicCardPainter oldDelegate) {
    return oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.accentColor != accentColor;
  }
}

class _HomeBannerSlider extends HookConsumerWidget {
  const _HomeBannerSlider();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bannersAsync = ref.watch(SplashService.homeBannersProvider);

    return bannersAsync.when(
      data: (banners) {
        if (banners.isEmpty) return const SizedBox.shrink();

        final pageController = usePageController(
          initialPage: (5000 ~/ banners.length) * banners.length,
          viewportFraction: 0.86,
        );
        final currentPage = useState<int>(0);

        useEffect(() {
          final timer = Timer.periodic(const Duration(milliseconds: 3500), (_) {
            if (pageController.hasClients && pageController.page != null) {
              final nextPage = pageController.page!.round() + 1;
              pageController.animateToPage(
                nextPage,
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeInOutCubic,
              );
            }
          });
          return timer.cancel;
        }, [banners.length]);

        return Column(
          children: [
            SizedBox(height: 16.h),
            SizedBox(
              height: 140.h,
              child: PageView.builder(
                controller: pageController,
                onPageChanged: (index) {
                  currentPage.value = index % banners.length;
                },
                itemCount: 10000,
                itemBuilder: (context, index) {
                  final banner = banners[index % banners.length];
                  return GestureDetector(
                    onTap: () {
                      LaunchUrl.inWeb(url: banner.clickUrl, context: context);
                    },
                    child: Container(
                      margin: EdgeInsets.symmetric(horizontal: 7.w),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFAF6F0),
                        borderRadius: BorderRadius.circular(10.r),
                        border: Border.all(
                          color: const Color(0xFFEDE6DA),
                          width: 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(9.r),
                        child: Image.network(
                          banner.imageUrl,
                          width: double.infinity,
                          height: double.infinity,
                          fit: BoxFit.fill,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              color: const Color(0xFFFAF6F0),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.broken_image_rounded,
                                color: Color(0xFFA8A29E),
                                size: 36,
                              ),
                            );
                          },
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return Container(
                              color: const Color(0xFFFAF6F0),
                              alignment: Alignment.center,
                              child: const Center(
                                child: GlowLightingSpinner(size: 22),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (banners.length > 1) ...[
              SizedBox(height: 10.h),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  banners.length,
                  (index) => AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: 5.h,
                    width: index == currentPage.value ? 20.w : 6.w,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      color: index == currentPage.value
                          ? const Color(0xFF262426)
                          : const Color(0xFFD6CEC2),
                    ),
                  ),
                ),
              ),
            ],
            SizedBox(height: 16.h),
          ],
        );
      },
      error: (error, stack) {
         // debugPrint('Error loading home banners stream: $error');
        return const SizedBox.shrink();
      },
      loading: () => const SizedBox.shrink(),
    );
  }
}





// ---------------------------------------------------------------------------
// GAMING BALANCE PILL CARD WITH SLANTED 3D BUTTON & FADING OUTLINE
// ---------------------------------------------------------------------------
class _GamingBalancePillCard extends StatelessWidget {
  const _GamingBalancePillCard({
    required this.iconWidget,
    required this.child,
    required this.onTap,
  });

  final Widget iconWidget;
  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        height: 38.h,
        child: Stack(
          alignment: Alignment.centerLeft,
          clipBehavior: Clip.none,
          children: [
            // 1. Center Slot Bar with Right-to-Left Fading Neon Top/Bottom Outlines
            Positioned(
              left: 18.w,
              right: 14.w,
              top: 4.h,
              bottom: 4.h,
              child: CustomPaint(
                painter: const _FadingBorderSlotPainter(),
                child: Padding(
                  padding: EdgeInsets.only(left: 16.w, right: 16.w),
                  child: Center(
                    child: child,
                  ),
                ),
              ),
            ),

            // 2. Right Slanted 3D Glossy Button (Aligned flush with bar height)
            Positioned(
              right: 0,
              top: 4.h,
              bottom: 4.h,
              child: Transform(
                transform: Matrix4.skewX(-0.12),
                alignment: Alignment.center,
                child: Container(
                  width: 34.w,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7.r),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF9333EA).withValues(alpha: 0.5),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: CustomPaint(
                    painter: _GlossyButtonPainter(borderRadius: 7.r),
                    child: Center(
                      child: Transform(
                        transform: Matrix4.skewX(0.12), // Un-skew icon
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // 3. Left 3D Icon (Overlapping on the Left Edge)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: SizedBox(
                width: 38.w,
                child: Center(
                  child: iconWidget,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FadingBorderSlotPainter extends CustomPainter {
  const _FadingBorderSlotPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);

    // 1. Dark Slot Background
    final bgPaint = Paint()
      ..color = const Color(0xFF141235)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(6.r)),
      bgPaint,
    );

    // 2. Right-to-Left Fading Neon Border Shader
    final borderShader = const LinearGradient(
      begin: Alignment.centerRight,
      end: Alignment.centerLeft,
      colors: [
        Color(0xFFC084FC),
        Color(0xFF9333EA),
        Color(0x009333EA),
      ],
      stops: [0.0, 0.65, 1.0],
    ).createShader(rect);

    final borderPaint = Paint()
      ..shader = borderShader
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    // Top Neon Line (Fading from right to left)
    canvas.drawLine(
      Offset(0, 0.75),
      Offset(size.width, 0.75),
      borderPaint,
    );

    // Bottom Neon Line (Fading from right to left)
    canvas.drawLine(
      Offset(0, size.height - 0.75),
      Offset(size.width, size.height - 0.75),
      borderPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GlossyButtonPainter extends CustomPainter {
  const _GlossyButtonPainter({required this.borderRadius});
  final double borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(borderRadius));

    // 1. Fill Gradient (Brand purple/lavender look)
    final fillPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFFE39FFF), // Light lavender
          Color(0xFFAB31DE), // Rich brand purple
        ],
      ).createShader(rect)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(rrect, fillPaint);

    // 2. Shiny Highlight Borders (Top & side shine, fading out to bottom)
    final borderPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white, // Pure white shiny top bevel
          Color(0xFFF3E8FF), // Glossy light purple sides
          Color(0x108B1BF4), // Clean fading bottom edge
        ],
        stops: [0.0, 0.45, 1.0],
      ).createShader(rect)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    canvas.drawRRect(rrect, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Widget _buildColoredName(String name, double fontSize) {
  if (name.isEmpty) name = 'User';
  final words = name.split(' ');
  final spans = <TextSpan>[];

  for (int i = 0; i < words.length; i++) {
    final word = words[i];
    if (word.isEmpty) continue;
    
    // Divide word: first half is white, second half is yellow
    final halfLen = word.length ~/ 2;
    final firstHalf = word.substring(0, halfLen == 0 ? 1 : halfLen);
    final secondHalf = word.substring(halfLen == 0 ? 1 : halfLen);

    spans.add(
      TextSpan(
        text: firstHalf,
        style: GoogleFonts.outfit(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    spans.add(
      TextSpan(
        text: secondHalf,
        style: GoogleFonts.outfit(
          color: const Color(0xFFFACC15), // WinSphere Yellow
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    if (i < words.length - 1) {
      spans.add(
        TextSpan(
          text: ' ',
          style: GoogleFonts.outfit(
            color: Colors.white,
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
    }
  }

  return RichText(
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    text: TextSpan(children: spans),
  );
}

class _GlossyActionButton extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final List<Color> gradientColors;
  final Color borderColor;
  final Color shadowColor;
  final IconData icon;

  const _GlossyActionButton({
    required this.label,
    required this.onTap,
    required this.gradientColors,
    required this.borderColor,
    required this.shadowColor,
    required this.icon,
  });

  @override
  State<_GlossyActionButton> createState() => _GlossyActionButtonState();
}

class _GlossyActionButtonState extends State<_GlossyActionButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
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
        scale: _isPressed ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeInOut,
        child: SizedBox(
          width: double.infinity,
          height: 36.h,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // 1. Skewed Glossy Glowing Button Base
              Positioned.fill(
                child: Transform(
                  transform: Matrix4.skewX(-0.16),
                  alignment: Alignment.center,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: widget.gradientColors,
                      ),
                      borderRadius: BorderRadius.circular(10.r),
                      border: Border.all(
                        color: widget.borderColor,
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: widget.shadowColor.withValues(
                            alpha: _isPressed ? 0.25 : 0.55,
                          ),
                          blurRadius: _isPressed ? 6 : 12,
                          spreadRadius: _isPressed ? 0 : 1,
                          offset: Offset(0, _isPressed ? 2 : 4),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: const CustomPaint(
                      painter: _GlossyButtonOverlayPainter(),
                    ),
                  ),
                ),
              ),

              // 2. Center Content (Icon + Text)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    widget.icon,
                    color: Colors.white,
                    size: 13.sp,
                  ),
                  SizedBox(width: 6.w),
                  Text(
                    widget.label,
                    style: GoogleFonts.outfit(
                      color: Colors.white,
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlossyButtonOverlayPainter extends CustomPainter {
  const _GlossyButtonOverlayPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Top sweeping curved glass reflection
    final wavePath = Path();
    wavePath.moveTo(0, 0);
    wavePath.lineTo(w, 0);
    wavePath.lineTo(w, h * 0.36);
    wavePath.cubicTo(
      w * 0.70, h * 0.46,
      w * 0.35, h * 0.68,
      0, h * 0.42,
    );
    wavePath.close();

    final wavePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.42),
          Colors.white.withValues(alpha: 0.08),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.7, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, w, h * 0.68));

    canvas.drawPath(wavePath, wavePaint);

    // 2. Top-left oval bright specular reflection dot / pill
    final dotRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(20.w, 4.5.h, 18.w, 5.h),
      Radius.circular(3.r),
    );
    final dotPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.90);
    canvas.drawRRect(dotRect, dotPaint);

    // 3. Bottom-right subtle reflection crescent
    final bottomPath = Path();
    bottomPath.moveTo(w * 0.65, h);
    bottomPath.cubicTo(
      w * 0.80, h * 0.85,
      w * 0.92, h * 0.80,
      w, h * 0.68,
    );
    bottomPath.lineTo(w, h);
    bottomPath.close();

    final bottomPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomRight,
        end: Alignment.topLeft,
        colors: [
          Colors.white.withValues(alpha: 0.25),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(w * 0.65, h * 0.68, w * 0.35, h * 0.32));

    canvas.drawPath(bottomPath, bottomPaint);
  }

  @override
  bool shouldRepaint(covariant _GlossyButtonOverlayPainter oldDelegate) => false;
}

class _HomeQuickShortcutGrid extends StatefulWidget {
  final String userId;
  final String email;
  final String country;
  final ValueNotifier<int> currentIndex;
  final int streak;
  final bool streakClaimed;
  final double coins;

  const _HomeQuickShortcutGrid({
    required this.userId,
    required this.email,
    required this.country,
    required this.currentIndex,
    required this.streak,
    required this.streakClaimed,
    required this.coins,
  });

  @override
  State<_HomeQuickShortcutGrid> createState() => _HomeQuickShortcutGridState();
}

class _HomeQuickShortcutGridState extends State<_HomeQuickShortcutGrid> {
  int _activeTagIndex = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 2500), (timer) {
      if (mounted) {
        setState(() {
          _activeTagIndex = (_activeTagIndex + 1) % 6;
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool hideOfferwall = SplashService.isScreenHidden('offerwall') ||
        !OfferwallManager.getOffersByCategory(category: OfferwallCategory.task).any((e) => e.enabled);
    final bool hideDailyTask = SplashService.isScreenHidden('dailyTask');
    final bool hideStreak = SplashService.isScreenHidden('dailyStreak') || SplashService.isScreenHidden('streak');
    final bool hideSurvey = SplashService.isScreenHidden('survey') ||
        !OfferwallManager.getOffersByCategory(category: OfferwallCategory.survey).any((e) => e.enabled);
    final bool hideGiveaway = SplashService.isScreenHidden('giveaway');

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
      child: Row(
        children: [
          // 1. Offerwall (Index 0)
          if (!hideOfferwall) ...[
            _buildItem(
              context: context,
              itemIndex: 0,
              label: 'Offerwall',
              iconData: Icons.local_offer_rounded,
              badgeText: '2X',
              iconColors: const [Color(0xFF38BDF8), Color(0xFF0284C7)],
              onTap: () {
                HapticFeedback.lightImpact();
                final taskOffers = OfferwallManager.getOffersByCategory(category: OfferwallCategory.task);
                AutoRouter.of(context).push(
                  OfferwallScreenRoute(
                    userId: widget.userId,
                    offerwallList: taskOffers,
                    title: 'task-partner',
                    email: widget.email,
                  ),
                );
              },
            ),
            SizedBox(width: 10.w),
          ],

          // 2. Daily Task (Index 1)
          if (!hideDailyTask) ...[
            _buildItem(
              context: context,
              itemIndex: 1,
              label: 'Daily Task',
              iconData: Icons.task_alt_rounded,
              badgeText: 'HOT',
              iconColors: const [Color(0xFFE39FFF), Color(0xFFAB31DE)],
              onTap: () {
                HapticFeedback.lightImpact();
                AdManager().handleButtonClickAd(
                  context: context,
                  isButtonEnabled: AdKeys.isDailyTaskCardClickAdEnabled,
                  onProceed: () {
                    if (!context.mounted) return;
                    AutoRouter.of(context).push(
                      DailyTaskScreenRoute(
                        userId: widget.userId,
                        email: widget.email,
                        country: widget.country,
                      ),
                    );
                  },
                );
              },
            ),
            SizedBox(width: 10.w),
          ],

          // 3. Daily Streak (Index 2)
          if (!hideStreak) ...[
            _buildItem(
              context: context,
              itemIndex: 2,
              label: 'Daily Streak',
              iconData: Icons.local_fire_department_rounded,
              badgeText: widget.streakClaimed ? 'STREAK' : 'CLAIM',
              iconColors: const [Color(0xFFFF9800), Color(0xFFF57C00)],
              onTap: () {
                HapticFeedback.lightImpact();
                DailyCheckInPopup.show(
                  context: context,
                  streak: widget.streak,
                  streakClaimed: widget.streakClaimed,
                  userId: widget.userId,
                  coins: widget.coins.toInt(),
                );
              },
            ),
            SizedBox(width: 10.w),
          ],

          // 4. Survey (Index 3)
          if (!hideSurvey) ...[
            _buildItem(
              context: context,
              itemIndex: 3,
              label: 'Survey',
              iconData: Icons.poll_rounded,
              badgeText: 'TOP',
              iconColors: const [Color(0xFFFACC15), Color(0xFFCA8A04)],
              onTap: () {
                HapticFeedback.lightImpact();
                final surveyOffers = OfferwallManager.getOffersByCategory(category: OfferwallCategory.survey);
                AutoRouter.of(context).push(
                  OfferwallScreenRoute(
                    userId: widget.userId,
                    offerwallList: surveyOffers,
                    title: 'survey-partner',
                    email: widget.email,
                  ),
                );
              },
            ),
            SizedBox(width: 10.w),
          ],

          // 6. Giveaway (Index 5 - LAST)
          if (!hideGiveaway) ...[
            _buildItem(
              context: context,
              itemIndex: 5,
              label: 'Giveaway',
              iconData: Icons.card_giftcard_rounded,
              badgeText: 'GIFT',
              iconColors: const [Color(0xFF10B981), Color(0xFF059669)],
              onTap: () {
                HapticFeedback.lightImpact();
                if (!SplashService.isScreenEnabled('giveaway')) {
                  CustomStatusPopup.showComingSoon(
                    context: context,
                    title: 'Giveaway Coming Soon!',
                    message: 'Giveaway feature is currently under active development and will be available very soon.',
                  );
                  return;
                }
                AdManager().handleButtonClickAd(
                  context: context,
                  isButtonEnabled: AdKeys.isGiveawayCardClickAdEnabled,
                  onProceed: () {
                    if (!context.mounted) return;
                    AutoRouter.of(context).push(
                      GiveawayScreenRoute(
                        userId: widget.userId,
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildItem({
    required BuildContext context,
    required int itemIndex,
    required String label,
    required IconData iconData,
    String? badgeText,
    required List<Color> iconColors,
    required VoidCallback onTap,
  }) {
    final bool isTagActive = _activeTagIndex == itemIndex;

    return _PopScaleButton(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 76.w,
            height: 84.h,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFFDC42), Color(0xFFFFCC00)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20.r),
              border: Border.all(
                color: const Color(0xFF451010).withValues(alpha: 0.16),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFFCC00).withValues(alpha: 0.28),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(19.r),
              child: Stack(
                children: [
                  // Subtle decorative dark-maroon corner highlight
                  Positioned(
                    right: -12.w,
                    top: -12.w,
                    child: Container(
                      width: 34.w,
                      height: 34.w,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF451010).withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 8.h),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Custom Dark Maroon Squircle Icon Badge
                        Container(
                          width: 40.w,
                          height: 40.w,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF631818), Color(0xFF451010)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(14.r),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.65),
                              width: 1.4,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF451010)
                                    .withValues(alpha: 0.22),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Icon(
                            iconData,
                            color: const Color(0xFFFFCC00),
                            size: 20.sp,
                          ),
                        ),
                        SizedBox(height: 6.h),
                        // Existing Label in crisp Dark Maroon
                        Expanded(
                          child: Center(
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                color: const Color(0xFF451010),
                                fontSize: 9.8.sp,
                                fontWeight: FontWeight.w700,
                                height: 1.1,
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

          // Top-Right Micro Tag (Animated sequentially across cards)
          if (badgeText != null)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutBack,
              top: isTagActive ? -5.h : 2.h,
              right: isTagActive ? -3.w : 4.w,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 250),
                opacity: isTagActive ? 1.0 : 0.0,
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 350),
                  scale: isTagActive ? 1.0 : 0.3,
                  curve: Curves.elasticOut,
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.5.h),
                    decoration: BoxDecoration(
                      color: const Color(0xFF451010),
                      borderRadius: BorderRadius.circular(6.r),
                      border: Border.all(
                        color: Colors.white,
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF451010).withValues(alpha: 0.32),
                          blurRadius: 5,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Text(
                      badgeText,
                      style: GoogleFonts.poppins(
                        color: const Color(0xFFFFCC00),
                        fontSize: 7.sp,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SocialFooterBackdropPainter extends CustomPainter {
  const _SocialFooterBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Soft curved top wave fading into warm cream background down to the bottom
    final bgPath = Path()
      ..moveTo(0, 32)
      ..quadraticBezierTo(w * 0.5, 0, w, 32)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0x00FAF6F0),
          Color(0xFFF9F3E9),
          Color(0xFFF3E9DA),
        ],
        stops: [0.0, 0.28, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(bgPath, bgPaint);

    // Subtle soft pastel decorative blobs
    canvas.drawCircle(
      Offset(w * 0.12, h * 0.55),
      56,
      Paint()..color = const Color(0xFFE7E2FF).withValues(alpha: 0.45),
    );
    canvas.drawCircle(
      Offset(w * 0.90, h * 0.35),
      48,
      Paint()..color = const Color(0xFFFCE2E7).withValues(alpha: 0.48),
    );
    canvas.drawCircle(
      Offset(w * 0.72, h * 0.85),
      64,
      Paint()..color = const Color(0xFFDCF5E8).withValues(alpha: 0.40),
    );

    // Subtle dot texture grid
    final dotPaint = Paint()
      ..color = const Color(0xFF2B2A2E).withValues(alpha: 0.045)
      ..style = PaintingStyle.fill;
    const spacing = 22.0;
    for (double y = 44; y < h; y += spacing) {
      for (double x = 14; x < w; x += spacing) {
        canvas.drawCircle(Offset(x, y), 1.3, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ScrollRevealSection extends StatefulWidget {
  const _ScrollRevealSection({
    required this.scrollController,
    required this.child,
    this.delayMs = 0,
  });

  final ScrollController scrollController;
  final Widget child;
  final int delayMs;

  @override
  State<_ScrollRevealSection> createState() => _ScrollRevealSectionState();
}

class _ScrollRevealSectionState extends State<_ScrollRevealSection> {
  double _progress = 1.0;

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_updateProgress);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateProgress());
  }

  void _updateProgress() {
    if (!mounted) return;
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return;

    final double screenHeight = MediaQuery.of(context).size.height;
    final double widgetTop = renderObject.localToGlobal(Offset.zero).dy;

    // Noticeable scroll-driven reveal from entering bottom (98%) to mid-screen (42%)
    final double startY = screenHeight * 0.98;
    final double endY = screenHeight * 0.42;
    final double raw = ((startY - widgetTop) / (startY - endY)).clamp(0.0, 1.0);
    final double eased = Curves.easeOutQuart.transform(raw);

    if ((eased - _progress).abs() > 0.004) {
      setState(() => _progress = eased);
    }
  }

  @override
  void didUpdateWidget(covariant _ScrollRevealSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_updateProgress);
      widget.scrollController.addListener(_updateProgress);
      WidgetsBinding.instance.addPostFrameCallback((_) => _updateProgress());
    }
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_updateProgress);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double opacity = _progress.clamp(0.0, 1.0);
    final double translateY = (1.0 - _progress) * 70.0;
    final double scale = 0.84 + 0.16 * _progress;
    final double tiltX = (1.0 - _progress) * 0.18;

    return Opacity(
      opacity: opacity,
      child: Transform(
        alignment: Alignment.topCenter,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..translateByDouble(0.0, translateY, 0.0, 1.0)
          ..scaleByDouble(scale, scale, 1.0, 1.0)
          ..rotateX(tiltX),
        child: widget.child,
      ),
    );
  }
}

class _HomeStaggeredCardsSection extends ConsumerWidget {
  const _HomeStaggeredCardsSection({required this.userId});

  final String userId;

  static const double _tallAspectRatio = 252 / 280;
  static const double _shortAspectRatio = 252 / 232;

  Widget _buildCard({
    required String assetPath,
    required double aspectRatio,
    String? title,
    String? subtitle,
    String? pillIconAsset,
    String? pillText,
    Widget? artwork,
    bool cornerArtwork = false,
    bool chamferBottomRight = false,
    VoidCallback? onTap,
  }) {
    final bool isTall = aspectRatio == _tallAspectRatio;
    final double cornerR = 24.r;
    final double cutSize = chamferBottomRight ? 26.r : 0.0;

    final innerContent = Stack(
      children: [
        // Subtle golden radial glow in bottom-left behind artwork
        Positioned(
          left: -22.w,
          bottom: -22.h,
          child: Container(
            width: 112.w,
            height: 112.w,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  const Color(0xFFFFD000).withValues(alpha: 0.22),
                  const Color(0xFFFFD000).withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ),
        // Subtle top-right decorative arc
        Positioned(
          top: -26.h,
          right: -26.w,
          child: Container(
            width: 82.w,
            height: 82.w,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFFFD000).withValues(alpha: 0.08),
            ),
          ),
        ),
        if (title != null)
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                13.w,
                13.h,
                chamferBottomRight ? 15.w : 13.w,
                chamferBottomRight ? 14.h : 12.h,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Top: Title + Arrow Badge + Subtitle
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                title,
                                maxLines: 1,
                                style: GoogleFonts.outfit(
                                  color: Colors.white,
                                  fontSize: 15.sp,
                                  fontWeight: FontWeight.w800,
                                  height: 1.12,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: 6.w),
                          Container(
                            width: 24.w,
                            height: 24.w,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFD000).withValues(alpha: 0.18),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFFFD000).withValues(alpha: 0.55),
                                width: 1,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.arrow_forward_rounded,
                              color: const Color(0xFFFFD000),
                              size: 13.sp,
                            ),
                          ),
                        ],
                      ),
                      if (subtitle != null) ...[
                        SizedBox(height: 4.h),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            color: Colors.white.withValues(alpha: 0.78),
                            fontSize: 10.sp,
                            fontWeight: FontWeight.w400,
                            height: 1.22,
                          ),
                        ),
                      ],
                    ],
                  ),

                  // Bottom: Large 3D Icon Artwork + Golden Reward Pill (non-overlapping)
                  Expanded(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        if (artwork != null)
                          Positioned(
                            left: -4.w,
                            top: 0,
                            bottom: 12.h,
                            child: SizedBox(
                              width: isTall ? 78.w : 72.w,
                              child: FittedBox(
                                fit: BoxFit.contain,
                                alignment: Alignment.centerLeft,
                                child: artwork,
                              ),
                            ),
                          ),
                        if (pillText != null)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: 92.w),
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 7.w,
                                  vertical: 4.5.h,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2B0808).withValues(alpha: 0.78),
                                  borderRadius: BorderRadius.circular(20.r),
                                  border: Border.all(
                                    color: const Color(0xFFFFD000).withValues(alpha: 0.55),
                                    width: 1,
                                  ),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (pillIconAsset != null) ...[
                                        Image.asset(
                                          pillIconAsset,
                                          width: 11.w,
                                          height: 11.w,
                                          fit: BoxFit.contain,
                                        ),
                                        SizedBox(width: 3.5.w),
                                      ],
                                      Text(
                                        pillText,
                                        maxLines: 1,
                                        style: GoogleFonts.outfit(
                                          color: const Color(0xFFFFF8E1),
                                          fontSize: 9.sp,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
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
      ],
    );

    final gradientColors = isTall
        ? const [Color(0xFF6B1515), Color(0xFF451010)]
        : const [Color(0xFF5A1212), Color(0xFF3A0B0B)];

    final card = AspectRatio(
      aspectRatio: aspectRatio,
      child: chamferBottomRight
          ? CustomPaint(
              painter: _ChamferedCardPainter(
                radius: cornerR,
                cutSize: cutSize,
                gradientColors: gradientColors,
                borderColor: const Color(0xFFFFD000).withValues(alpha: 0.48),
                shadowColor: const Color(0xFF451010).withValues(alpha: 0.24),
              ),
              child: ClipPath(
                clipper: _ChamferedCardClipper(
                  radius: cornerR,
                  cutSize: cutSize,
                ),
                child: innerContent,
              ),
            )
          : Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: gradientColors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(cornerR),
                border: Border.all(
                  color: const Color(0xFFFFD000).withValues(alpha: 0.42),
                  width: 1.3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF451010).withValues(alpha: 0.22),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(23.r),
                child: innerContent,
              ),
            ),
    );

    if (onTap == null) return card;
    return _PopScaleButton(
      onTap: onTap,
      child: card,
    );
  }

  void _openArrowWave(BuildContext context) {
    HapticFeedback.lightImpact();
    if (!SplashService.isScreenEnabled('diamondCatch')) {
      CustomStatusPopup.showComingSoon(
        context: context,
        title: 'Arrow Wave Coming Soon!',
        message: 'Arrow Wave feature is currently under active development and will be available very soon.',
      );
      return;
    }
    AdManager().handleButtonClickAd(
      context: context,
      isButtonEnabled: AdKeys.isArrowWaveCardClickAdEnabled,
      onProceed: () {
        if (!context.mounted) return;
        final config = SplashService.superOfferConfig;
        AutoRouter.of(context).push(
          ArrowWaveScreenRoute(
            userId: userId,
            installGems: (config['installGems'] as num?)?.toInt() ?? 2,
            gameGems: (config['gameGems'] as num?)?.toInt() ?? 1,
            dailyGemsForInstall: (config['dailyGemsForInstall'] as num?)?.toInt() ?? 10,
            gemsRequired: (config['gemsRequired'] is num)
                ? (config['gemsRequired'] as num).toInt()
                : (int.tryParse(config['gemsRequired']?.toString().split(',').first.trim() ?? '') ?? 0),
          ),
        );
      },
    );
  }

  void _openSuperOffers(BuildContext context) {
    HapticFeedback.lightImpact();
    if (!SplashService.isScreenEnabled('superOffer')) {
      CustomStatusPopup.showComingSoon(
        context: context,
        title: 'Super Offer Coming Soon!',
        message: 'Super Offer feature is currently under active development and will be available very soon.',
      );
      return;
    }
    AdManager().handleButtonClickAd(
      context: context,
      isButtonEnabled: AdKeys.isSuperOfferCardClickAdEnabled,
      onProceed: () {
        if (!context.mounted) return;
        AutoRouter.of(context).push(
          SuperOfferScreenRoute(userId: userId),
        );
      },
    );
  }

  Future<void> _openDailyChallenge(BuildContext context, WidgetRef ref) async {
    HapticFeedback.lightImpact();
    if (!SplashService.isScreenEnabled('dailyChallenge')) {
      CustomStatusPopup.showComingSoon(
        context: context,
        title: 'Daily Challenge Coming Soon!',
        message: 'Daily Challenge feature is currently under active development and will be available very soon.',
      );
      return;
    }
    await AutoRouter.of(context).push(const DailyChallengeScreenRoute());
    ref.invalidate(DashboardService.userDataProvider(userId));
  }

  void _openPlayGames(BuildContext context) {
    HapticFeedback.lightImpact();
    if (!SplashService.isScreenEnabled('playGames')) {
      CustomStatusPopup.showComingSoon(
        context: context,
        title: 'Play Games Coming Soon!',
        message: 'Play Games feature is currently under active development and will be available very soon.',
      );
      return;
    }
    AdManager().handleButtonClickAd(
      context: context,
      isButtonEnabled: AdKeys.isPlayGamesCardClickAdEnabled,
      onProceed: () {
        if (!context.mounted) return;
        AutoRouter.of(context).push(
          PlayGamesScreenRoute(userId: userId),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. Arrow Wave
              _buildCard(
                assetPath: 'assets/icons/Frame 58.png',
                aspectRatio: _tallAspectRatio,
                title: 'Arrow Wave',
                subtitle: 'Fly the arrow & win gems',
                pillIconAsset: 'assets/icons/diamond.png',
                pillText: 'Get upto 100K+',
                cornerArtwork: true,
                artwork: Image.asset(
                  'assets/icons/Glossy Golden Arrow Wave Emblem.png',
                  width: 84.w,
                  height: 84.w,
                  fit: BoxFit.contain,
                ),
                onTap: () => _openArrowWave(context),
              ),
              SizedBox(height: 10.h),
              // 3. Play Games (swapped with Giveaway)
              _buildCard(
                assetPath: 'assets/icons/Frame 58 (1).png',
                aspectRatio: _shortAspectRatio,
                title: 'Play Games',
                subtitle: 'Play fun games & earn coins',
                pillIconAsset: 'assets/icons/money.png',
                pillText: 'Upto 500 coins',
                cornerArtwork: true,
                artwork: Image.asset(
                  'assets/icons/Glossy Crowned Arcade Joystick Sticker.png',
                  width: 78.w,
                  height: 78.w,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Image.asset(
                    'assets/icons/plygames.png',
                    width: 78.w,
                    height: 78.w,
                    fit: BoxFit.contain,
                  ),
                ),
                onTap: () => _openPlayGames(context),
              ),
            ],
          ),
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 2. Super Offers
              _buildCard(
                assetPath: 'assets/icons/Frame 58 (1).png',
                aspectRatio: _shortAspectRatio,
                title: 'Super Offers',
                subtitle: 'Complete missions & hit milestones',
                pillIconAsset: 'assets/icons/money.png',
                pillText: 'Upto 100K+ Coins',
                cornerArtwork: true,
                artwork: Hero(
                  tag: 'home_staggered_super_offer',
                  child: Image.asset(
                    'assets/icons/Super_Offers.png',
                    width: 78.w,
                    height: 78.w,
                    fit: BoxFit.contain,
                  ),
                ),
                onTap: () => _openSuperOffers(context),
              ),
              SizedBox(height: 10.h),
              // 4. Daily Challenge
              _buildCard(
                assetPath: 'assets/icons/Frame 58.png',
                aspectRatio: _tallAspectRatio,
                title: 'Daily Challenge',
                subtitle: 'Complete simple tasks and unlock rewards daily',
                pillIconAsset: 'assets/icons/money.png',
                pillText: 'Daily rewards',
                cornerArtwork: true,
                artwork: Image.asset(
                  'assets/icons/Daily Challenge Trophy Badge.png',
                  width: 84.w,
                  height: 84.w,
                  fit: BoxFit.contain,
                ),
                onTap: () => _openDailyChallenge(context, ref),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HomePromoCodeBannerCard extends StatelessWidget {
  const _HomePromoCodeBannerCard();

  void _openPromoCode(BuildContext context) {
    HapticFeedback.lightImpact();
    if (!SplashService.isScreenEnabled('promoCode')) {
      CustomStatusPopup.showComingSoon(
        context: context,
        title: 'Promocode Coming Soon!',
        message: 'Promocode feature is currently under active development and will be available very soon.',
      );
      return;
    }
    AdManager().handleButtonClickAd(
      context: context,
      isButtonEnabled: AdKeys.isPromoCodeCardClickAdEnabled,
      onProceed: () {
        if (!context.mounted) return;
        AutoRouter.of(context).push(const PromoCodeScreenRoute());
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return _PopScaleButton(
      onTap: () => _openPromoCode(context),
      child: AspectRatio(
        aspectRatio: 527 / 101,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18.r),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/icons/Frame 48 (1).png',
                  width: double.infinity,
                  height: double.infinity,
                  fit: BoxFit.fill,
                ),
              ),
              Positioned(
                left: -24.w,
                top: -18.h,
                bottom: -18.h,
                child: Image.asset(
                  'assets/icons/Ellipse 92.png',
                  width: 108.w,
                  fit: BoxFit.fill,
                ),
              ),
              Positioned(
                left: 8.w,
                top: 2.h,
                bottom: 2.h,
                child: Image.asset(
                  'assets/icons/image 68.png',
                  width: 62.w,
                  fit: BoxFit.contain,
                ),
              ),
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.only(left: 88.w, right: 14.w),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Promocode',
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
                              'Redeem codes & earn instant coins',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 10.5.sp,
                                fontWeight: FontWeight.w400,
                                height: 1.15,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Container(
                        width: 68.w,
                        height: 28.h,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20.r),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          color: const Color(0xFF451010),
                          size: 18.sp,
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

class _HomeDailyCheckInCard extends StatelessWidget {
  const _HomeDailyCheckInCard({
    required this.userId,
    required this.streak,
    required this.streakClaimed,
    required this.coins,
  });

  final String userId;
  final int streak;
  final bool streakClaimed;
  final num coins;

  static const List<String> _dayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const List<String> _dayRewards = ['+10', '+20', '+30', '+40', '+50', '+60', '+80'];

  void _openDailyStreak(BuildContext context) {
    HapticFeedback.lightImpact();
    DailyCheckInPopup.show(
      context: context,
      streak: streak,
      streakClaimed: streakClaimed,
      userId: userId,
      coins: coins.toInt(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int completedDays = streak.clamp(0, 7);
    final int percent = ((completedDays / 7) * 100).round();

    return Stack(
      clipBehavior: Clip.none,
      children: [
        CustomPaint(
          painter: const _DailyCheckInCardPainter(),
          child: Padding(
            padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 14.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header (left "Check In" inside maroon + right "Daily Check-In" in white notch)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: 3.h),
                      child: Text(
                        'Check In',
                        style: GoogleFonts.outfit(
                          color: Colors.white,
                          fontSize: 17.sp,
                          fontWeight: FontWeight.w700,
                          height: 1.1,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: EdgeInsets.only(top: 0, right: 4.w),
                      child: Text(
                        'Daily Check-In',
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF451010),
                          fontSize: 17.sp,
                          fontWeight: FontWeight.w800,
                          height: 1.05,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 14.h),
                Text(
                  'Double reward for continuous check-in for 7 days',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 10.sp,
                    fontWeight: FontWeight.w400,
                  ),
                ),

                SizedBox(height: 12.h),

                // 7 Day Check-In Boxes (1-3 maroon, 4 yellow, 5-7 white)
                Row(
                  children: List.generate(7, (i) {
                    final bool isDone = i < 3;
                    final bool isCurrent = i == 3;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 2.5.w),
                        child: _buildDayItem(
                          context: context,
                          reward: _dayRewards[i],
                          day: _dayLabels[i],
                          isDone: isDone,
                          isCurrent: isCurrent,
                        ),
                      ),
                    );
                  }),
                ),

                SizedBox(height: 12.h),

                // Inner Streak Progress Bar
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
                  decoration: BoxDecoration(
                    color: const Color(0xFF5A1919),
                    borderRadius: BorderRadius.circular(28.r),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Streak',
                              style: GoogleFonts.outfit(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 10.sp,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  '$completedDays Days',
                                  style: GoogleFonts.outfit(
                                    color: Colors.white,
                                    fontSize: 16.sp,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(width: 5.w),
                                Text(
                                  'Record',
                                  style: GoogleFonts.outfit(
                                    color: Colors.white.withValues(alpha: 0.45),
                                    fontSize: 9.5.sp,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Days',
                              style: GoogleFonts.outfit(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 9.sp,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '$completedDays/7',
                                  style: GoogleFonts.outfit(
                                    color: Colors.white,
                                    fontSize: 10.sp,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '$percent%',
                                  style: GoogleFonts.outfit(
                                    color: Colors.white,
                                    fontSize: 10.sp,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 4.h),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6.r),
                              child: LinearProgressIndicator(
                                value: completedDays / 7,
                                minHeight: 5.h,
                                backgroundColor: const Color(0xFF3A0E0E),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Color(0xFFFFCC00),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                SizedBox(height: 16.h),

                // Bottom Check In Button inside curved bottom tab
                Center(
                  child: _PopScaleButton(
                    onTap: () => _openDailyStreak(context),
                    child: SizedBox(
                      width: 132.w,
                      height: 36.h,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          Image.asset(
                            'assets/icons/Rectangle 152.png',
                            width: 132.w,
                            height: 36.h,
                            fit: BoxFit.fill,
                          ),
                          Text(
                            streakClaimed ? 'Checked In' : 'Check In',
                            style: GoogleFonts.outfit(
                              color: const Color(0xFF451010),
                              fontSize: 13.5.sp,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Positioned(
                            top: -6.h,
                            right: -4.w,
                            child: Container(
                              padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFD84D),
                                borderRadius: BorderRadius.circular(8.r),
                                border: Border.all(
                                  color: const Color(0xFF451010),
                                  width: 1.4,
                                ),
                              ),
                              child: Text(
                                'AD',
                                style: GoogleFonts.outfit(
                                  color: const Color(0xFF451010),
                                  fontSize: 8.sp,
                                  fontWeight: FontWeight.w900,
                                  height: 1.0,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDayItem({
    required BuildContext context,
    required String reward,
    required String day,
    required bool isDone,
    required bool isCurrent,
  }) {
    final Color cardBg = isCurrent
        ? const Color(0xFFFFCC00)
        : (isDone ? const Color(0xFF5A1919) : Colors.white);
    final Color rewardColor = isDone || isCurrent ? Colors.white : const Color(0xFF451010);
    final bool lightTab = isDone || isCurrent;

    return GestureDetector(
      onTap: () => _openDailyStreak(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 54.h,
            width: double.infinity,
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(11.r),
              border: isCurrent
                  ? Border.all(
                      color: Colors.white.withValues(alpha: 0.45),
                      width: 1.5,
                    )
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  reward,
                  style: GoogleFonts.outfit(
                    color: rewardColor,
                    fontSize: 9.5.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 5.h),
                if (isDone)
                  Container(
                    width: 20.w,
                    height: 20.w,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFCC00),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      color: const Color(0xFF451010),
                      size: 13.sp,
                    ),
                  )
                else
                  Icon(
                    Icons.card_giftcard_rounded,
                    color: isCurrent ? const Color(0xFF451010) : const Color(0xFFFFCC00),
                    size: 20.sp,
                  ),
              ],
            ),
          ),
          Transform.translate(
            offset: Offset(0, -1.h),
            child: Container(
              width: 32.w,
              height: 14.h,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: lightTab ? Colors.white : const Color(0xFF5A1919),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(6.r),
                ),
              ),
              child: Text(
                day,
                style: GoogleFonts.outfit(
                  color: lightTab ? const Color(0xFF451010) : Colors.white,
                  fontSize: 7.5.sp,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyCheckInCardPainter extends CustomPainter {
  const _DailyCheckInCardPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double r = 20.0;
    final double notchX = w * 0.34;
    final double notchY = 36.0;
    final double tabBottom = h;
    final double bodyBottom = h - 48.0;
    final double tabHalfW = 78.0;
    final double cx = w / 2;

    final Path path = Path()
      ..moveTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..lineTo(notchX - 18, 0)
      ..cubicTo(notchX - 4, 0, notchX - 2, notchY, notchX + 18, notchY)
      ..lineTo(w - r, notchY)
      ..quadraticBezierTo(w, notchY, w, notchY + r)
      ..lineTo(w, bodyBottom - r)
      ..quadraticBezierTo(w, bodyBottom, w - r, bodyBottom)
      ..lineTo(cx + tabHalfW + 18, bodyBottom)
      ..cubicTo(cx + tabHalfW, bodyBottom, cx + tabHalfW - 4, tabBottom, cx + tabHalfW - 22, tabBottom)
      ..lineTo(cx - tabHalfW + 22, tabBottom)
      ..cubicTo(cx - tabHalfW + 4, tabBottom, cx - tabHalfW, bodyBottom, cx - tabHalfW - 18, bodyBottom)
      ..lineTo(r, bodyBottom)
      ..quadraticBezierTo(0, bodyBottom, 0, bodyBottom - r)
      ..close();

    final Paint paint = Paint()
      ..color = const Color(0xFF451010)
      ..style = PaintingStyle.fill;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}


Path _buildChamferedBottomRightPath(Size size, double radius, double cutSize) {
  final double w = size.width;
  final double h = size.height;
  final double r = radius.clamp(0.0, w / 2);
  final double c = cutSize.clamp(0.0, h / 2);

  return Path()
    ..moveTo(r, 0)
    ..lineTo(w - r, 0)
    ..quadraticBezierTo(w, 0, w, r)
    ..lineTo(w, h - c)
    ..lineTo(w - c, h)
    ..lineTo(r, h)
    ..quadraticBezierTo(0, h, 0, h - r)
    ..lineTo(0, r)
    ..quadraticBezierTo(0, 0, r, 0)
    ..close();
}

class _ChamferedCardClipper extends CustomClipper<Path> {
  const _ChamferedCardClipper({
    required this.radius,
    required this.cutSize,
  });

  final double radius;
  final double cutSize;

  @override
  Path getClip(Size size) => _buildChamferedBottomRightPath(size, radius, cutSize);

  @override
  bool shouldReclip(covariant _ChamferedCardClipper oldClipper) =>
      oldClipper.radius != radius || oldClipper.cutSize != cutSize;
}

class _ChamferedCardPainter extends CustomPainter {
  const _ChamferedCardPainter({
    required this.radius,
    required this.cutSize,
    required this.gradientColors,
    required this.borderColor,
    required this.shadowColor,
  });

  final double radius;
  final double cutSize;
  final List<Color> gradientColors;
  final Color borderColor;
  final Color shadowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final Path path = _buildChamferedBottomRightPath(size, radius, cutSize);

    // Soft elevation shadow
    canvas.drawShadow(path.shift(const Offset(0, 4)), shadowColor, 10, true);

    // Maroon gradient fill
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    // Golden border stroke
    canvas.drawPath(
      path,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _ChamferedCardPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.cutSize != cutSize;
}
