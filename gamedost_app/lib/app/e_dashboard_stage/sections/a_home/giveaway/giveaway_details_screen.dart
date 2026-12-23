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
import '../../../../../widgets/common/custom_loading.dart';
import '../../../../../widgets/common/custom_status_popup.dart';
import '../../../../../services/trackmyuser_service.dart';
import '../../../../b_splash_stage/splash_service.dart';
import '../../../provider/dashboard_provider.dart';
import '../../b_invite/widgets/leaderboard_timer.dart';
import 'model/giveaway_model.dart';
import 'provider/giveaway_provider.dart';

@RoutePage()
class GiveawayDetailScreen extends HookConsumerWidget {
  const GiveawayDetailScreen({
    super.key,
    required this.giveaway,
    required this.userId,
  });

  final GiveawayModel giveaway;
  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useEffect(() {
      Future.microtask(() {
        ref.invalidate(GiveawayProviders.giveawaysProvider);
        ref.invalidate(GiveawayProviders.joinedProvider((userId, giveaway.id)));
        ref.invalidate(GiveawayProviders.winnersProvider(giveaway.id));
      });
      return null;
    }, const []);

    final isJoining = useState<bool>(false);
    final isClaiming = useState<bool>(false);

    final giveawaysAsync = ref.watch(GiveawayProviders.giveawaysProvider);
    final currentGiveaway = giveawaysAsync.whenOrNull(
          data: (list) {
            final matches = list.where((g) => g.id == giveaway.id);
            return matches.isNotEmpty ? matches.first : giveaway;
          },
        ) ??
        giveaway;

    final serverTime = ref.watch(GiveawayProviders.tickingServerTimeProvider).value;

    final joined = ref.watch(
      GiveawayProviders.joinedProvider((userId, currentGiveaway.id)),
    );

    final winnersAsync = ref.watch(GiveawayProviders.winnersProvider(currentGiveaway.id));
    final currentWinner = winnersAsync.value?.where((w) => w.userId == userId).firstOrNull;

    if (serverTime == null) {
      return const Scaffold(
        backgroundColor: Color(0xFFFAF6F0),
        body: Center(child: GlowLightingSpinner(size: 28)),
      );
    }

    final status = currentGiveaway.getStatus(serverTime);
    final progress = currentGiveaway.totalSlots > 0
        ? (currentGiveaway.joinedCount / currentGiveaway.totalSlots).clamp(0.0, 1.0)
        : 0.0;

    final isLive = status == GiveawayStatus.ongoing;
    final isDeclared = status == GiveawayStatus.declared;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Color(0xFFFAF6F0),
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFFAF6F0),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 8.h),

              // =========================================================
              // Top Header Bar: Modern Back Button + Title + How To
              // =========================================================
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        AutoRouter.of(context).maybePop();
                      },
                      child: Container(
                        width: 42.w,
                        height: 42.w,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFDF9),
                          borderRadius: BorderRadius.circular(14.r),
                          border: Border.all(
                            color: const Color(0xFFEDE6DA),
                            width: 1,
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
                    Expanded(
                      child: Text(
                        'Giveaway Details',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18.5.sp,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF451010),
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        LaunchUrl.inWeb(
                          url: SplashService.getTutorialUrl(
                            'giveaway',
                            SplashService.urlConfig.giveawayTutorial,
                          ),
                          context: context,
                        );
                      },
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 12.w,
                          vertical: 7.h,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8E1),
                          borderRadius: BorderRadius.circular(14.r),
                          border: Border.all(
                            color: const Color(0xFFFFCC00),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.help_outline_rounded,
                              color: const Color(0xFF451010),
                              size: 15.sp,
                            ),
                            SizedBox(width: 5.w),
                            Text(
                              'How To?',
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF451010),
                                fontSize: 11.5.sp,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: 14.h),

              // =========================================================
              // Scrollable Body
              // =========================================================
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.symmetric(horizontal: 16.w),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Top Hero Card (Banner + Progress + Action Button)
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(14.w),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFDF9),
                          borderRadius: BorderRadius.circular(24.r),
                          border: Border.all(
                            color: const Color(0xFFEDE6DA),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF451010).withValues(alpha: 0.06),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Banner Image with Status Badge
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16.r),
                              child: Stack(
                                children: [
                                  AspectRatio(
                                    aspectRatio: 1.75,
                                    child: Image.network(
                                      currentGiveaway.bannerUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                        color: const Color(0xFFFFF8E1),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Icons.card_giftcard_rounded,
                                          color: const Color(0xFF631818),
                                          size: 36.sp,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 10.h,
                                    left: 10.w,
                                    child: Container(
                                      padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 4.h),
                                      decoration: BoxDecoration(
                                        color: isDeclared
                                            ? const Color(0xFFD97706)
                                            : (isLive
                                                ? const Color(0xFFE11D48)
                                                : const Color(0xFF451010)),
                                        borderRadius: BorderRadius.circular(10.r),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (isLive) ...[
                                            Container(
                                              width: 5.w,
                                              height: 5.w,
                                              decoration: const BoxDecoration(
                                                color: Colors.white,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            SizedBox(width: 4.w),
                                          ],
                                          Text(
                                            isDeclared
                                                ? 'RESULTS DECLARED'
                                                : (isLive ? 'LIVE NOW' : 'UPCOMING'),
                                            style: GoogleFonts.plusJakartaSans(
                                              color: Colors.white,
                                              fontSize: 10.sp,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: 0.4,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            SizedBox(height: 16.h),

                            // Slots Header & Numerical Status
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.people_alt_rounded,
                                      color: const Color(0xFF451010),
                                      size: 15.sp,
                                    ),
                                    SizedBox(width: 6.w),
                                    Text(
                                      'Joined Participants:',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF6B6A75),
                                        fontSize: 12.sp,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  '${currentGiveaway.joinedCount} / ${currentGiveaway.totalSlots}',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF451010),
                                    fontSize: 13.sp,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),

                            SizedBox(height: 8.h),

                            // Progress Bar
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6.r),
                              child: Container(
                                height: 6.h,
                                width: double.infinity,
                                color: const Color(0xFFFAF6F0),
                                child: FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: progress,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: isDeclared
                                          ? const Color(0xFFFFCC00)
                                          : const Color(0xFF451010),
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            SizedBox(height: 18.h),

                            // Primary Action Button (Participate / Claim / Status)
                            () {
                              final bool canClaimCoins = isDeclared &&
                                  currentWinner != null &&
                                  currentWinner.status == GiveawayWinnerStatus.pending &&
                                  currentWinner.reward.coins > 0;
                              final bool isRewardClaimed = isDeclared &&
                                  currentWinner != null &&
                                  currentWinner.status == GiveawayWinnerStatus.claimed;
                              final bool isRewardRequested = isDeclared &&
                                  currentWinner != null &&
                                  currentWinner.status == GiveawayWinnerStatus.requested;
                              final bool isRewardShipped = isDeclared &&
                                  currentWinner != null &&
                                  currentWinner.status == GiveawayWinnerStatus.shipped;
                              final bool isRewardDelivered = isDeclared &&
                                  currentWinner != null &&
                                  currentWinner.status == GiveawayWinnerStatus.delivered;

                              final bool canInteract = (isLive && !joined && !isJoining.value) ||
                                  (canClaimCoins && !isClaiming.value);

                              // Compute style attributes
                              Gradient? btnGradient;
                              Color? btnColor;
                              Border? btnBorder;
                              List<BoxShadow>? btnShadow;
                              IconData btnIcon;
                              Color btnTextColor;
                              String btnText;

                              if (canClaimCoins) {
                                btnGradient = const LinearGradient(
                                  colors: [Color(0xFF059669), Color(0xFF10B981)],
                                );
                                btnShadow = [
                                  BoxShadow(
                                    color: const Color(0xFF059669).withValues(alpha: 0.28),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ];
                                btnIcon = Icons.stars_rounded;
                                btnTextColor = Colors.white;
                                btnText = 'Claim ${currentWinner.reward.coins} Coins Now';
                              } else if (isRewardClaimed || isRewardDelivered) {
                                btnColor = const Color(0xFFECFDF5);
                                btnBorder = Border.all(color: const Color(0xFFA7F3D0), width: 1.2);
                                btnIcon = Icons.check_circle_rounded;
                                btnTextColor = const Color(0xFF059669);
                                btnText = isRewardDelivered ? 'Reward Delivered' : 'Reward Claimed';
                              } else if (isRewardShipped) {
                                btnColor = const Color(0xFFE0F2FE);
                                btnBorder = Border.all(color: const Color(0xFFBAE6FD), width: 1.2);
                                btnIcon = Icons.local_shipping_rounded;
                                btnTextColor = const Color(0xFF0284C7);
                                btnText = 'Reward Shipped';
                              } else if (isRewardRequested) {
                                btnColor = const Color(0xFFFFF8E1);
                                btnBorder = Border.all(color: const Color(0xFFFFCC00), width: 1.2);
                                btnIcon = Icons.hourglass_top_rounded;
                                btnTextColor = const Color(0xFF451010);
                                btnText = 'Reward Requested';
                              } else if (isDeclared) {
                                btnGradient = const LinearGradient(
                                  colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                                );
                                btnShadow = [
                                  BoxShadow(
                                    color: const Color(0xFFF59E0B).withValues(alpha: 0.28),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ];
                                btnIcon = Icons.emoji_events_rounded;
                                btnTextColor = Colors.white;
                                btnText = 'Results Declared';
                              } else if (joined) {
                                btnColor = const Color(0xFFECFDF5);
                                btnBorder = Border.all(color: const Color(0xFFA7F3D0), width: 1.2);
                                btnIcon = Icons.check_circle_rounded;
                                btnTextColor = const Color(0xFF059669);
                                btnText = 'You Have Entered (Good Luck!)';
                              } else if (isLive) {
                                btnGradient = const LinearGradient(
                                  colors: [Color(0xFF631818), Color(0xFF451010)],
                                );
                                btnShadow = [
                                  BoxShadow(
                                    color: const Color(0xFF451010).withValues(alpha: 0.24),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ];
                                btnIcon = Icons.card_giftcard_rounded;
                                btnTextColor = Colors.white;
                                btnText = 'Enter Giveaway Now';
                              } else {
                                btnColor = const Color(0xFFFAF6F0);
                                btnBorder = Border.all(color: const Color(0xFFEDE6DA), width: 1.2);
                                btnIcon = Icons.schedule_rounded;
                                btnTextColor = const Color(0xFF6B6A75);
                                btnText = 'Giveaway Starts Soon';
                              }

                              return GestureDetector(
                                onTap: canInteract
                                    ? () async {
                                        HapticFeedback.lightImpact();
                                        if (canClaimCoins) {
                                          isClaiming.value = true;
                                          try {
                                            final String msg = await CloudFunctions.requestClaimGiveawayReward(
                                              currentGiveaway.id,
                                            );
                                            ref.invalidate(GiveawayProviders.winnersProvider(currentGiveaway.id));
                                            ref.invalidate(GiveawayProviders.giveawaysProvider);
                                            CloudFunctions.triggerBalanceRefresh();
                                            if (!context.mounted) return;

                                            CustomStatusPopup.showSuccess(
                                              context: context,
                                              title: 'Reward Claimed! 🎉',
                                              message: msg.isNotEmpty
                                                  ? msg
                                                  : '+${currentWinner.reward.coins} Coins added to your wallet!',
                                            );
                                          } catch (e) {
                                            if (context.mounted) {
                                              CustomStatusPopup.showFailed(
                                                context: context,
                                                title: 'Claim Failed',
                                                message: 'Unable to claim reward. Please try again later.',
                                              );
                                            }
                                          } finally {
                                            isClaiming.value = false;
                                          }
                                        } else if (isLive && !joined) {
                                          isJoining.value = true;
                                          try {
                                            final String res = await CloudFunctions.joinGiveaway(
                                              currentGiveaway.id,
                                            );
                                            TrackMyUserService.triggerDynamicEvent(
                                              screen: 'giveaway',
                                              action: 'giveaway_join_success',
                                            );
                                            ref.invalidate(GiveawayProviders.giveawaysProvider);
                                            ref.invalidate(GiveawayProviders.joinedProvider((userId, currentGiveaway.id)));
                                            if (!context.mounted) return;

                                            CustomStatusPopup.showSuccess(
                                              context: context,
                                              title: 'Giveaway Entered!',
                                              message: res.isNotEmpty ? res : 'You have successfully joined this giveaway!',
                                            );
                                          } catch (e) {
                                            if (context.mounted) {
                                              CustomStatusPopup.showFailed(
                                                context: context,
                                                title: 'Entry Failed',
                                                message: 'Unable to join giveaway. Please check your eligibility and try again.',
                                              );
                                            }
                                          } finally {
                                            isJoining.value = false;
                                          }
                                        }
                                      }
                                    : null,
                                child: Container(
                                  width: double.infinity,
                                  height: 48.h,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    gradient: btnGradient,
                                    color: btnColor,
                                    borderRadius: BorderRadius.circular(16.r),
                                    border: btnBorder,
                                    boxShadow: btnShadow,
                                  ),
                                  child: (isJoining.value || isClaiming.value)
                                      ? SizedBox(
                                          width: 20.w,
                                          height: 20.w,
                                          child: const CircularProgressIndicator(
                                            strokeWidth: 2.2,
                                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                          ),
                                        )
                                      : Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              btnIcon,
                                              color: btnTextColor,
                                              size: 18.sp,
                                            ),
                                            SizedBox(width: 8.w),
                                            Text(
                                              btnText,
                                              style: GoogleFonts.plusJakartaSans(
                                                color: btnTextColor,
                                                fontSize: 14.sp,
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: 0.4,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              );
                            }(),
                          ],
                        ),
                      ),

                      SizedBox(height: 18.h),

                      // 2. Giveaway Description & Timer Card
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(16.w),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFDF9),
                          borderRadius: BorderRadius.circular(22.r),
                          border: Border.all(
                            color: const Color(0xFFEDE6DA),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF451010).withValues(alpha: 0.05),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              currentGiveaway.title,
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF451010),
                                fontSize: 16.sp,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            if (currentGiveaway.description.isNotEmpty) ...[
                              SizedBox(height: 6.h),
                              Text(
                                currentGiveaway.description,
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF6B6A75),
                                  fontSize: 12.sp,
                                  fontWeight: FontWeight.w600,
                                  height: 1.4,
                                ),
                              ),
                            ],

                            // Timer Countdown Box (if not declared)
                            if (!isDeclared) ...[
                              SizedBox(height: 12.h),
                              Container(
                                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFF8E1),
                                  borderRadius: BorderRadius.circular(14.r),
                                  border: Border.all(
                                    color: const Color(0xFFFFCC00),
                                    width: 1.0,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.timer_outlined,
                                      color: const Color(0xFF451010),
                                      size: 16.sp,
                                    ),
                                    SizedBox(width: 6.w),
                                    Text(
                                      isLive ? 'Ends in' : 'Starts in',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF451010),
                                        fontSize: 12.sp,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(width: 10.w),
                                    Expanded(
                                      child: Container(
                                        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF451010),
                                          borderRadius: BorderRadius.circular(10.r),
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: LeaderboardTimer(
                                            leaderboardTimeLeft: isLive
                                                ? currentGiveaway.declaresAt.millisecondsSinceEpoch
                                                : currentGiveaway.startsAt.millisecondsSinceEpoch,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      SizedBox(height: 20.h),

                      // 3. Prizepool / Rewards Section
                      _buildPrizepoolSection(currentGiveaway),

                      // 4. Winners Section (When declared)
                      if (isDeclared) ...[
                        SizedBox(height: 20.h),
                        Row(
                          children: [
                            Container(
                              width: 32.w,
                              height: 32.w,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEFCE8),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFFFEF08A),
                                  width: 1.0,
                                ),
                              ),
                              child: const Icon(
                                Icons.emoji_events_rounded,
                                color: Color(0xFFEAB308),
                                size: 18,
                              ),
                            ),
                            SizedBox(width: 8.w),
                            Text(
                              'Winners Announced',
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF451010),
                                fontSize: 15.sp,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 12.h),
                        _buildWinnersSection(ref, currentGiveaway.id),
                      ],

                      SizedBox(height: 32.h),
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

  // -------------------------------------------------------------
  // DYNAMIC PRIZEPOOL / REWARDS GRID (MATCHING MODERN CARD SYSTEM)
  // -------------------------------------------------------------
  Widget _buildPrizepoolSection(GiveawayModel giveaway) {
    final rewards = giveaway.rewards;
    final List<Map<String, dynamic>> items = [];

    if (rewards.isNotEmpty) {
      for (final r in rewards) {
        items.add({
          'rank': r.productRank,
          'name': r.productName,
          'reward': r.displayReward,
          'image': r.productImage,
          'coins': r.coins,
        });
      }
    } else {
      final pCoins = giveaway.prizeCoins > 0 ? giveaway.prizeCoins : 100;
      items.add({
        'rank': 1,
        'name': 'Grand Prize',
        'reward': '$pCoins Coins',
        'image': '',
        'coins': pCoins,
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 32.w,
              height: 32.w,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFFFFCC00),
                  width: 1.0,
                ),
              ),
              child: const Icon(
                Icons.military_tech_rounded,
                color: Color(0xFF631818),
                size: 18,
              ),
            ),
            SizedBox(width: 8.w),
            Text(
              'Prizepool & Rewards',
              style: GoogleFonts.plusJakartaSans(
                color: const Color(0xFF451010),
                fontSize: 15.sp,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        SizedBox(height: 12.h),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: items.length == 1 ? 1 : 2,
            crossAxisSpacing: 10.w,
            mainAxisSpacing: 10.h,
            childAspectRatio: items.length == 1 ? 4.2 : 2.5,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            final rank = item['rank'];
            final name = item['name'] as String? ?? '';
            final rewardStr = item['reward'] as String;
            final imageUrl = item['image'] as String? ?? '';
            final isTop = rank == 1;

            return Container(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFDF9),
                borderRadius: BorderRadius.circular(16.r),
                border: Border.all(
                  color: isTop ? const Color(0xFFFFCC00) : const Color(0xFFEDE6DA),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF451010).withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // Rank Badge
                  Container(
                    width: 24.w,
                    height: 24.w,
                    decoration: BoxDecoration(
                      gradient: isTop
                          ? const LinearGradient(
                              colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                            )
                          : const LinearGradient(
                              colors: [Color(0xFF631818), Color(0xFF451010)],
                            ),
                      borderRadius: BorderRadius.circular(7.r),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$rank',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  SizedBox(width: 8.w),

                  // Product Icon / Image
                  if (imageUrl.isNotEmpty && imageUrl.startsWith('http'))
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8.r),
                      child: Image.network(
                        imageUrl,
                        width: 28.w,
                        height: 28.w,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Image.asset(
                          'assets/icons/money.png',
                          width: 22.w,
                          height: 22.w,
                          fit: BoxFit.contain,
                        ),
                      ),
                    )
                  else
                    Container(
                      width: 28.w,
                      height: 28.w,
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                      alignment: Alignment.center,
                      child: Image.asset(
                        'assets/icons/money.png',
                        width: 20.w,
                        height: 20.w,
                        fit: BoxFit.contain,
                      ),
                    ),

                  SizedBox(width: 8.w),

                  // Name & Coins Details
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (name.isNotEmpty && !RegExp(r'^\d+$').hasMatch(name)) ...[
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF451010),
                              fontSize: 11.5.sp,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            rewardStr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF059669),
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ] else ...[
                          Text(
                            rewardStr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF451010),
                              fontSize: 11.5.sp,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  // -------------------------------------------------------------
  // WINNERS LIST SECTION (CLEAN MODERN WHITE CARDS)
  // -------------------------------------------------------------
  Widget _buildWinnersSection(WidgetRef ref, String giveawayId) {
    final winnersAsync = ref.watch(GiveawayProviders.winnersProvider(giveawayId));

    return winnersAsync.when(
      loading: () => const Center(child: GlowLightingSpinner(size: 22)),
      error: (_, __) => Text(
        'Unable to load winners',
        style: GoogleFonts.plusJakartaSans(color: const Color(0xFF6B6A75), fontSize: 12.sp),
      ),
      data: (winners) {
        if (winners.isEmpty) {
          return Container(
            width: double.infinity,
            padding: EdgeInsets.all(14.w),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFDF9),
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(color: const Color(0xFFEDE6DA), width: 1.0),
            ),
            child: Text(
              'No winners declared yet.',
              style: GoogleFonts.plusJakartaSans(color: const Color(0xFF6B6A75), fontSize: 12.sp, fontWeight: FontWeight.w600),
            ),
          );
        }

        return ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: winners.length,
          separatorBuilder: (_, __) => SizedBox(height: 8.h),
          itemBuilder: (context, index) {
            final w = winners[index];
            final rank = w.reward.productRank;
            final isSelf = w.userId == userId;

            Color statusBg;
            Color statusText;
            String statusLabel;

            switch (w.status) {
              case GiveawayWinnerStatus.claimed:
                statusBg = const Color(0xFFECFDF5);
                statusText = const Color(0xFF059669);
                statusLabel = 'Claimed';
                break;
              case GiveawayWinnerStatus.pending:
                statusBg = const Color(0xFFFEFCE8);
                statusText = const Color(0xFFD97706);
                statusLabel = isSelf ? 'Tap Claim' : 'Pending';
                break;
              case GiveawayWinnerStatus.shipped:
                statusBg = const Color(0xFFE0F2FE);
                statusText = const Color(0xFF0284C7);
                statusLabel = 'Shipped';
                break;
              case GiveawayWinnerStatus.delivered:
                statusBg = const Color(0xFFECFDF5);
                statusText = const Color(0xFF059669);
                statusLabel = 'Delivered';
                break;
              case GiveawayWinnerStatus.cancelled:
                statusBg = const Color(0xFFFEE2E2);
                statusText = const Color(0xFFDC2626);
                statusLabel = 'Cancelled';
                break;
              case GiveawayWinnerStatus.requested:
              default:
                statusBg = const Color(0xFFFFF8E1);
                statusText = const Color(0xFF451010);
                statusLabel = 'Requested';
                break;
            }

            return Container(
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 11.h),
              decoration: BoxDecoration(
                color: isSelf ? const Color(0xFFFFF8E1) : const Color(0xFFFFFDF9),
                borderRadius: BorderRadius.circular(16.r),
                border: Border.all(
                  color: isSelf ? const Color(0xFFFFCC00) : const Color(0xFFEDE6DA),
                  width: isSelf ? 1.4 : 1.1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isSelf
                        ? const Color(0xFF451010).withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.02),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // Rank Label
                  Container(
                    width: 28.w,
                    height: 28.w,
                    decoration: BoxDecoration(
                      color: rank == 1
                          ? const Color(0xFFFFF8E1)
                          : const Color(0xFFFAF6F0),
                      borderRadius: BorderRadius.circular(8.r),
                      border: Border.all(
                        color: rank == 1
                            ? const Color(0xFFFFCC00)
                            : const Color(0xFFEDE6DA),
                        width: 1.0,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '#$rank',
                      style: GoogleFonts.plusJakartaSans(
                        color: rank == 1 ? const Color(0xFFD97706) : const Color(0xFF451010),
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  SizedBox(width: 10.w),

                  // Trophy Icon
                  Container(
                    width: 32.w,
                    height: 32.w,
                    decoration: BoxDecoration(
                      color: isSelf ? const Color(0xFF451010) : const Color(0xFFFFF8E1),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.emoji_events_rounded,
                      color: isSelf ? const Color(0xFFFFCC00) : const Color(0xFF451010),
                      size: 17.sp,
                    ),
                  ),
                  SizedBox(width: 10.w),

                  // Winner Identity & Prize
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSelf
                              ? '${w.name.isNotEmpty ? w.name : 'You'} (You)'
                              : (w.name.isNotEmpty
                                  ? w.name
                                  : (w.userId.length > 6
                                      ? '${w.userId.substring(0, 3)}***${w.userId.substring(w.userId.length - 3)}'
                                      : w.userId)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF451010),
                            fontSize: 12.5.sp,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 2.h),
                        Row(
                          children: [
                            Image.asset(
                              'assets/icons/money.png',
                              width: 13.w,
                              height: 13.w,
                              fit: BoxFit.contain,
                            ),
                            SizedBox(width: 4.w),
                            Text(
                              w.reward.displayReward,
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF059669),
                                fontSize: 11.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 8.w),

                  // Status Pill
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 4.h),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                    child: Text(
                      statusLabel,
                      style: GoogleFonts.plusJakartaSans(
                        color: statusText,
                        fontSize: 10.5.sp,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
