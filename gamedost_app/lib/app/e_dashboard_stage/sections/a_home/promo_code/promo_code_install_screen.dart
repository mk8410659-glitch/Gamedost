import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../services/ad_manager.dart';
import '../../../../../services/analytics_service.dart';
import '../../../../../services/cloud_functions.dart';
import '../../../../../services/launch_url.dart';
import '../../../../../widgets/common/custom_toast.dart';
import '../../../provider/dashboard_provider.dart';
import '../super_offer/super_offer_native_manager.dart';

class PromoCodeInstallScreen extends HookConsumerWidget {
  const PromoCodeInstallScreen({
    super.key,
    required this.userId,
    required this.code,
    required this.reward,
    this.timerSeconds = 30,
    this.targetPackage,
    this.installUrl,
    this.enable2x = false,
    this.adProvider = 'rewarded',
  });

  final String userId;
  final String code;
  final int reward;
  final int timerSeconds;
  final String? targetPackage;
  final String? installUrl;
  final bool enable2x;
  final String adProvider;

  static const String _storagePrefix = 'promo_install_step';
  static const String _adClickPrefix = 'promo_ad_click';

  static String _storageKey(String code, String userId) => '${_storagePrefix}_${code}_$userId';
  static String _adClickKey(String code, String userId) => '${_adClickPrefix}_${code}_$userId';

  static int getFirstAdClick(String code, String userId) {
    if (userId.isEmpty || code.isEmpty) return 0;
    try {
      final box = GetStorage();
      return (box.read(_adClickKey(code, userId)) as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static void recordAdClick(String code, String userId) {
    if (userId.isEmpty || code.isEmpty) return;
    try {
      final box = GetStorage();
      final key = _adClickKey(code, userId);
      final existing = (box.read(key) as num?)?.toInt() ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (existing <= 0 || (now - existing) > (2 * 60 * 60 * 1000)) {
        box.write(key, now);
      }
    } catch (_) {}
  }

  static Map<String, dynamic>? getSavedState(String code, String userId) {
    try {
      final box = GetStorage();
      final data = box.read(_storageKey(code, userId));
      if (data != null && data is Map) {
        return Map<String, dynamic>.from(data);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static void saveState(String code, String userId, Map<String, dynamic> data) {
    try {
      final box = GetStorage();
      box.write(_storageKey(code, userId), data);
    } catch (_) {}
  }

  static void clearState(String code, String userId) {
    try {
      final box = GetStorage();
      box.remove(_storageKey(code, userId));
      box.remove(_adClickKey(code, userId));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedState = useMemoized(() => getSavedState(code, userId), [code, userId]);

    final isAdLoading = useState(false);
    final isInstalled = useState<bool>(savedState != null && savedState['isInstalled'] == true);
    final usedSeconds = useState<int>(0);
    final remainingChecks = useState<int>((savedState?['checksLeft'] as num?)?.toInt() ?? 3);
    final isDialogShowing = useRef(false);
    final isClaiming = useState(false);

    final lifecycleState = useAppLifecycleState();
    final firstClickMs = getFirstAdClick(code, userId);
    final initialStartMs = (firstClickMs > 0)
        ? firstClickMs
        : ((savedState?['startTimeMs'] as num?)?.toInt() ?? 0);
    final startTimeMs = useRef<int>(initialStartMs);

    final configPkg = (targetPackage ?? '').trim();
    final initialPkg = (savedState?['packageName']?.toString().trim().isNotEmpty == true)
        ? savedState!['packageName'].toString().trim()
        : configPkg;
    final activePkg = useState<String>(initialPkg);

    final effectiveTargetSeconds = timerSeconds > 0 ? timerSeconds : 30;
    final durationText = (effectiveTargetSeconds % 60 == 0)
        ? '${effectiveTargetSeconds ~/ 60} minutes'
        : '$effectiveTargetSeconds seconds';

    // 🔄 Check & update app usage duration
    final updateUsage = useCallback(() async {
      final pkg = activePkg.value.trim();
      if (pkg.isNotEmpty) {
        final hasPerm = await SuperOfferNativeManager.checkUsagePermission();
        if (hasPerm) {
          int startMs = startTimeMs.value;
          if (startMs <= 0) {
            final saved = getSavedState(code, userId);
            startMs = saved?['startTimeMs'] as int? ?? DateTime.now().millisecondsSinceEpoch;
            startTimeMs.value = startMs;
          }
          final sec = await SuperOfferNativeManager.getAppUsageDuration(pkg, startMs);
          if (sec > usedSeconds.value) {
            usedSeconds.value = sec;
          }
        }
      }
    }, [activePkg.value, userId, code]);

    // 🔍 Check real app installation status
    final checkInstallStatus = useCallback(() async {
      if (isInstalled.value) return;

      final clickMs = getFirstAdClick(code, userId);
      if (clickMs <= 0 && configPkg.isEmpty && (installUrl == null || installUrl!.isEmpty)) {
        return;
      }

      // 1. If specific package configured
      if (configPkg.isNotEmpty) {
        final installed = await SuperOfferNativeManager.isAppInstalled(configPkg);
        if (installed) {
          activePkg.value = configPkg;
          isInstalled.value = true;
          if (startTimeMs.value <= 0) {
            startTimeMs.value = clickMs > 0 ? clickMs : DateTime.now().millisecondsSinceEpoch;
          }
          saveState(code, userId, {
            'packageName': configPkg,
            'isInstalled': true,
            'startTimeMs': startTimeMs.value,
          });
          return;
        }
      }

      // 2. Check recently installed package after ad click
      final searchTime = clickMs > 0 ? clickMs : (DateTime.now().millisecondsSinceEpoch - 120000);
      final recentPkg = await SuperOfferNativeManager.getRecentlyInstalledPackage(searchTime);
      if (recentPkg != null && recentPkg.isNotEmpty) {
        activePkg.value = recentPkg;
        isInstalled.value = true;
        startTimeMs.value = searchTime;
        saveState(code, userId, {
          'packageName': recentPkg,
          'isInstalled': true,
          'startTimeMs': searchTime,
        });
        return;
      }
    }, [configPkg, userId, code, isInstalled.value, installUrl]);

    useEffect(() {
      AdManager().preloadRewarded();
      final clickMs = getFirstAdClick(code, userId);
      if (clickMs > 0 && !isInstalled.value) {
        checkInstallStatus();
      }
      return null;
    }, const []);

    // Periodic usage & install updater
    useEffect(() {
      if (isInstalled.value) {
        updateUsage();
        final timer = Timer.periodic(const Duration(seconds: 2), (_) {
          updateUsage();
        });
        return timer.cancel;
      } else {
        final clickMs = getFirstAdClick(code, userId);
        if (clickMs > 0) {
          checkInstallStatus();
          final timer = Timer.periodic(const Duration(seconds: 3), (_) {
            if (!isInstalled.value) {
              checkInstallStatus();
            }
          });
          return timer.cancel;
        }
      }
      return null;
    }, [isInstalled.value, firstClickMs]);

    useValueChanged<AppLifecycleState?, void>(lifecycleState, (_, __) async {
      if (lifecycleState == AppLifecycleState.resumed) {
        if (!isInstalled.value) {
          await checkInstallStatus();
        } else {
          updateUsage();
        }
      }
    });

    Future<void> showTaskNotCompletedPopup() async {
      if (isDialogShowing.value) return;
      isDialogShowing.value = true;

      await Future.delayed(const Duration(milliseconds: 300));
      if (!context.mounted) {
        isDialogShowing.value = false;
        return;
      }

      try {
        await _showPromoInstallPopup(
          context: context,
          tone: _PromoPopupTone.warning,
          tag: 'Oops!',
          title: 'App Not Installed!',
          message: 'Please install the advertised app and open it to complete the task.',
          primaryButtonText: 'TRY AGAIN',
        );
      } catch (_) {
      } finally {
        isDialogShowing.value = false;
      }
    }

    // 🎁 Handle Final Claim Reward & 2X Double Bonus Flow
    Future<void> handleClaimReward() async {
      if (isClaiming.value) return;
      if (!isInstalled.value) {
        await showTaskNotCompletedPopup();
        return;
      }
      if (usedSeconds.value < effectiveTargetSeconds) {
        _showPromoInstallPopup(
          context: context,
          tone: _PromoPopupTone.warning,
          tag: 'Oops!',
          title: 'Task Incomplete!',
          message: 'Please open and use the installed app for at least $durationText before claiming.',
          primaryButtonText: 'OK, GOT IT',
        );
        return;
      }

      HapticFeedback.heavyImpact();
      isClaiming.value = true;

      try {
        final pkg = activePkg.value.trim();
        final res = await CloudFunctions.claimInstalledPromoCode(
          code: code,
          packageName: pkg.isNotEmpty ? pkg : null,
          usedDuration: usedSeconds.value,
        );

        final int claimedCoins = int.tryParse(res['coins']?.toString() ?? '') ?? reward;
        clearState(code, userId);
        ref.invalidate(DashboardService.userDataProvider(userId));
        AnalyticsService.logPromoCodeRedeemed(code: code);

        if (!context.mounted) return;

        // If 2X is enabled for this promo code:
        if (enable2x && claimedCoins > 0) {
          await _showPromoInstallPopup(
            context: context,
            tone: _PromoPopupTone.success,
            tag: 'Success!',
            title: '$claimedCoins Coins Claimed!',
            message: 'Promo code task completed successfully! Watch a video ad to double your reward!\n\nWarning: Do not uninstall the app for at least 24 hours, otherwise reward coins may be deducted.',
            barrierDismissible: false,
            secondaryButtonText: 'COLLECT 1X',
            onSecondaryTap: () {
              if (context.mounted) {
                Navigator.of(context).pop(true);
              }
            },
            primaryButtonText: 'WATCH AD',
            primaryBadgeText: '2X',
            onPrimaryTap: () {
              WidgetsBinding.instance.addPostFrameCallback((_) async {
                if (!context.mounted) return;
                await AdManager().showRewardedAd(
                  context: context,
                  showLoading: true,
                  loadingTitle: 'Loading 2X ad...',
                  onAdFailed: () {
                    if (context.mounted) {
                      CustomToast.showToast(context, msg: 'Ad unavailable. Reward already claimed!');
                      Navigator.of(context).pop(true);
                    }
                  },
                  onReward: () async {
                    try {
                      final doubleRes = await CloudFunctions.claimPromoCode2x(
                        code: code,
                        coins: claimedCoins,
                      );
                      ref.invalidate(DashboardService.userDataProvider(userId));
                      if (context.mounted) {
                        await _showPromoInstallPopup(
                          context: context,
                          tone: _PromoPopupTone.success,
                          tag: '2X Bonus!',
                          title: '2X Bonus Claimed!',
                          message: '${doubleRes['message']?.toString() ?? 'You earned +$claimedCoins bonus coins!'}\n\nWarning: Do not uninstall the app for at least 24 hours, otherwise reward coins may be deducted.',
                          barrierDismissible: false,
                          primaryButtonText: 'AWESOME!',
                          onPrimaryTap: () {
                            if (context.mounted) {
                              Navigator.of(context).pop(true);
                            }
                          },
                        );
                        if (context.mounted) {
                          Navigator.of(context).pop(true);
                        }
                      }
                    } catch (e) {
                      if (context.mounted) {
                        CustomToast.showToast(context, msg: '2X Bonus processed. Reward credited.');
                        Navigator.of(context).pop(true);
                      }
                    }
                  },
                );
              });
            },
          );
        } else {
          await _showPromoInstallPopup(
            context: context,
            tone: _PromoPopupTone.success,
            tag: 'Success!',
            title: '$claimedCoins Coins Claimed!',
            message: 'Congratulations! You have successfully redeemed promo code $code.\n\nWarning: Do not uninstall the installed app for at least 24 hours, otherwise reward coins may be deducted.',
            barrierDismissible: false,
            primaryButtonText: 'GREAT!',
            onPrimaryTap: () {
              if (context.mounted) {
                Navigator.of(context).pop(true);
              }
            },
          );
          if (context.mounted) {
            Navigator.of(context).pop(true);
          }
        }
      } catch (e) {
        if (context.mounted) {
          final errText = e.toString().replaceAll('Exception: ', '').trim();
          CustomToast.showToast(
            context,
            msg: errText.isNotEmpty ? errText : 'Failed to claim reward. Please try again.',
          );
        }
      } finally {
        isClaiming.value = false;
      }
    }

    // 📺 Handle Watch Ad / Launch Install
    Future<void> handleWatchAd() async {
      if (isAdLoading.value) return;

      final hasPermission = await SuperOfferNativeManager.checkUsagePermission();
      if (!hasPermission) {
        if (!context.mounted) return;
        await _showPromoUsagePermissionPopup(
          context: context,
          onAllow: () async {
            await SuperOfferNativeManager.openUsageSettings();
          },
        );
        return;
      }

      // If custom direct link without ad
      if (adProvider == 'custom' || adProvider == 'none') {
        if (installUrl != null && installUrl!.trim().isNotEmpty) {
          recordAdClick(code, userId);
          startTimeMs.value = DateTime.now().millisecondsSinceEpoch;
          saveState(code, userId, {
            'packageName': configPkg,
            'isInstalled': false,
            'startTimeMs': startTimeMs.value,
          });
          if (context.mounted) {
            LaunchUrl.inWeb(url: installUrl!.trim(), context: context);
          }
          return;
        }
      }

      activePkg.value = configPkg;
      isInstalled.value = false;
      isAdLoading.value = true;

      try {
        if (!context.mounted) return;

        if (adProvider == 'interstitial') {
          await AdManager().showActionPlacementAd(
            context: context,
            placement: 'interstitial',
            onComplete: () async {
              recordAdClick(code, userId);
              startTimeMs.value = DateTime.now().millisecondsSinceEpoch;
              await checkInstallStatus();
            },
          );
        } else {
          await AdManager().showRewardedAd(
            context: context,
            onReward: () async {},
            onAdClicked: () async {
              recordAdClick(code, userId);
              final clickMs = getFirstAdClick(code, userId);
              startTimeMs.value = clickMs;
              saveState(code, userId, {
                'packageName': configPkg,
                'isInstalled': false,
                'startTimeMs': clickMs,
              });
            },
            onAdClosed: (bool success) async {
              final clickMs = getFirstAdClick(code, userId);
              if (clickMs <= 0) {
                if (context.mounted) {
                  await showTaskNotCompletedPopup();
                }
                return;
              }
              await checkInstallStatus();
              if (!isInstalled.value && context.mounted) {
                await showTaskNotCompletedPopup();
              }
            },
            onAdFailed: () {
              if (context.mounted) {
                CustomToast.showToast(
                  context,
                  msg: 'Ad failed to load. Please check internet and try again.',
                );
              }
            },
          );
        }
      } catch (e) {
        if (context.mounted) {
          CustomToast.showToast(
            context,
            msg: 'Failed to load advertisement. Please try again.',
          );
        }
      } finally {
        isAdLoading.value = false;
      }
    }

    final progressRatio = (usedSeconds.value / effectiveTargetSeconds).clamp(0.0, 1.0);
    final isCompleted = usedSeconds.value >= effectiveTargetSeconds;
    final remainingSeconds = (effectiveTargetSeconds - usedSeconds.value).clamp(0, effectiveTargetSeconds);

    Future<bool> handleBackPress() async {
      if (isAdLoading.value || isClaiming.value) return false;
      if (!isInstalled.value) return true;

      if (isCompleted) {
        final result = await _showPromoInstallPopup<bool>(
          context: context,
          tone: _PromoPopupTone.success,
          tag: 'Reward Waiting!',
          title: 'Collect Your Reward!',
          message: 'You have completed the task! Don\'t forget to collect your +$reward Coins before leaving.',
          primaryButtonText: 'COLLECT NOW',
          primaryResult: false,
          onPrimaryTap: () {
            handleClaimReward();
          },
          secondaryButtonText: 'EXIT ANYWAY',
          secondaryResult: true,
        );
        return result ?? false;
      }

      final result = await _showPromoInstallPopup<bool>(
        context: context,
        tone: _PromoPopupTone.warning,
        tag: 'Wait!',
        title: 'Task Incomplete!',
        message: 'If you exit now, you will need to restart and complete the task again to earn rewards.',
        primaryButtonText: 'CONTINUE',
        primaryResult: false,
        secondaryButtonText: 'EXIT ANYWAY',
        secondaryResult: true,
      );
      return result ?? false;
    }

    return PopScope(
      canPop: !isInstalled.value && !isAdLoading.value && !isClaiming.value,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (isAdLoading.value || isClaiming.value) return;
        final canLeave = await handleBackPress();
        if (canLeave && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: const Color(0xFFFAF6F0),
          body: Column(
            children: [
              // 1. FULL-BLEED BUTTER-YELLOW HERO HEADER
              Container(
                width: double.infinity,
                color: const Color(0xFFFFF8E1),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(18.w, 12.h, 18.w, 32.h),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () async {
                                if (isAdLoading.value || isClaiming.value) return;
                                HapticFeedback.lightImpact();
                                final canLeave = await handleBackPress();
                                if (canLeave && context.mounted) {
                                  Navigator.pop(context);
                                }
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
                                  Icons.arrow_back_ios_new_rounded,
                                  color: const Color(0xFF451010),
                                  size: 18.sp,
                                ),
                              ),
                            ),
                            SizedBox(width: 12.w),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Promo Code Unlock',
                                    style: GoogleFonts.plusJakartaSans(
                                      color: const Color(0xFF451010),
                                      fontSize: 17.5.sp,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  SizedBox(height: 1.h),
                                  Text(
                                    code,
                                    style: GoogleFonts.plusJakartaSans(
                                      color: const Color(0xFF6B6A75),
                                      fontSize: 11.5.sp,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 11.w,
                                vertical: 6.h,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14.r),
                                border: Border.all(
                                  color: const Color(0xFFFFCC00),
                                  width: 1.2,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Image.asset(
                                    'assets/icons/money.png',
                                    width: 16.w,
                                    height: 16.w,
                                  ),
                                  SizedBox(width: 5.w),
                                  Text(
                                    '+$reward',
                                    style: GoogleFonts.plusJakartaSans(
                                      color: const Color(0xFF451010),
                                      fontSize: 13.sp,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 2. OVERLAPPING WHITE CONTENT SHEET
              Expanded(
                child: Transform.translate(
                  offset: Offset(0, -18.h),
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(28.r),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      padding: EdgeInsets.fromLTRB(
                        18.w,
                        22.h,
                        18.w,
                        MediaQuery.of(context).padding.bottom + 24.h,
                      ),
                      child: Column(
                        children: [
                          // ========================================================================= //
                          // STEP 2: POST-INSTALL APP USAGE PROGRESS & CLAIM REWARD SCREEN             //
                          // ========================================================================= //
                          if (isInstalled.value) ...[
                            // CARD 1: INSTALL APP COMPLETED
                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.symmetric(
                                horizontal: 14.w,
                                vertical: 14.h,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF8F0),
                                borderRadius: BorderRadius.circular(20.r),
                                border: Border.all(
                                  color: const Color(0xFFC3E9D4),
                                  width: 1.2,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44.w,
                                    height: 44.w,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: const Color(0xFFC3E9D4),
                                        width: 1,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.download_done_rounded,
                                      color: const Color(0xFF15803D),
                                      size: 22.sp,
                                    ),
                                  ),
                                  SizedBox(width: 12.w),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Install App',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFF451010),
                                            fontSize: 15.sp,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        SizedBox(height: 1.h),
                                        Text(
                                          'Download the advertised app',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFF15803D),
                                            fontSize: 11.5.sp,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 9.w,
                                      vertical: 4.h,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10.r),
                                      border: Border.all(
                                        color: const Color(0xFFC3E9D4),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.check_circle_rounded,
                                          color: const Color(0xFF15803D),
                                          size: 13.sp,
                                        ),
                                        SizedBox(width: 4.w),
                                        Text(
                                          'Done',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFF15803D),
                                            fontSize: 10.5.sp,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            SizedBox(height: 14.h),

                            // CARD 2: USE APP & LIVE PROGRESS BAR
                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.all(16.w),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFDF9),
                                borderRadius: BorderRadius.circular(22.r),
                                border: Border.all(
                                  color: isCompleted
                                      ? const Color(0xFFC3E9D4)
                                      : const Color(0xFFEDE6DA),
                                  width: 1.2,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 44.w,
                                        height: 44.w,
                                        decoration: BoxDecoration(
                                          color: isCompleted
                                              ? const Color(0xFFEAF8F0)
                                              : const Color(0xFFFFF8E1),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: isCompleted
                                                ? const Color(0xFFC3E9D4)
                                                : const Color(0xFFFFCC00),
                                            width: 1.2,
                                          ),
                                        ),
                                        child: Icon(
                                          isCompleted
                                              ? Icons.verified_rounded
                                              : Icons.sports_esports_rounded,
                                          color: isCompleted
                                              ? const Color(0xFF15803D)
                                              : const Color(0xFF451010),
                                          size: 21.sp,
                                        ),
                                      ),
                                      SizedBox(width: 12.w),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Use App',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFF451010),
                                                fontSize: 15.5.sp,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            SizedBox(height: 1.h),
                                            Text(
                                              isCompleted
                                                  ? 'Task completed! Claim your reward'
                                                  : 'Use the app for at least $remainingSeconds ${remainingSeconds == 1 ? 'second' : 'seconds'}',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: isCompleted
                                                    ? const Color(0xFF15803D)
                                                    : const Color(0xFF6B6A75),
                                                fontSize: 12.sp,
                                                fontWeight: isCompleted
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isCompleted)
                                        Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 9.w,
                                            vertical: 4.h,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEAF8F0),
                                            borderRadius:
                                                BorderRadius.circular(10.r),
                                            border: Border.all(
                                              color: const Color(0xFFC3E9D4),
                                              width: 1,
                                            ),
                                          ),
                                          child: Text(
                                            'Ready',
                                            style: GoogleFonts.plusJakartaSans(
                                              color: const Color(0xFF15803D),
                                              fontSize: 10.5.sp,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),

                                  SizedBox(height: 16.h),

                                  // APP USAGE PROGRESS HEADER
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'App Usage Progress',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF451010),
                                          fontSize: 13.5.sp,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        '${usedSeconds.value}s / ${effectiveTargetSeconds}s',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF4B4A52),
                                          fontSize: 12.sp,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),

                                  SizedBox(height: 9.h),

                                  // LIVE PROGRESS BAR
                                  Container(
                                    height: 12.h,
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(8.r),
                                      border: Border.all(
                                        color: const Color(0xFFEDE6DA),
                                        width: 1,
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(7.r),
                                      child: FractionallySizedBox(
                                        alignment: Alignment.centerLeft,
                                        widthFactor: progressRatio,
                                        child: Container(
                                          color: isCompleted
                                              ? const Color(0xFF16A34A)
                                              : const Color(0xFF451010),
                                        ),
                                      ),
                                    ),
                                  ),

                                  SizedBox(height: 14.h),

                                  // BUTTER-YELLOW CALLOUT
                                  Container(
                                    width: double.infinity,
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 12.w,
                                      vertical: 9.h,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFF8E1),
                                      borderRadius: BorderRadius.circular(12.r),
                                      border: Border.all(
                                        color: const Color(0xFFFFCC00),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.flash_on_rounded,
                                          color: const Color(0xFFB45309),
                                          size: 16.sp,
                                        ),
                                        SizedBox(width: 6.w),
                                        Expanded(
                                          child: Text(
                                            'Play the games or sign up in the app!',
                                            style: GoogleFonts.plusJakartaSans(
                                              color: const Color(0xFF451010),
                                              fontSize: 12.sp,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  SizedBox(height: 8.h),

                                  Text(
                                    'Your progress updates automatically as you use the app',
                                    style: GoogleFonts.plusJakartaSans(
                                      color: const Color(0xFF6B6A75),
                                      fontSize: 11.sp,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),

                                  SizedBox(height: 12.h),

                                  // WARNING CARD
                                  Container(
                                    width: double.infinity,
                                    padding: EdgeInsets.all(12.w),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFCE2E7),
                                      borderRadius: BorderRadius.circular(14.r),
                                      border: Border.all(
                                        color: const Color(0xFFF3C3CE),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          Icons.warning_amber_rounded,
                                          color: const Color(0xFFB91C1C),
                                          size: 18.sp,
                                        ),
                                        SizedBox(width: 8.w),
                                        Expanded(
                                          child: Text.rich(
                                            TextSpan(
                                              children: [
                                                TextSpan(
                                                  text: 'Important Warning: ',
                                                  style: GoogleFonts
                                                      .plusJakartaSans(
                                                    color:
                                                        const Color(0xFF991B1B),
                                                    fontSize: 11.5.sp,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                                TextSpan(
                                                  text:
                                                      'Do not uninstall the app for at least 24 hours after claiming! Uninstalling earlier will result in reward coins deduction from your wallet.',
                                                  style: GoogleFonts
                                                      .plusJakartaSans(
                                                    color:
                                                        const Color(0xFF7F1D1D),
                                                    fontSize: 11.sp,
                                                    fontWeight: FontWeight.w600,
                                                    height: 1.35,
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
                            ),

                            SizedBox(height: 20.h),

                            // BOTTOM BUTTONS: CLAIM OR (OPEN + CHECK)
                            if (isCompleted)
                              GestureDetector(
                                onTap:
                                    isClaiming.value ? null : handleClaimReward,
                                child: Container(
                                  width: double.infinity,
                                  height: 52.h,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF451010),
                                    borderRadius: BorderRadius.circular(26.r),
                                  ),
                                  alignment: Alignment.center,
                                  child: isClaiming.value
                                      ? Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            SizedBox(
                                              width: 16.sp,
                                              height: 16.sp,
                                              child:
                                                  const CircularProgressIndicator(
                                                strokeWidth: 2.2,
                                                color: Color(0xFFFFCC00),
                                              ),
                                            ),
                                            SizedBox(width: 8.w),
                                            Text(
                                              'Claiming...',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: Colors.white,
                                                fontSize: 15.sp,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        )
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'COLLECT',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: Colors.white,
                                                fontSize: 15.sp,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.3,
                                              ),
                                            ),
                                            SizedBox(width: 8.w),
                                            Text(
                                              '+$reward',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFFFFCC00),
                                                fontSize: 15.sp,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                            SizedBox(width: 5.w),
                                            Image.asset(
                                              'assets/icons/money.png',
                                              width: 18.w,
                                              height: 18.w,
                                            ),
                                          ],
                                        ),
                                ),
                              )
                            else
                              Row(
                                children: [
                                  // OPEN APP BUTTON
                                  Expanded(
                                    flex: 5,
                                    child: GestureDetector(
                                      onTap: () async {
                                        HapticFeedback.lightImpact();
                                        final pkg = activePkg.value.trim();
                                        if (pkg.isNotEmpty) {
                                          int startMs = startTimeMs.value;
                                          if (startMs <= 0) {
                                            startMs = DateTime.now()
                                                .millisecondsSinceEpoch;
                                            startTimeMs.value = startMs;
                                          }
                                          saveState(code, userId, {
                                            'packageName': pkg,
                                            'isInstalled': true,
                                            'startTimeMs': startMs,
                                          });
                                          final launched =
                                              await SuperOfferNativeManager
                                                  .launchApp(pkg);
                                          if (!launched && context.mounted) {
                                            CustomToast.showToast(
                                              context,
                                              msg: 'Unable to launch app',
                                            );
                                          }
                                        } else {
                                          CustomToast.showToast(
                                            context,
                                            msg: 'Opening app...',
                                          );
                                        }
                                      },
                                      child: Container(
                                        height: 50.h,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF451010),
                                          borderRadius:
                                              BorderRadius.circular(25.r),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.play_circle_fill_rounded,
                                              color: const Color(0xFFFFCC00),
                                              size: 19.sp,
                                            ),
                                            SizedBox(width: 6.w),
                                            Text(
                                              'OPEN APP',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: Colors.white,
                                                fontSize: 13.5.sp,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.2,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                  SizedBox(width: 10.w),

                                  // CHECK USAGE BUTTON
                                  Expanded(
                                    flex: 5,
                                    child: GestureDetector(
                                      onTap: () async {
                                        HapticFeedback.lightImpact();
                                        final hasPerm =
                                            await SuperOfferNativeManager
                                                .checkUsagePermission();
                                        if (!hasPerm && context.mounted) {
                                          await _showPromoUsagePermissionPopup(
                                            context: context,
                                            onAllow: () async {
                                              await SuperOfferNativeManager
                                                  .openUsageSettings();
                                            },
                                          );
                                          return;
                                        }
                                        await updateUsage();
                                        if (context.mounted) {
                                          final sec = usedSeconds.value;
                                          if (sec >= effectiveTargetSeconds) {
                                            handleClaimReward();
                                          } else {
                                            final nextLeft =
                                                remainingChecks.value - 1;
                                            if (nextLeft <= 0) {
                                              remainingChecks.value = 3;
                                              isInstalled.value = false;
                                              usedSeconds.value = 0;
                                              saveState(code, userId, {
                                                'packageName': activePkg.value,
                                                'isInstalled': false,
                                                'startTimeMs': DateTime.now()
                                                    .millisecondsSinceEpoch,
                                                'checksLeft': 3,
                                              });
                                              CustomToast.showToast(
                                                context,
                                                msg:
                                                    'Time not completed! 3 checks exhausted. Please try again.',
                                              );
                                            } else {
                                              remainingChecks.value = nextLeft;
                                              final currentSaved =
                                                  getSavedState(code, userId) ??
                                                      {};
                                              saveState(code, userId, {
                                                ...currentSaved,
                                                'checksLeft': nextLeft,
                                              });
                                              CustomToast.showToast(
                                                context,
                                                msg:
                                                    'Active time: ${sec}s / ${effectiveTargetSeconds}s ($nextLeft left)',
                                              );
                                            }
                                          }
                                        }
                                      },
                                      child: Container(
                                        height: 50.h,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFFDF9),
                                          borderRadius:
                                              BorderRadius.circular(25.r),
                                          border: Border.all(
                                            color: const Color(0xFFEDE6DA),
                                            width: 1.2,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.sync_rounded,
                                              color: const Color(0xFF451010),
                                              size: 17.sp,
                                            ),
                                            SizedBox(width: 5.w),
                                            Flexible(
                                              child: Text(
                                                'Check (${remainingChecks.value} left)',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style:
                                                    GoogleFonts.plusJakartaSans(
                                                  color:
                                                      const Color(0xFF451010),
                                                  fontSize: 12.5.sp,
                                                  fontWeight: FontWeight.w800,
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
                          ] else ...[
                            // ========================================================================= //
                            // STEP 1: BEFORE INSTALL PIPELINE                                           //
                            // ========================================================================= //
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: EdgeInsets.all(8.w),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF8E1),
                                        borderRadius:
                                            BorderRadius.circular(12.r),
                                        border: Border.all(
                                          color: const Color(0xFFFFCC00),
                                          width: 1,
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.lock_open_rounded,
                                        color: const Color(0xFF451010),
                                        size: 18.sp,
                                      ),
                                    ),
                                    SizedBox(width: 10.w),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Finish this step to unlock',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFF451010),
                                            fontSize: 15.5.sp,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.2,
                                          ),
                                        ),
                                        SizedBox(height: 1.h),
                                        Text(
                                          'Requirements & Steps',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFF6B6A75),
                                            fontSize: 11.5.sp,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),

                                SizedBox(height: 16.h),

                                _buildStepTile(
                                  stepNumber: 1,
                                  title: (adProvider == 'custom' ||
                                          adProvider == 'none')
                                      ? 'Open App Link'
                                      : 'Watch Ad',
                                  subtitle: (adProvider == 'custom' ||
                                          adProvider == 'none')
                                      ? 'Click below to download the app.'
                                      : 'Click "WATCH AD" below to watch the sponsored video.',
                                  icon: Icons.play_arrow_rounded,
                                  gradientColors: const [
                                    Color(0xFFF59E0B),
                                    Color(0xFFEA580C),
                                  ],
                                  isLast: false,
                                ),
                                _buildStepTile(
                                  stepNumber: 2,
                                  title: 'Install App',
                                  subtitle:
                                      'Install the advertised app from Google Play Store.',
                                  icon: Icons.download_rounded,
                                  gradientColors: const [
                                    Color(0xFF22C55E),
                                    Color(0xFF15803D),
                                  ],
                                  isLast: false,
                                ),
                                _buildStepTile(
                                  stepNumber: 3,
                                  title: 'Use App for $durationText',
                                  subtitle:
                                      'Open and use the app. Keep installed for 24 hours.',
                                  icon: Icons.timer_rounded,
                                  gradientColors: const [
                                    Color(0xFF8B5CF6),
                                    Color(0xFF6D28D9),
                                  ],
                                  isLast: false,
                                ),
                                _buildStepTile(
                                  stepNumber: 4,
                                  title: enable2x
                                      ? 'Collect Reward (Up to 2X)'
                                      : 'Collect Reward',
                                  subtitle: enable2x
                                      ? 'Collect +$reward coins or double to +${reward * 2}!'
                                      : 'Return back to collect your +$reward Coins!',
                                  icon: Icons.stars_rounded,
                                  gradientColors: const [
                                    Color(0xFF0EA5E9),
                                    Color(0xFF0369A1),
                                  ],
                                  isLast: true,
                                ),

                                SizedBox(height: 16.h),

                                // IMPORTANT NOTE
                                Container(
                                  width: double.infinity,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 14.w,
                                    vertical: 12.h,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF8E1),
                                    borderRadius: BorderRadius.circular(18.r),
                                    border: Border.all(
                                      color: const Color(0xFFFFCC00),
                                      width: 1.2,
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 32.w,
                                        height: 32.w,
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(10.r),
                                          border: Border.all(
                                            color: const Color(0xFFFFCC00),
                                            width: 1,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Icons.warning_amber_rounded,
                                          color: const Color(0xFFB45309),
                                          size: 18.sp,
                                        ),
                                      ),
                                      SizedBox(width: 10.w),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Important: 24-Hour Rule',
                                              style:
                                                  GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFF451010),
                                                fontSize: 12.5.sp,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            SizedBox(height: 2.h),
                                            Text(
                                              'Do not uninstall the app for at least 24 hours after claiming, otherwise reward coins may be deducted from your account.',
                                              style:
                                                  GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFF4B4A52),
                                                fontSize: 11.2.sp,
                                                fontWeight: FontWeight.w500,
                                                height: 1.35,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                SizedBox(height: 20.h),

                                // BOTTOM WATCH AD BUTTON
                                GestureDetector(
                                  onTap: isAdLoading.value ? null : handleWatchAd,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Container(
                                        height: 52.h,
                                        width: double.infinity,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF451010),
                                          borderRadius:
                                              BorderRadius.circular(26.r),
                                        ),
                                        child: Center(
                                          child: isAdLoading.value
                                              ? Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    SizedBox(
                                                      width: 18.w,
                                                      height: 18.w,
                                                      child:
                                                          const CircularProgressIndicator(
                                                        strokeWidth: 2.4,
                                                        color:
                                                            Color(0xFFFFCC00),
                                                      ),
                                                    ),
                                                    SizedBox(width: 10.w),
                                                    Text(
                                                      'LOADING AD...',
                                                      style: GoogleFonts
                                                          .plusJakartaSans(
                                                        color: Colors.white,
                                                        fontSize: 14.5.sp,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        letterSpacing: 0.3,
                                                      ),
                                                    ),
                                                  ],
                                                )
                                              : Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .play_circle_fill_rounded,
                                                      color: const Color(
                                                        0xFFFFE58F,
                                                      ),
                                                      size: 21.sp,
                                                    ),
                                                    SizedBox(width: 8.w),
                                                    Text(
                                                      (adProvider == 'custom' ||
                                                              adProvider ==
                                                                  'none')
                                                          ? 'INSTALL APP'
                                                          : 'WATCH AD',
                                                      style: GoogleFonts
                                                          .plusJakartaSans(
                                                        color: Colors.white,
                                                        fontSize: 15.sp,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        letterSpacing: 0.3,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                        ),
                                      ),
                                      if (adProvider != 'custom' &&
                                          adProvider != 'none')
                                        Positioned(
                                          top: -8.h,
                                          right: 12.w,
                                          child: Container(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: 7.w,
                                              vertical: 3.h,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFFCC00),
                                              borderRadius:
                                                  BorderRadius.circular(10.r),
                                              border: Border.all(
                                                color: const Color(0xFF451010),
                                                width: 1.2,
                                              ),
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(
                                              'AD',
                                              style:
                                                  GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFF451010),
                                                fontSize: 9.sp,
                                                fontWeight: FontWeight.w900,
                                                height: 1.0,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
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

  Widget _buildStepTile({
    required int stepNumber,
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Color> gradientColors,
    required bool isLast,
  }) {
    return Container(
      margin: EdgeInsets.only(bottom: isLast ? 0 : 10.h),
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 13.h),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF9),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
          color: const Color(0xFFEDE6DA),
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44.w,
            height: 44.w,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: gradientColors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14.r),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              color: Colors.white,
              size: 21.sp,
            ),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: GoogleFonts.plusJakartaSans(
                          color: const Color(0xFF451010),
                          fontSize: 13.5.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.1,
                        ),
                      ),
                    ),
                    SizedBox(width: 6.w),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 7.w,
                        vertical: 2.h,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8.r),
                        border: Border.all(
                          color: const Color(0xFFEDE6DA),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        'STEP $stepNumber',
                        style: GoogleFonts.plusJakartaSans(
                          color: const Color(0xFF4B4A52),
                          fontSize: 9.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 3.h),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF6B6A75),
                    fontSize: 11.5.sp,
                    fontWeight: FontWeight.w500,
                    height: 1.32,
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

enum _PromoPopupTone { success, warning }

Future<T?> _showPromoInstallPopup<T>({
  required BuildContext context,
  required _PromoPopupTone tone,
  required String tag,
  required String title,
  required String message,
  String primaryButtonText = 'OK, GOT IT',
  String? primaryBadgeText,
  T? primaryResult,
  VoidCallback? onPrimaryTap,
  String? secondaryButtonText,
  T? secondaryResult,
  VoidCallback? onSecondaryTap,
  bool barrierDismissible = true,
}) {
  final bool isSuccess = tone == _PromoPopupTone.success;
  final Color heroBg =
      isSuccess ? const Color(0xFFEAF8F0) : const Color(0xFFFFF8E1);
  final Color heroBorder =
      isSuccess ? const Color(0xFFC3E9D4) : const Color(0xFFFFCC00);
  final Color accentColor =
      isSuccess ? const Color(0xFF15803D) : const Color(0xFFB45309);

  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: const Color(0xFF451010).withValues(alpha: 0.45),
    builder: (ctx) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.symmetric(horizontal: 24.w),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28.r),
            border: Border.all(color: const Color(0xFFEDE6DA), width: 1.2),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Warm Pastel Hero Band
              Container(
                width: double.infinity,
                color: heroBg,
                padding: EdgeInsets.fromLTRB(20.w, 22.h, 20.w, 18.h),
                child: Column(
                  children: [
                    Container(
                      padding:
                          EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.h),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12.r),
                        border: Border.all(color: heroBorder, width: 1),
                      ),
                      child: Text(
                        tag.toUpperCase(),
                        style: GoogleFonts.plusJakartaSans(
                          color: accentColor,
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    SizedBox(height: 12.h),
                    Container(
                      width: 60.w,
                      height: 60.w,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: heroBorder, width: 2),
                      ),
                      alignment: Alignment.center,
                      child: isSuccess
                          ? Image.asset(
                              'assets/icons/money.png',
                              width: 34.w,
                              height: 34.w,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.check_rounded,
                                color: accentColor,
                                size: 30.sp,
                              ),
                            )
                          : Icon(
                              Icons.hourglass_top_rounded,
                              color: accentColor,
                              size: 28.sp,
                            ),
                    ),
                  ],
                ),
              ),

              Padding(
                padding: EdgeInsets.fromLTRB(20.w, 18.h, 20.w, 20.h),
                child: Column(
                  children: [
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF451010),
                        fontSize: 18.sp,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF6B6A75),
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w500,
                        height: 1.45,
                      ),
                    ),
                    SizedBox(height: 20.h),
                    Row(
                      children: [
                        if (secondaryButtonText != null) ...[
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                Navigator.of(ctx).pop(secondaryResult);
                                onSecondaryTap?.call();
                              },
                              child: Container(
                                height: 46.h,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFDF9),
                                  borderRadius: BorderRadius.circular(23.r),
                                  border: Border.all(
                                    color: const Color(0xFFEDE6DA),
                                    width: 1.2,
                                  ),
                                ),
                                child: Text(
                                  secondaryButtonText,
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF451010),
                                    fontSize: 12.5.sp,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: 10.w),
                        ],
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              Navigator.of(ctx).pop(primaryResult);
                              onPrimaryTap?.call();
                            },
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  height: 46.h,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF451010),
                                    borderRadius: BorderRadius.circular(23.r),
                                  ),
                                  child: Text(
                                    primaryButtonText,
                                    style: GoogleFonts.plusJakartaSans(
                                      color: Colors.white,
                                      fontSize: 12.5.sp,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                if (primaryBadgeText != null)
                                  Positioned(
                                    top: -8.h,
                                    right: 10.w,
                                    child: Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 7.w,
                                        vertical: 2.h,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFCC00),
                                        borderRadius:
                                            BorderRadius.circular(10.r),
                                        border: Border.all(
                                          color: const Color(0xFF451010),
                                          width: 1.2,
                                        ),
                                      ),
                                      child: Text(
                                        primaryBadgeText,
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF451010),
                                          fontSize: 9.sp,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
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
      );
    },
  );
}

Future<void> _showPromoUsagePermissionPopup({
  required BuildContext context,
  required VoidCallback onAllow,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: const Color(0xFF451010).withValues(alpha: 0.45),
    builder: (ctx) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.symmetric(horizontal: 24.w),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28.r),
            border: Border.all(color: const Color(0xFFEDE6DA), width: 1.2),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                color: const Color(0xFFFFF8E1),
                padding: EdgeInsets.fromLTRB(20.w, 22.h, 20.w, 18.h),
                child: Column(
                  children: [
                    Container(
                      padding:
                          EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.h),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12.r),
                        border: Border.all(
                          color: const Color(0xFFFFCC00),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        'PERMISSION REQUIRED',
                        style: GoogleFonts.plusJakartaSans(
                          color: const Color(0xFF451010),
                          fontSize: 9.5.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    SizedBox(height: 12.h),
                    Container(
                      width: 60.w,
                      height: 60.w,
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
                        Icons.verified_user_rounded,
                        color: const Color(0xFF451010),
                        size: 28.sp,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20.w, 18.h, 20.w, 20.h),
                child: Column(
                  children: [
                    Text(
                      'Usage Access Needed',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF451010),
                        fontSize: 18.sp,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Text(
                      'Please allow Usage Access permission so we can verify your app usage time and credit your promo code coins automatically.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF6B6A75),
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w500,
                        height: 1.45,
                      ),
                    ),
                    SizedBox(height: 20.h),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              Navigator.of(ctx).pop();
                            },
                            child: Container(
                              height: 46.h,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFDF9),
                                borderRadius: BorderRadius.circular(23.r),
                                border: Border.all(
                                  color: const Color(0xFFEDE6DA),
                                  width: 1.2,
                                ),
                              ),
                              child: Text(
                                'NOT NOW',
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF451010),
                                  fontSize: 12.5.sp,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: 10.w),
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              Navigator.of(ctx).pop();
                              onAllow();
                            },
                            child: Container(
                              height: 46.h,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: const Color(0xFF451010),
                                borderRadius: BorderRadius.circular(23.r),
                              ),
                              child: Text(
                                'ALLOW NOW',
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFFFFCC00),
                                  fontSize: 12.5.sp,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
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
      );
    },
  );
}
