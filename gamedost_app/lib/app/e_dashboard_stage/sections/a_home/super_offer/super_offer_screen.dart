import 'dart:async';
import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../provider/dashboard_provider.dart';
import '../../../../b_splash_stage/splash_service.dart';
import 'super_offer_model.dart';
import 'super_offer_provider.dart';
import '../arrow_wave/arrow_wave_provider.dart';
import 'super_offer_widget.dart';
import 'super_offer_step2_list_screen.dart';
import '../../../../../widgets/common/shimmer_tag.dart';
import '../../../../../widgets/common/screen_banner_widget.dart';
import '../../../../../widgets/ads/topon_native_ad_card.dart';
import '../../../../../utils/constant/constant.dart';
import '../../../../../utils/routes/routes_import.gr.dart';
import '../widgets/daily_checkin_sheet.dart';

@RoutePage()
class SuperOfferScreen extends HookConsumerWidget {
  const SuperOfferScreen({super.key, required this.userId});

  final String userId;

  static Future<List<String>> checkAndDeductUninstalledOffers(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) {
    return SuperOfferStep2ListScreen.checkAndDeductUninstalledOffers(context, ref, userId);
  }

  String _translate(String key, String fallback) {
    final val = key.tr();
    return val == key ? fallback : val;
  }

  void _showOffersCompletedInfo(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24.r),
          side: const BorderSide(
            color: Color(0xFFEDE6DA),
            width: 1,
          ),
        ),
        backgroundColor: Colors.white,
        child: Padding(
          padding: EdgeInsets.all(22.w),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38.w,
                    height: 38.w,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.task_alt_rounded,
                      color: const Color(0xFFD97706),
                      size: 20.sp,
                    ),
                  ),
                  SizedBox(width: 10.w),
                  Text(
                    'Offers Completed',
                    style: GoogleFonts.plusJakartaSans(
                      color: const Color(0xFF451010),
                      fontSize: 18.sp,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12.h),
              Text(
                'This shows the total number of Super Offers and Daily Tasks you have successfully completed.',
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF6B6A75),
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                ),
              ),
              SizedBox(height: 20.h),
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  width: double.infinity,
                  height: 46.h,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF451010),
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                  child: Text(
                    'Got It',
                    style: GoogleFonts.plusJakartaSans(
                      color: Colors.white,
                      fontSize: 14.5.sp,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }



  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scrollController = useScrollController();
    final topPadding = MediaQuery.of(context).padding.top;

    final animController = useAnimationController(
      duration: const Duration(milliseconds: 550),
    );

    final effectiveUid = userId.isNotEmpty ? userId : (FirebaseAuth.instance.currentUser?.uid ?? '');
    final pendingOffersAsync = ref.watch(pendingOffersProvider(effectiveUid));

    // Local saved offers are synchronously available on frame 0 to avoid flashing "Complete Now" while network syncs
    final localSavedOffers = SuperOfferStep2ListScreen.getSavedOffers(effectiveUid);
    final serverOffers = pendingOffersAsync.value ?? [];

    final Map<String, Map<String, dynamic>> mergedOffersMap = {};
    for (final o in localSavedOffers) {
      final key = (o['packageName'] ?? o['appName'] ?? o['superOfferId'] ?? '').toString().trim().toLowerCase();
      if (key.isNotEmpty) mergedOffersMap[key] = Map<String, dynamic>.from(o);
    }
    for (final o in serverOffers) {
      final key = (o['packageName'] ?? o['appName'] ?? o['superOfferId'] ?? '').toString().trim().toLowerCase();
      if (key.isNotEmpty) {
        if (mergedOffersMap.containsKey(key)) {
          final localItem = mergedOffersMap[key]!;
          final bool isLocalProofSubmitted = (localItem['proofSubmitted'] == true) ||
              localItem['proofStatus'] == 'pending' ||
              localItem['proofStatus'] == 'approved';

          mergedOffersMap[key] = {
            ...localItem,
            ...o,
            if (isLocalProofSubmitted) ...{
              'proofSubmitted': true,
              'proofStatus': (o['proofStatus'] == 'approved' || o['proofStatus'] == 'rejected')
                  ? o['proofStatus']
                  : (localItem['proofStatus'] ?? 'pending'),
            },
          };
        } else {
          mergedOffersMap[key] = Map<String, dynamic>.from(o);
        }
      }
    }
    final List<Map<String, dynamic>> rawPendingList = mergedOffersMap.values.toList();

    final List<Map<String, dynamic>> pendingList = rawPendingList
        .where((item) {
          final ip = item['packageName']?.toString().trim().toLowerCase() ?? '';
          final iname = item['appName']?.toString().trim().toLowerCase() ?? '';
          final status = item['status']?.toString().toLowerCase().trim() ?? '';
          if (status == 'removed' || status == 'uninstalled') return false;
          if (SuperOfferStep2ListScreen.isPackageLocallyUninstalled(ip) ||
              SuperOfferStep2ListScreen.isPackageLocallyUninstalled(iname)) {
            return false;
          }
          return true;
        })
        .toList()
      ..sort((a, b) {
        final timeA = (a['savedAt'] as num?)?.toInt() ??
            SuperOfferStep2ListScreen.getSavedTimestampMs(
              a['installedAt'] ?? a['createdAt'] ?? a['lastActivity'] ?? a['installTimeText'],
            );
        final timeB = (b['savedAt'] as num?)?.toInt() ??
            SuperOfferStep2ListScreen.getSavedTimestampMs(
              b['installedAt'] ?? b['createdAt'] ?? b['lastActivity'] ?? b['installTimeText'],
            );
        return timeB.compareTo(timeA); // Latest first!
      });

    final lifecycleState = useAppLifecycleState();
    useValueChanged<AppLifecycleState?, void>(lifecycleState, (_, __) {
      if (lifecycleState == AppLifecycleState.resumed) {
        checkAndDeductUninstalledOffers(context, ref, effectiveUid);
        ref.invalidate(superOfferVerifierProvider(effectiveUid));
        ref.invalidate(pendingOffersProvider(effectiveUid));
        ref.invalidate(DashboardService.userDataProvider(effectiveUid));
      }
    });

    useEffect(() {
      animController.forward();
      Future.microtask(() {
        if (context.mounted) {
          checkAndDeductUninstalledOffers(context, ref, effectiveUid);
        }
        ref.invalidate(superOfferVerifierProvider(effectiveUid));
        ref.invalidate(pendingOffersProvider(effectiveUid));
        ref.invalidate(DashboardService.userDataProvider(effectiveUid));
      });
      return () {
        ref.read(superOfferScreenLoadingProvider.notifier).state = false;
      };
    }, [effectiveUid]);

    final contentSlideAnim = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: animController,
      curve: const Interval(0.1, 1.0, curve: Curves.easeOutCubic),
    ));

    final contentFadeAnim = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: animController,
      curve: const Interval(0.1, 0.85, curve: Curves.easeOut),
    ));

    final userAsync = ref.watch(DashboardService.userDataProvider(userId));
    final liveGems = userAsync.maybeWhen(
      data: (user) => user.gems,
      orElse: () => 0,
    );

    final superOfferVerifierAsync = ref.watch(superOfferVerifierProvider(effectiveUid));
    final completedSuperOffersCount = superOfferVerifierAsync.maybeWhen(
      data: (so) => so.completedSuperOffers,
      orElse: () => 0,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFFFFDF7),
        body: Stack(
          children: [
            // 1. Premium Gaming Background with Top & Bottom Golden Waves
            Positioned.fill(
              child: Container(
                color: const Color(0xFFFFFDF7),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 220.h,
              child: CustomPaint(
                painter: _TopGoldenWavePainter(),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 110.h,
              child: CustomPaint(
                painter: _BottomGoldenWavePainter(),
              ),
            ),

            // 2. Main Content
            Positioned.fill(
              child: FadeTransition(
                opacity: contentFadeAnim,
                child: SlideTransition(
                  position: contentSlideAnim,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return RefreshIndicator(
                        color: const Color(0xFF650D12),
                        backgroundColor: Colors.white,
                        onRefresh: () async {
                          ref.invalidate(DashboardService.userDataProvider(effectiveUid));
                          ref.invalidate(superOfferVerifierProvider(effectiveUid));
                          ref.invalidate(arrowWaveVerifierProvider(effectiveUid));
                          ref.invalidate(pendingOffersProvider(effectiveUid));
                          await SuperOfferStep2ListScreen.syncSavedOffers(effectiveUid);
                        },
                        child: SingleChildScrollView(
                          controller: scrollController,
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight,
                            ),
                            child: Column(
                              children: [
                                // 1. Top Gaming Header Bar + Floating Statistics Card
                                Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    16.w,
                                    topPadding + 10.h,
                                    16.w,
                                    14.h,
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      // Top Bar: Circular Back Button + Diamond Balance Card with + Button
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          GestureDetector(
                                            onTap: () {
                                              HapticFeedback.lightImpact();
                                              AutoRouter.of(context).maybePop();
                                            },
                                            child: Container(
                                              width: 44.w,
                                              height: 44.w,
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: const Color(0xFFFFD000).withValues(alpha: 0.5),
                                                  width: 1.2,
                                                ),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: const Color(0xFF650D12).withValues(alpha: 0.12),
                                                    blurRadius: 12,
                                                    offset: const Offset(0, 4),
                                                  ),
                                                ],
                                              ),
                                              child: Icon(
                                                Icons.arrow_back_rounded,
                                                color: const Color(0xFF650D12),
                                                size: 21.sp,
                                              ),
                                            ),
                                          ),
                                          _AvailableGemsBadge(
                                            gems: liveGems,
                                            onPlusTap: () {
                                              HapticFeedback.lightImpact();
                                              final cfg = SplashService.superOfferConfig;
                                              AutoRouter.of(context).push(
                                                ArrowWaveScreenRoute(
                                                  userId: effectiveUid,
                                                  gameGems: (cfg['gameGems'] as num?)?.toInt() ?? 1,
                                                  installGems: (cfg['installGems'] as num?)?.toInt() ?? 5,
                                                  dailyGemsForInstall: (cfg['dailyGemsForInstall'] as num?)?.toInt() ?? 2,
                                                  gemsRequired: (cfg['gemsRequired'] as num?)?.toInt() ?? 27,
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                      SizedBox(height: 18.h),
                                      _buildStatsCard(
                                        context,
                                        SuperOfferModel(
                                          gems: liveGems,
                                          completedSuperOffers: completedSuperOffersCount,
                                          streak: userAsync.maybeWhen(
                                            data: (u) => u.streak,
                                            orElse: () => 0,
                                          ),
                                          dailyGems: 0,
                                        ),
                                        ref,
                                      ),
                                    ],
                                  ),
                                ),

                                // 2. Main Offer & Pending Tasks Body
                                Padding(
                                  padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 0),
                                  child: Column(
                                    children: [
                                        // Admin Banner (if configured)
                                        const ScreenBannerWidget(
                                          screenKey: 'superOfferScreen',
                                          margin: EdgeInsets.only(bottom: 14),
                                        ),
                                      ref.watch(superOfferVerifierProvider(effectiveUid)).when(
                                            skipLoadingOnRefresh: true,
                                            skipLoadingOnReload: true,
                                            data: (SuperOfferSet superOffer) {

                                              if (superOffer.coins == 0 ||
                                                  superOffer.gemsRequired == 0) {
                                                return _buildNoTasksWidget();
                                              }

                                              // When screenshot proof is pending (awaiting submission, under review, or rejected),
                                              // show "No Task Available" until the proof is approved.
                                              final bool hasPendingScreenshot = pendingList.any((e) {
                                                final status = e['status']?.toString().toLowerCase().trim() ?? '';
                                                if (status == 'removed' || status == 'uninstalled' || e['isRemoved'] == true) {
                                                  return false;
                                                }

                                                final snap = e['configSnapshot'];
                                                final int? m = (snap is Map && snap['activeMethod'] != null)
                                                    ? (snap['activeMethod'] as num?)?.toInt()
                                                    : ((e['activeMethod'] as num?)?.toInt() ?? (SplashService.superOfferConfig['activeMethod'] as num?)?.toInt());

                                                final bool isScreenshotVerif = (snap is Map && snap['screenshotVerificationEnabled'] != null)
                                                    ? (snap['screenshotVerificationEnabled'] != false)
                                                    : ((e['isVerificationEnabled'] != false) && (SplashService.superOfferConfig['screenshotVerificationEnabled'] != false));

                                                final bool isScreenshotOn = (m == 4) || (m == null && isScreenshotVerif);
                                                if (!isScreenshotOn) return false;

                                                final proofStatus = e['proofStatus']?.toString().toLowerCase().trim() ?? '';
                                                final bool isProofSubmitted = (e['proofSubmitted'] == true) || proofStatus == 'pending' || proofStatus == 'approved' || proofStatus == 'completed';
                                                final bool isProofRejected = proofStatus == 'rejected';
                                                final bool isAwaitingSubmission = !isProofSubmitted && !isProofRejected;
                                                return isAwaitingSubmission;
                                              });

                                              if (hasPendingScreenshot) {
                                                return _buildNoTasksWidget(
                                                  title: 'No Offers Available',
                                                  subtitle: 'No new offers available right now. Complete pending offers to earn points.',
                                                );
                                              }
 
                                              final config = SplashService.superOfferConfig;
                                              final gameGemsVal =
                                                  (config['gameGems'] as num?)?.toInt() ?? 1;
                                              final installGemsVal =
                                                  (config['installGems'] as num?)?.toInt() ?? 5;
                                              final dailyGemsForInstallVal =
                                                  (config['dailyGemsForInstall'] as num?)
                                                          ?.toInt() ??
                                                      2;
 
                                              return SuperOfferWidget(
                                                coins: superOffer.coins,
                                                gems: liveGems,
                                                gemsRequired: superOffer.gemsRequired,
                                                adsRequired: superOffer.adsRequired,
                                                installTask: superOffer.installTask,
                                                superOfferVerificationEnabled: superOffer.superOfferVerificationEnabled,
                                                userId: effectiveUid,
                                                dailyGemsForInstall: dailyGemsForInstallVal,
                                                gameGems: gameGemsVal,
                                                installGems: installGemsVal,
                                                eligible: superOffer.eligible,
                                                lastClaimedAt: superOffer.lastClaimedAt,
                                                hoursGap: superOffer.hoursGap,
                                                gapMinutes: superOffer.gapMinutes,
                                                isUnlocked: superOffer.isUnlocked,
                                                limitType: superOffer.limitType,
                                              );
                                            },
                                            error: (_, __) => _buildNoTasksWidget(),
                                            loading: () => const SuperOfferShimmer(),
                                          ),

                                       if (pendingList.isNotEmpty) ...[
                                         SizedBox(height: 18.h),
                                         _buildPendingTasksCard(context, ref, pendingList),
                                       ],
                                      ],
                                    ),
                                  ),

                                  // Native Ad at the bottom of Super Offer Screen
                                  Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 16.w),
                                    child: ToponNativeAdCard(
                                      isEnabled: AdKeys.isSuperOfferNativeEnabled,
                                      margin: EdgeInsets.only(top: 16.h),
                                    ),
                                  ),

                                  SizedBox(height: 60.h),
                                ],
                              ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),


          ],
        ),
      ),
    );
  }

  // Premium Gaming Statistics Card with Overlapping Dark Maroon Header Pill
  Widget _buildStatsCard(BuildContext context, SuperOfferModel offerData, WidgetRef ref) {
    final userAsync = ref.watch(DashboardService.userDataProvider(userId));
    final liveStreak = userAsync.maybeWhen(
      data: (user) => user.streak,
      orElse: () => offerData.streak,
    );
    final liveStreakClaimed = userAsync.maybeWhen(
      data: (user) => user.streakClaimed,
      orElse: () => false,
    );

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        Container(
          margin: EdgeInsets.only(top: 16.h),
          padding: EdgeInsets.fromLTRB(12.w, 30.h, 12.w, 14.h),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(26.r),
            border: Border.all(
              color: const Color(0xFFFFD000),
              width: 1.6,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF650D12).withValues(alpha: 0.10),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: const Color(0xFFFFB800).withValues(alpha: 0.14),
                blurRadius: 14,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: IntrinsicHeight(
            child: Row(
              children: [
                // 1. COMPLETED CARD
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      _showOffersCompletedInfo(context);
                    },
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 10.h),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFDF7),
                        borderRadius: BorderRadius.circular(18.r),
                        border: Border.all(
                          color: const Color(0xFFFFD000).withValues(alpha: 0.45),
                          width: 1.1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42.w,
                            height: 42.w,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFFFD000), Color(0xFFFFB800)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFFFB800).withValues(alpha: 0.35),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            padding: EdgeInsets.all(8.r),
                            child: Image.asset(
                              'assets/icons/donee.png',
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.verified_rounded,
                                color: Color(0xFF650D12),
                                size: 22,
                              ),
                            ),
                          ),
                          SizedBox(width: 9.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  offerData.completedSuperOffers.toString(),
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF650D12),
                                    fontSize: 20.sp,
                                    fontWeight: FontWeight.w900,
                                    height: 1.05,
                                  ),
                                ),
                                SizedBox(height: 2.h),
                                Row(
                                  children: [
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          _translate('completed', 'Completed'),
                                          maxLines: 1,
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFF650D12).withValues(alpha: 0.72),
                                            fontSize: 10.5.sp,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: 3.w),
                                    Icon(
                                      Icons.info_outline_rounded,
                                      color: const Color(0xFF650D12).withValues(alpha: 0.55),
                                      size: 12.sp,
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

                // Golden Vertical Divider
                Container(
                  width: 1.5,
                  margin: EdgeInsets.symmetric(horizontal: 8.w, vertical: 8.h),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFFFFD000).withValues(alpha: 0.1),
                        const Color(0xFFFFB800),
                        const Color(0xFFFFD000).withValues(alpha: 0.1),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),

                // 2. STREAK CARD
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      DailyCheckInPopup.show(
                        context: context,
                        streak: liveStreak,
                        streakClaimed: liveStreakClaimed,
                        userId: userId,
                      );
                    },
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 10.h),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFDF7),
                        borderRadius: BorderRadius.circular(18.r),
                        border: Border.all(
                          color: const Color(0xFFFFD000).withValues(alpha: 0.45),
                          width: 1.1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42.w,
                            height: 42.w,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF5CC),
                              borderRadius: BorderRadius.circular(13.r),
                              border: Border.all(
                                color: const Color(0xFFFFD000),
                                width: 1.2,
                              ),
                            ),
                            padding: EdgeInsets.all(6.r),
                            child: const CustomPaint(
                              painter: _CustomStreakFlamePainter(),
                            ),
                          ),
                          SizedBox(width: 9.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$liveStreak ${liveStreak == 1 ? "Day" : "Days"}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF650D12),
                                    fontSize: 17.sp,
                                    fontWeight: FontWeight.w900,
                                    height: 1.05,
                                  ),
                                ),
                                SizedBox(height: 2.h),
                                Text(
                                  _translate('streak', 'Streak'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF650D12).withValues(alpha: 0.72),
                                    fontSize: 11.sp,
                                    fontWeight: FontWeight.w700,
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
              ],
            ),
          ),
        ),

        // Overlapping Dark Maroon Header Pill ("Your Statistics")
        Positioned(
          top: 0,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 7.h),
            decoration: BoxDecoration(
              color: const Color(0xFF650D12),
              borderRadius: BorderRadius.circular(22.r),
              border: Border.all(
                color: const Color(0xFFFFD000),
                width: 1.6,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF650D12).withValues(alpha: 0.25),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.bar_chart_rounded,
                  color: const Color(0xFFFFD000),
                  size: 16.sp,
                ),
                SizedBox(width: 6.w),
                Text(
                  'Your Statistics',
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white,
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPendingTasksCard(
    BuildContext context,
    WidgetRef ref,
    List<Map<String, dynamic>> pendingList,
  ) {
    if (pendingList.isEmpty) return const SizedBox.shrink();
    final effectiveUid = userId.isNotEmpty ? userId : (FirebaseAuth.instance.currentUser?.uid ?? '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header: "Pending Offers" + Active badge
        Row(
          children: [
            Text(
              'Pending Offers',
              style: GoogleFonts.plusJakartaSans(
                color: const Color(0xFF451010),
                fontSize: 17.sp,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(width: 8.w),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 3.h),
              decoration: BoxDecoration(
                color: const Color(0xFF451010),
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Text(
                '${pendingList.length} Active',
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFFFFCC00),
                  fontSize: 10.5.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: 10.h),

        // Soft Warning Box
        Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(horizontal: 13.w, vertical: 10.h),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF5F7),
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(
              color: const Color(0xFFFECDD3),
              width: 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: const Color(0xFFE11D48),
                size: 20.sp,
              ),
              SizedBox(width: 9.w),
              Expanded(
                child: Text(
                  'Do not uninstall the apps until all the tasks are completed.',
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFFBE123C),
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 12.h),

        // Pending Offer Cards List
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: pendingList.length,
          separatorBuilder: (_, __) => SizedBox(height: 12.h),
          itemBuilder: (context, index) {
            final item = pendingList[index];
            return _buildSinglePendingOfferCard(context, ref, item, effectiveUid);
          },
        ),
      ],
    );
  }

  Widget _buildSinglePendingOfferCard(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> item,
    String effectiveUid,
  ) {
    final pkg = item['packageName']?.toString().trim() ?? '';
    final appName = item['appName']?.toString().trim() ?? 'Offer App';
    final rawTime = item['installTimeText'] ?? item['installedAt'] ?? item['savedAt'];
    final installTimeText = SuperOfferStep2ListScreen.formatInstallTime(
      rawTime,
      savedAtMs: item['savedAt'] as int?,
    );

    final dynamic snap = item['configSnapshot'];
    final Map<String, dynamic> itemConfig = (snap is Map && snap.isNotEmpty)
        ? Map<String, dynamic>.from(snap)
        : SplashService.superOfferConfig;

    final int itemMethod = (itemConfig['activeMethod'] as num?)?.toInt() ??
        (SplashService.superOfferConfig['activeMethod'] as num?)?.toInt() ??
        ((itemConfig['screenshotVerificationEnabled'] == false) ? 3 : 4);

    final bool hasScreenshot = (itemMethod == 4) &&
        (itemConfig['screenshotVerificationEnabled'] != false) &&
        (item['isVerificationEnabled'] != false);

    final bool isMultiStep = (itemMethod == 3 || itemMethod == 4);
    final dynamic rawUsageSteps = itemConfig['usageSteps'];
    final int usageCount = (isMultiStep && rawUsageSteps is List && rawUsageSteps.isNotEmpty)
        ? rawUsageSteps.length
        : (isMultiStep ? 3 : 0);

    // Total tasks = 1 (Install) + (hasScreenshot ? 1 : 0) + usageCount
    final int totalTasks = 1 + (hasScreenshot ? 1 : 0) + usageCount;

    // Proof status & progress
    final localOffers = SuperOfferStep2ListScreen.getSavedOffers(effectiveUid);
    final localMatch = localOffers.firstWhere(
      (l) => l['packageName']?.toString().toLowerCase().trim() == pkg.toLowerCase().trim(),
      orElse: () => item,
    );
    final effectiveItem = (localMatch['proofSubmitted'] == true && item['proofSubmitted'] != true)
        ? localMatch
        : item;

    final rawProofStatus = (effectiveItem['proofStatus'] ?? item['proofStatus'])?.toString().toLowerCase().trim() ?? '';
    final bool isProofSub = (effectiveItem['proofSubmitted'] == true) ||
        (item['proofSubmitted'] == true) ||
        (localMatch['proofSubmitted'] == true) ||
        rawProofStatus == 'pending' ||
        rawProofStatus == 'approved';

    final bool isApproved = rawProofStatus == 'approved' || !hasScreenshot;
    final bool isPending = hasScreenshot && (rawProofStatus == 'pending' || (isProofSub && rawProofStatus != 'approved' && rawProofStatus != 'rejected'));
    final bool isRejected = hasScreenshot && rawProofStatus == 'rejected';

    // Completed usage steps
    final cSteps = SuperOfferStep2ListScreen.getCompletedUsageSteps(effectiveUid, pkg);
    final sSteps = SuperOfferStep2ListScreen.getSkippedUsageSteps(effectiveUid, pkg);
    final int usageCompleted = (cSteps.length + sSteps.length);

    // Completed tasks = 1 (Install) + (isApproved && hasScreenshot ? 1 : 0) + usageCompleted
    int completedTasks = 1;
    if (hasScreenshot && isApproved) {
      completedTasks += 1;
    }
    completedTasks += usageCompleted;
    if (completedTasks > totalTasks) completedTasks = totalTasks;

    final double progress = totalTasks > 0 ? (completedTasks / totalTasks) : 0.0;

    // Action text, icon, and colors for light theme
    String actionText = 'Submit proof screenshot';
    IconData actionIcon = Icons.auto_awesome;
    Color actionColor = const Color(0xFFD97706);
    Color actionBgColor = const Color(0xFFFFFBEB);
    Color actionBorderColor = const Color(0xFFFDE68A);

    if (hasScreenshot) {
      if (isApproved) {
        if (usageCompleted >= usageCount) {
          actionText = 'All tasks completed';
          actionIcon = Icons.check_circle_rounded;
          actionColor = const Color(0xFF16A34A);
          actionBgColor = const Color(0xFFF0FDF4);
          actionBorderColor = const Color(0xFFBBF7D0);
        } else {
          actionText = 'Proof approved - Complete next tasks';
          actionIcon = Icons.check_circle_rounded;
          actionColor = const Color(0xFF16A34A);
          actionBgColor = const Color(0xFFF0FDF4);
          actionBorderColor = const Color(0xFFBBF7D0);
        }
      } else if (isPending) {
        actionText = 'Proof under review';
        actionIcon = Icons.hourglass_top_rounded;
        actionColor = const Color(0xFF2563EB);
        actionBgColor = const Color(0xFFEFF6FF);
        actionBorderColor = const Color(0xFFBFDBFE);
      } else if (isRejected) {
        actionText = 'Proof rejected - Re-submit screenshot';
        actionIcon = Icons.error_outline_rounded;
        actionColor = const Color(0xFFDC2626);
        actionBgColor = const Color(0xFFFEF2F2);
        actionBorderColor = const Color(0xFFFECACA);
      } else {
        actionText = 'Submit proof screenshot';
        actionIcon = Icons.auto_awesome;
        actionColor = const Color(0xFFD97706);
        actionBgColor = const Color(0xFFFFFBEB);
        actionBorderColor = const Color(0xFFFDE68A);
      }
    } else {
      if (usageCompleted >= usageCount) {
        actionText = 'All tasks completed';
        actionIcon = Icons.check_circle_rounded;
        actionColor = const Color(0xFF16A34A);
        actionBgColor = const Color(0xFFF0FDF4);
        actionBorderColor = const Color(0xFFBBF7D0);
      } else {
        actionText = 'Use app to get more coins';
        actionIcon = Icons.play_circle_outline_rounded;
        actionColor = const Color(0xFF451010);
        actionBgColor = const Color(0xFFFFF8E1);
        actionBorderColor = const Color(0xFFFFCC00);
      }
    }

    final rawIcon = item['appIcon']?.toString();
    final bool hasValidIcon = rawIcon != null &&
        rawIcon.trim().isNotEmpty &&
        (rawIcon.startsWith('http://') || rawIcon.startsWith('https://'));

    return GestureDetector(
      onTap: () async {
        HapticFeedback.lightImpact();
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => SuperOfferStep2ListScreen(
              userId: effectiveUid,
              coins: (item['coins'] as num?)?.toInt() ?? 0,
              packageName: pkg,
              appName: appName,
              installTimeText: installTimeText,
              appIconUrl: hasValidIcon ? rawIcon : null,
              initialProofStatus: item['proofStatus']?.toString(),
              initialRejectionReason: item['rejectionReason']?.toString(),
            ),
          ),
        );
        if (!context.mounted) return;
        try {
          ref.invalidate(superOfferVerifierProvider(effectiveUid));
          ref.invalidate(pendingOffersProvider(effectiveUid));
          ref.invalidate(DashboardService.userDataProvider(effectiveUid));
          refreshSuperOfferProviders(ref, effectiveUid, force: true);
          SuperOfferStep2ListScreen.syncSavedOffers(effectiveUid);
        } catch (_) {}
      },
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(16.w),
        decoration: BoxDecoration(
          color: const Color(0xFFFAF6F0),
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(
            color: const Color(0xFFEDE6DA),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: App Info + Chevron
            Row(
              children: [
                Container(
                  width: 46.w,
                  height: 46.w,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFFDE68A),
                      width: 1,
                    ),
                  ),
                  child: Center(
                    child: hasValidIcon
                        ? ClipOval(
                            child: Image.network(
                              rawIcon,
                              width: 46.w,
                              height: 46.w,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.card_giftcard_rounded,
                                color: const Color(0xFFD97706),
                                size: 24.sp,
                              ),
                            ),
                          )
                        : Icon(
                            Icons.card_giftcard_rounded,
                            color: const Color(0xFFD97706),
                            size: 24.sp,
                          ),
                  ),
                ),
                SizedBox(width: 14.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        appName,
                        style: GoogleFonts.plusJakartaSans(
                          color: const Color(0xFF451010),
                          fontSize: 16.sp,
                          fontWeight: FontWeight.w800,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: 3.h),
                      Row(
                        children: [
                          Icon(
                            Icons.access_time_rounded,
                            color: const Color(0xFF94A3B8),
                            size: 13.5.sp,
                          ),
                          SizedBox(width: 4.w),
                          Expanded(
                            child: Text(
                              installTimeText,
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF64748B),
                                fontSize: 12.sp,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 8.w),
                Container(
                  width: 30.w,
                  height: 30.w,
                  decoration: const BoxDecoration(
                    color: Color(0xFF451010),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: const Color(0xFFFFCC00),
                      size: 12.sp,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 14.h),

            // Row 2: Progress
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Progress',
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF64748B),
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '$completedTasks/$totalTasks tasks',
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF451010),
                    fontSize: 13.5.sp,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            SizedBox(height: 8.h),

            // Row 3: Progress Bar
            Container(
              height: 7.h,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFEDE6DA),
                borderRadius: BorderRadius.circular(10.r),
              ),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: progress.clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF451010),
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                ),
              ),
            ),
            SizedBox(height: 12.h),

            // Row 4: Action Status Pill
            Container(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
              decoration: BoxDecoration(
                color: actionBgColor,
                borderRadius: BorderRadius.circular(10.r),
                border: Border.all(
                  color: actionBorderColor,
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    actionIcon,
                    color: actionColor,
                    size: 14.sp,
                  ),
                  SizedBox(width: 6.w),
                  Text(
                    actionText,
                    style: GoogleFonts.plusJakartaSans(
                      color: actionColor,
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoTasksWidget({String? title, String? subtitle}) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(vertical: 28.h, horizontal: 16.w),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(
          color: const Color(0xFFFFCC00),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 58.w,
            height: 58.w,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF631818), Color(0xFF451010)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFFFCC00), width: 1.5),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.assignment_late_outlined,
              size: 28.sp,
              color: const Color(0xFFFFCC00),
            ),
          ),
          SizedBox(height: 12.h),
          Text(
            title ?? _translate('no-tasks-available', 'No Task Available'),
            style: GoogleFonts.plusJakartaSans(
              color: const Color(0xFF451010),
              fontSize: 16.sp,
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: 4.h),
          Text(
            subtitle ?? _translate('check-back-later', 'Please check back later for new offers.'),
            style: GoogleFonts.plusJakartaSans(
              color: const Color(0xFF6B6A75),
              fontSize: 12.sp,
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// Pure White Shimmer for Super Offer
class SuperOfferShimmer extends StatelessWidget {
  const SuperOfferShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 86.h,
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF6F0),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(
          color: const Color(0xFFEDE6DA),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                ShimmerTag(
                  type: ShimmerType.pulse,
                  baseColor: const Color(0xFFF1F5F9),
                  highlightColor: const Color(0xFFE2E8F0),
                  child: Container(
                    width: 56.w,
                    height: 56.w,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF1F5F9),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerTag(
                        type: ShimmerType.pulse,
                        baseColor: const Color(0xFFF1F5F9),
                        highlightColor: const Color(0xFFE2E8F0),
                        child: Container(
                          width: 75.w,
                          height: 11.h,
                          decoration: BorderRadius.circular(4.r).toBoxDecoration(),
                        ),
                      ),
                      SizedBox(height: 5.h),
                      ShimmerTag(
                        type: ShimmerType.pulse,
                        baseColor: const Color(0xFFF1F5F9),
                        highlightColor: const Color(0xFFE2E8F0),
                        child: Container(
                          width: 55.w,
                          height: 18.h,
                          decoration: BorderRadius.circular(6.r).toBoxDecoration(),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

extension BoxDecoExt on BorderRadius {
  BoxDecoration toBoxDecoration() => BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: this);
}

// AVAILABLE GEMS BADGE WITH GOLDEN PLUS BUTTON
class _AvailableGemsBadge extends StatelessWidget {
  final int gems;
  final VoidCallback? onPlusTap;

  const _AvailableGemsBadge({required this.gems, this.onPlusTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPlusTap,
      child: Container(
        padding: EdgeInsets.fromLTRB(12.w, 6.h, 6.w, 6.h),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24.r),
          border: Border.all(
            color: const Color(0xFFFFD000).withValues(alpha: 0.55),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF650D12).withValues(alpha: 0.12),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/icons/value.png',
              width: 22.w,
              height: 22.w,
              fit: BoxFit.contain,
            ),
            SizedBox(width: 7.w),
            Text(
              gems.toString(),
              style: GoogleFonts.plusJakartaSans(
                color: const Color(0xFF650D12),
                fontSize: 16.sp,
                fontWeight: FontWeight.w900,
              ),
            ),
            SizedBox(width: 8.w),
            Container(
              width: 26.w,
              height: 26.w,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFFD000), Color(0xFFFFB800)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFFFB800).withValues(alpha: 0.4),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(
                Icons.add_rounded,
                color: Colors.white,
                size: 17.sp,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopGoldenWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h * 0.56)
      ..cubicTo(w * 0.72, h * 0.85, w * 0.35, h * 0.35, 0, h * 0.72)
      ..close();

    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFFFD000), Color(0xFFFFB800)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BottomGoldenWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.45)
      ..cubicTo(w * 0.32, h * 0.05, w * 0.68, h * 0.75, w, h * 0.25)
      ..lineTo(w, h)
      ..close();

    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFFFD000), Color(0xFFFFB800)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CustomStreakFlamePainter extends CustomPainter {
  const _CustomStreakFlamePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    // Outer fiery gradient flame
    final outerPath = Path()
      ..moveTo(w * 0.52, h * 0.04)
      ..cubicTo(w * 0.56, h * 0.24, w * 0.86, h * 0.34, w * 0.86, h * 0.62)
      ..cubicTo(w * 0.86, h * 0.84, w * 0.70, h * 0.96, w * 0.50, h * 0.96)
      ..cubicTo(w * 0.28, h * 0.96, w * 0.14, h * 0.82, w * 0.14, h * 0.60)
      ..cubicTo(w * 0.14, h * 0.44, w * 0.24, h * 0.34, w * 0.30, h * 0.24)
      ..cubicTo(w * 0.32, h * 0.33, w * 0.36, h * 0.38, w * 0.39, h * 0.38)
      ..cubicTo(w * 0.36, h * 0.24, w * 0.42, h * 0.12, w * 0.52, h * 0.04)
      ..close();

    final outerPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFFFF8C42),
          Color(0xFFFF5A5F),
          Color(0xFFEA580C),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    canvas.drawPath(outerPath, outerPaint);

    // Inner glowing golden core
    final innerPath = Path()
      ..moveTo(w * 0.50, h * 0.42)
      ..cubicTo(w * 0.62, h * 0.52, w * 0.68, h * 0.63, w * 0.68, h * 0.74)
      ..cubicTo(w * 0.68, h * 0.86, w * 0.60, h * 0.93, w * 0.50, h * 0.93)
      ..cubicTo(w * 0.39, h * 0.93, w * 0.32, h * 0.85, w * 0.32, h * 0.73)
      ..cubicTo(w * 0.32, h * 0.60, w * 0.42, h * 0.52, w * 0.50, h * 0.42)
      ..close();

    final innerPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFFFFF6B3),
          Color(0xFFFACC15),
          Color(0xFFF59E0B),
        ],
      ).createShader(Rect.fromLTWH(0, h * 0.40, w, h * 0.56));

    canvas.drawPath(innerPath, innerPaint);

    // Tiny glossy highlight spark on inner left
    final highlightPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.70)
      ..style = PaintingStyle.fill;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.43, h * 0.71),
        width: w * 0.08,
        height: h * 0.14,
      ),
      highlightPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
