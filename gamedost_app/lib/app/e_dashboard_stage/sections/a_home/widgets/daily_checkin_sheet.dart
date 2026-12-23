import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../widgets/common/custom_status_popup.dart';
import '../../../../../../utils/constant/constant.dart';
import '../../../../../services/ad_manager.dart';
import '../../../../../services/cloud_functions.dart';
import '../../../../b_splash_stage/splash_service.dart';
import '../../../../../services/trackmyuser_service.dart';
import '../../../provider/dashboard_provider.dart';

class DailyCheckInPopup extends HookConsumerWidget {
  const DailyCheckInPopup({
    super.key,
    required this.streak,
    required this.streakClaimed,
    required this.userId,
    this.coins = 0,
  });

  final int streak;
  final bool streakClaimed;
  final String userId;
  final int coins;

  static Future<void> _showWarmStreakSuccess({
    required BuildContext context,
    required int coins,
    required int day,
    required VoidCallback onDone,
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
                border: Border.all(
                  color: const Color(0xFFFFCC00),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF451010).withValues(alpha: 0.18),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28.r),
                child: Stack(
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Home-Matched Golden Yellow Top Band with Coin Badge
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.fromLTRB(20.w, 28.h, 20.w, 22.h),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFFFFCC00), Color(0xFFFFE58F)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                          child: Center(
                            child: Container(
                              width: 76.w,
                              height: 76.w,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF631818), Color(0xFF451010)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFFFFCC00),
                                  width: 2.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF451010)
                                        .withValues(alpha: 0.22),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Image.asset(
                                'assets/icons/money.png',
                                width: 42.w,
                                height: 42.w,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ),

                        // Content & Action Button
                        Padding(
                          padding: EdgeInsets.fromLTRB(22.w, 18.h, 22.w, 22.h),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 10.w,
                                  vertical: 4.h,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFF8E1),
                                  borderRadius: BorderRadius.circular(12.r),
                                  border: Border.all(
                                    color: const Color(0xFFFFCC00),
                                    width: 1.2,
                                  ),
                                ),
                                child: Text(
                                  'Day $day Streak Claimed',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF451010),
                                    fontSize: 10.5.sp,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              SizedBox(height: 10.h),
                              Text(
                                '+$coins Coins',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF451010),
                                  fontSize: 22.sp,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              SizedBox(height: 6.h),
                              Text(
                                'Congratulations! You have claimed Day $day streak reward of $coins coins.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF6B6A75),
                                  fontSize: 13.sp,
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                ),
                              ),
                              SizedBox(height: 20.h),
                              GestureDetector(
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  Navigator.of(ctx).pop();
                                  onDone();
                                },
                                child: Container(
                                  height: 50.h,
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFF631818), Color(0xFF451010)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(16.r),
                                    border: Border.all(
                                      color: const Color(0xFFFFCC00),
                                      width: 1.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF451010)
                                            .withValues(alpha: 0.24),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        'Awesome!',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: Colors.white,
                                          fontSize: 14.5.sp,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      SizedBox(width: 8.w),
                                      Container(
                                        width: 22.w,
                                        height: 22.w,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFFFCC00),
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Icons.arrow_forward_rounded,
                                          color: const Color(0xFF451010),
                                          size: 13.sp,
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
                    ),
                    // Top-right close button
                    Positioned(
                      top: 10.h,
                      right: 10.w,
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.of(ctx).pop();
                          onDone();
                        },
                        child: Container(
                          width: 30.w,
                          height: 30.w,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.9),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.close_rounded,
                            color: const Color(0xFF451010),
                            size: 17.sp,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.9, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  static Future<void> show({
    required BuildContext context,
    required int streak,
    required bool streakClaimed,
    required String userId,
    int coins = 0,
  }) async {
    await showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Daily Streak',
      barrierColor: Colors.black.withValues(alpha: 0.6),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (_, __, ___) => DailyCheckInPopup(
        streak: streak,
        streakClaimed: streakClaimed,
        userId: userId,
        coins: coins,
      ),
      transitionBuilder: (_, anim1, __, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(CurvedAnimation(
            parent: anim1,
            curve: Curves.easeOutCubic,
          )),
          child: child,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int safeStreak = (streak <= 0) ? 1 : streak;
    final int currentIdx = (safeStreak - 1) % AppConst.maxStreak;
    final isClaiming = useState(false);
    final isClaimedLocal = useState(streakClaimed);

    bool isCompleted(int index) {
      return index < currentIdx || (index == currentIdx && isClaimedLocal.value);
    }

    final int todayCoins = (currentIdx + 1) * SplashService.streakConfig.coins;
    final bool canClaim = !isClaimedLocal.value;

    useEffect(() {
      if (canClaim && SplashService.streakConfig.rewardedAds) {
        AdManager().preloadRewarded();
      }
      return null;
    }, const []);

    Future<void> handleClaimStreak() async {
      if (!canClaim || isClaiming.value) return;

      HapticFeedback.lightImpact();
      isClaiming.value = true;

      try {
        if (SplashService.streakConfig.rewardedAds) {
          bool rewardEarned = false;
          await AdManager().showRewardedAd(
            context: context,
            onReward: () async {
              rewardEarned = true;
            },
            onAdClicked: () async {},
            onAdClosed: (bool earned) async {
              if (earned || rewardEarned) {
                try {
                  await CloudFunctions.streakReward();
                  TrackMyUserService.triggerDynamicEvent(
                    screen: 'daily_streak',
                    action: 'daily_streak_claim_success',
                  );
                  isClaimedLocal.value = true;
                  ref.invalidate(DashboardService.userDataProvider(userId));
                  if (context.mounted) {
                    isClaiming.value = false;
                    _showWarmStreakSuccess(
                      context: context,
                      coins: todayCoins,
                      day: currentIdx + 1,
                      onDone: () => Navigator.pop(context),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    isClaiming.value = false;
                    CustomStatusPopup.showFailed(
                      context: context,
                      tag: 'Oops!',
                      title: 'Claim Error',
                      message:
                          'Something went wrong while claiming your streak reward. Please try again.',
                      primaryButtonText: 'CLOSE',
                      onPrimaryTap: () => Navigator.pop(context),
                    );
                  }
                }
              } else {
                isClaiming.value = false;
              }
            },
            onAdFailed: () {
              isClaiming.value = false;
              if (context.mounted) {
                CustomStatusPopup.showFailed(
                  context: context,
                  tag: 'Ad Unavailable',
                  title: 'Claim Failed',
                  message:
                      'Ad is currently unavailable. Please try again in a few moments.',
                  primaryButtonText: 'TRY AGAIN 🔄',
                  onPrimaryTap: () => Navigator.pop(context),
                );
              }
            },
          );
        } else {
          await AdManager().showInterstitialAd(
            onClosed: () async {
              try {
                await CloudFunctions.streakReward();
                TrackMyUserService.triggerDynamicEvent(
                  screen: 'daily_streak',
                  action: 'daily_streak_claim_success',
                );
                isClaimedLocal.value = true;
                ref.invalidate(DashboardService.userDataProvider(userId));
                if (context.mounted) {
                  isClaiming.value = false;
                  _showWarmStreakSuccess(
                    context: context,
                    coins: todayCoins,
                    day: currentIdx + 1,
                    onDone: () => Navigator.pop(context),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  isClaiming.value = false;
                  CustomStatusPopup.showFailed(
                    context: context,
                    tag: 'Oops!',
                    title: 'Claim Error',
                    message:
                        'Something went wrong while claiming your streak reward. Please try again.',
                    primaryButtonText: 'CLOSE',
                    onPrimaryTap: () => Navigator.pop(context),
                  );
                }
              }
            },
            onAdFailed: () {
              isClaiming.value = false;
              if (context.mounted) {
                CustomStatusPopup.showFailed(
                  context: context,
                  tag: 'Ad Unavailable',
                  title: 'Claim Failed',
                  message:
                      'Ad is currently unavailable. Please try again in a few moments.',
                  primaryButtonText: 'TRY AGAIN 🔄',
                  onPrimaryTap: () => Navigator.pop(context),
                );
              }
            },
          );
        }
      } catch (e) {
        isClaiming.value = false;
        if (context.mounted) {
          CustomStatusPopup.showFailed(
            context: context,
            tag: 'Oops!',
            title: 'Claim Error',
            message:
                'Something went wrong while claiming your streak reward. Please try again.',
            primaryButtonText: 'CLOSE',
            onPrimaryTap: () => Navigator.pop(context),
          );
        }
      }
    }

    final topPadding = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFFAF6F0),
        body: Stack(
          children: [
            // 1. Home-Matched Golden-Cream Background
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFFFE58F),
                      Color(0xFFFAF6F0),
                      Colors.white,
                    ],
                    stops: [0.0, 0.25, 0.6],
                  ),
                ),
              ),
            ),

            // 2. Main Scrollable Content
            Positioned.fill(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16.w, topPadding + 8.h, 16.w, 40.h + MediaQuery.of(context).padding.bottom),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top Navigation Header
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              Navigator.pop(context);
                            },
                            child: Container(
                              width: 42.w,
                              height: 42.w,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14.r),
                                border: Border.all(
                                  color: const Color(0xFFFFCC00),
                                  width: 1.2,
                                ),
                              ),
                              child: Icon(
                                Icons.arrow_back_rounded,
                                color: const Color(0xFF451010),
                                size: 20.sp,
                              ),
                            ),
                          ),
                          SizedBox(width: 12.w),
                          Text(
                            'Daily Streak',
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF451010),
                              fontSize: 18.5.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ],
                      ),

                      SizedBox(height: 18.h),

                      // Home-Matched Dark Maroon Streak Hero Card
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(20.r),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF631818), Color(0xFF451010)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(24.r),
                          border: Border.all(
                            color: const Color(0xFFFFCC00),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF451010).withValues(alpha: 0.22),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            // Flame Icon Container
                            Container(
                              width: 60.w,
                              height: 60.w,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(18.r),
                                border: Border.all(
                                  color: const Color(0xFFFFCC00),
                                  width: 1.8,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.16),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Image.asset(
                                'assets/icons/fire.png',
                                width: 34.w,
                                height: 34.w,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => Text(
                                  '🔥',
                                  style: TextStyle(fontSize: 28.sp),
                                ),
                              ),
                            ),

                            SizedBox(height: 12.h),

                            // Streak Counter Title
                            Text(
                              '$safeStreak Day Streak!',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.plusJakartaSans(
                                color: Colors.white,
                                fontSize: 22.sp,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),

                            SizedBox(height: 4.h),

                            // Subtitle
                            Text(
                              'Check in every day to claim your bonus coin rewards!',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFFFFE58F),
                                fontSize: 12.5.sp,
                                fontWeight: FontWeight.w500,
                              ),
                            ),

                            SizedBox(height: 16.h),

                            // 7-Day Mini Progress Strip
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(7, (idx) {
                                final bool done = isCompleted(idx);
                                final bool isToday = idx == currentIdx;
                                return Container(
                                  margin: EdgeInsets.symmetric(horizontal: 4.w),
                                  width: 28.w,
                                  height: 28.w,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: done
                                        ? const Color(0xFF16A34A)
                                        : (isToday
                                            ? const Color(0xFFFFCC00)
                                            : Colors.white.withValues(alpha: 0.14)),
                                    border: Border.all(
                                      color: done
                                          ? const Color(0xFF86EFAC)
                                          : (isToday
                                              ? Colors.white
                                              : Colors.white.withValues(alpha: 0.25)),
                                      width: 1.2,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: done
                                      ? Icon(
                                          Icons.check_rounded,
                                          color: Colors.white,
                                          size: 14.sp,
                                        )
                                      : Text(
                                          '${idx + 1}',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: isToday
                                                ? const Color(0xFF451010)
                                                : Colors.white.withValues(alpha: 0.85),
                                            fontSize: 11.sp,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                );
                              }),
                            ),
                          ],
                        ),
                      ),

                      SizedBox(height: 22.h),

                      // Section Heading: 7-Day Rewards
                      Text(
                        '7-Day Streak Rewards',
                        style: GoogleFonts.plusJakartaSans(
                          color: const Color(0xFF451010),
                          fontSize: 16.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),

                      SizedBox(height: 12.h),

                      // 7-DAY VERTICAL LIST FORMAT MATCHING SCREENSHOT!
                      Column(
                        children: List.generate(7, (index) {
                          final int dayNum = index + 1;
                          final bool done = isCompleted(index);
                          final bool isToday = index == currentIdx;
                          final int dayCoins = dayNum * SplashService.streakConfig.coins;

                          return _buildVerticalDayRow(
                            context: context,
                            dayNum: dayNum,
                            dayCoins: dayCoins,
                            done: done,
                            isToday: isToday,
                            canClaim: canClaim,
                            isClaiming: isClaiming.value,
                            onClaimTap: handleClaimStreak,
                          );
                        }),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 3. Full-Screen Loading Overlay While Claiming (Just clean centered spinner)
            if (isClaiming.value)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.35),
                  alignment: Alignment.center,
                  child: Container(
                    width: 56.w,
                    height: 56.w,
                    padding: EdgeInsets.all(12.w),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const CircularProgressIndicator(
                      strokeWidth: 3.2,
                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF451010)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // VERTICAL 7-DAY LIST ITEM ROW (EXACT MATCH FOR SCREENSHOT)
  // ---------------------------------------------------------------------------
  Widget _buildVerticalDayRow({
    required BuildContext context,
    required int dayNum,
    required int dayCoins,
    required bool done,
    required bool isToday,
    required bool canClaim,
    required bool isClaiming,
    required VoidCallback onClaimTap,
  }) {
    final bool isActiveToday = isToday && canClaim;

    return Container(
      margin: EdgeInsets.only(bottom: 10.h),
      padding: EdgeInsets.symmetric(horizontal: 13.w, vertical: 11.h),
      decoration: BoxDecoration(
        color: done
            ? const Color(0xFFEBF9F1)
            : (isActiveToday ? const Color(0xFFFFE58F) : Colors.white),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
          color: done
              ? const Color(0xFF86EFAC)
              : (isActiveToday ? const Color(0xFF451010) : const Color(0xFFEADFD5)),
          width: isActiveToday ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          // 1. TV AD Icon
          const _TvAdIconWidget(size: 38),

          SizedBox(width: 14.w),

          // 2. Middle Coin Icon + Reward Coins
          Expanded(
            child: Row(
              children: [
                Image.asset(
                  'assets/icons/money.png',
                  width: 24.w,
                  height: 24.w,
                  fit: BoxFit.contain,
                ),
                SizedBox(width: 7.w),
                Text(
                  '+$dayCoins',
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF451010),
                    fontSize: 17.sp,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),

          // 3. Right Action Button (Watch Ad / Locked / Claimed)
          if (done)
            Container(
              padding: EdgeInsets.symmetric(horizontal: 14.w),
              height: 36.h,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Text(
                'Claimed ✓',
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF15803D),
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w800,
                ),
              ),
            )
          else if (isActiveToday)
            GestureDetector(
              onTap: onClaimTap,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 14.w),
                height: 38.h,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF631818), Color(0xFF451010)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12.r),
                  border: Border.all(
                    color: const Color(0xFFFFCC00),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF451010).withValues(alpha: 0.24),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: isClaiming
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.0,
                          valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFFCC00)),
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.play_arrow_rounded,
                            color: const Color(0xFFFFCC00),
                            size: 16.sp,
                          ),
                          SizedBox(width: 3.w),
                          Text(
                            'Watch Ad',
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white,
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
              ),
            )
          else
            Container(
              padding: EdgeInsets.symmetric(horizontal: 16.w),
              height: 36.h,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFFAF6F0),
                borderRadius: BorderRadius.circular(12.r),
                border: Border.all(color: const Color(0xFFEADFD5), width: 1),
              ),
              child: Text(
                'Locked',
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF6B6A75),
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// TV AD ICON WIDGET (Warm Theme)
// ---------------------------------------------------------------------------
class _TvAdIconWidget extends StatelessWidget {
  const _TvAdIconWidget({this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size.w, size.w * 0.95),
      painter: const _TvAdIconPainter(),
    );
  }
}

class _TvAdIconPainter extends CustomPainter {
  const _TvAdIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final tvPaint = Paint()
      ..color = const Color(0xFF631818)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // 1. Antennas (V shape on top)
    final antennaPath = Path();
    antennaPath.moveTo(w * 0.40, h * 0.30);
    antennaPath.lineTo(w * 0.28, h * 0.10);
    antennaPath.moveTo(w * 0.60, h * 0.30);
    antennaPath.lineTo(w * 0.72, h * 0.10);
    canvas.drawPath(antennaPath, tvPaint);

    // 2. TV Screen Box (Rounded Rectangle)
    final tvRect = RRect.fromLTRBR(
      w * 0.05,
      h * 0.28,
      w * 0.95,
      h * 0.96,
      Radius.circular(8.r),
    );
    canvas.drawRRect(tvRect, tvPaint);

    // 3. AD Text inside TV Screen
    final textPainter = TextPainter(
      text: TextSpan(
        text: 'AD',
        style: GoogleFonts.plusJakartaSans(
          color: const Color(0xFF451010),
          fontSize: (size.width * 0.32).sp,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    );

    textPainter.layout();
    final textOffset = Offset(
      (w - textPainter.width) / 2,
      (h * 0.28 + (h * 0.68 - textPainter.height) / 2),
    );
    textPainter.paint(canvas, textOffset);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
