import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../services/ad_manager.dart';
import '../../../../../services/cloud_functions.dart';
import '../../../../../services/launch_url.dart';
import '../../../../b_splash_stage/splash_service.dart';
import '../../../../../services/trackmyuser_service.dart';
import '../../../../../widgets/common/custom_status_popup.dart';
import '../../../../../widgets/common/custom_toast.dart';
import '../../../provider/dashboard_provider.dart';
import 'super_offer_step2_list_screen.dart';
import 'super_offer_native_manager.dart';
import 'super_offer_provider.dart';
import 'super_offer_widget.dart';

class SuperOfferStep1Screen extends HookConsumerWidget {
  const SuperOfferStep1Screen({
    super.key,
    required this.userId,
    required this.coins,
    required this.gemsRequired,
    this.packageName,
    this.superOfferId,
    this.targetSeconds = 120, // 2 minutes
  });

  final String userId;
  final int coins;
  final int gemsRequired;
  final String? packageName;
  final String? superOfferId;
  final int targetSeconds;

  static const String _step1StorageKey = 'super_offer_step1_in_progress';
  static const String _adClickStorageKey = 'so_first_ad_click';
  static const String _step1LeaveTimeKey = 'so_step1_leave_time';

  static int getFirstAdClick(String userId) {
    if (userId.isEmpty) return 0;
    try {
      final box = GetStorage();
      return (box.read('${_adClickStorageKey}_$userId') as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static void recordAdClick(String userId) {
    if (userId.isEmpty) return;
    try {
      final box = GetStorage();
      final key = '${_adClickStorageKey}_$userId';
      final now = DateTime.now().millisecondsSinceEpoch;
      box.write(key, now);
    } catch (_) {}
  }

  static void clearAdClick(String userId) {
    if (userId.isEmpty) return;
    try {
      final box = GetStorage();
      box.remove('${_adClickStorageKey}_$userId');
    } catch (_) {}
  }

  static int getStep1LeaveTime(String userId) {
    if (userId.isEmpty) return 0;
    try {
      final box = GetStorage();
      return (box.read('${_step1LeaveTimeKey}_$userId') as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static void setStep1LeaveTime(String userId, int timeMs) {
    if (userId.isEmpty) return;
    try {
      final box = GetStorage();
      if (timeMs <= 0) {
        box.remove('${_step1LeaveTimeKey}_$userId');
      } else {
        box.write('${_step1LeaveTimeKey}_$userId', timeMs);
      }
    } catch (_) {}
  }

  static Map<String, dynamic>? getSavedStep1(String userId) {
    try {
      final box = GetStorage();
      final data = box.read('${_step1StorageKey}_$userId');
      if (data != null && data is Map) {
        return Map<String, dynamic>.from(data);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static void saveStep1(String userId, Map<String, dynamic> data) {
    try {
      final box = GetStorage();
      box.write('${_step1StorageKey}_$userId', data);
    } catch (_) {}
  }

  static void clearStep1(String userId) {
    try {
      final box = GetStorage();
      box.remove('${_step1StorageKey}_$userId');
      box.remove('${_adClickStorageKey}_$userId');
      box.remove('${_step1LeaveTimeKey}_$userId');
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedStep1 = useMemoized(() => getSavedStep1(userId), [userId]);

    final isTracking = useState(false);
    final clickTime = useState<DateTime?>(null);
    final isAdLoading = useState(false);
    final isInstalled = useState<bool>(savedStep1 != null && savedStep1['isInstalled'] == true);
    final usedSeconds = useState<int>((savedStep1?['usedSeconds'] as num?)?.toInt() ?? 0);
    final remainingChecks = useState<int>((savedStep1?['checksLeft'] as num?)?.toInt() ?? 3);
    final isAdWatched = useState<bool>(savedStep1 != null);
    final isDialogShowing = useRef(false);

    useAppLifecycleState();
    final firstClickMs = getFirstAdClick(userId);
    final initialStartMs = (firstClickMs > 0)
        ? firstClickMs
        : ((savedStep1?['startTimeMs'] as num?)?.toInt() ?? 0);
    final startTimeMs = useRef<int>(initialStartMs);
    final lastLaunchTime = useRef<int>(0);

    final configReward = (SplashService.superOfferConfig['reward'] as num?)?.toInt() ??
        int.tryParse(SplashService.superOfferConfig['reward']?.toString() ?? '');
    final effectiveCoins = (configReward != null && configReward > 0) ? configReward : coins;

    final configSeconds = (SplashService.superOfferConfig['initialUsageSeconds'] as num?)?.toInt() ??
        int.tryParse(SplashService.superOfferConfig['initialUsageSeconds']?.toString() ?? '');
    final effectiveTargetSeconds = (configSeconds != null && configSeconds > 0) ? configSeconds : targetSeconds;

    final durationText = (effectiveTargetSeconds % 60 == 0)
        ? '${effectiveTargetSeconds ~/ 60} minutes'
        : '$effectiveTargetSeconds seconds';

    final tutorialUrl =
        SplashService.superOfferConfig['tutorialUrl']?.toString() ?? '';

    final configPkg = SplashService.superOfferConfig['packageName']?.toString().trim() ?? '';
    final initialPkg = (packageName != null && packageName!.isNotEmpty)
        ? packageName!
        : (savedStep1?['packageName']?.toString() ?? configPkg);
    final activePkg = useState<String>(initialPkg);

    final String effectiveSoId = (superOfferId != null && superOfferId!.trim().isNotEmpty)
        ? superOfferId!.trim()
        : ((savedStep1?['superOfferId']?.toString() ?? SplashService.superOfferConfig['superOfferId']?.toString() ?? '').trim().isNotEmpty
            ? (savedStep1?['superOfferId']?.toString() ?? SplashService.superOfferConfig['superOfferId']?.toString() ?? '').trim()
            : 'SO_${initialPkg.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')}_${DateTime.now().microsecondsSinceEpoch}');

    useEffect(() {
      SuperOfferWidget.setOfferUnlocked(userId, true);
      if (initialPkg.isNotEmpty) {
        SuperOfferStep2ListScreen.clearPackageLocallyUninstalled(initialPkg);
      }
      return null;
    }, [userId, initialPkg]);

    // Check & update app usage duration
    final updateUsage = useCallback(() async {
      final pkg = activePkg.value.trim();
      final bool isPermRequired = SuperOfferNativeManager.isPermissionRequired();

      if (isPermRequired) {
        // 🔒 PERMISSION ON (CURRENT METHOD 100% UNTOUCHED)
        if (pkg.isNotEmpty) {
          final hasPerm = await SuperOfferNativeManager.checkUsagePermission();
          if (hasPerm) {
            int startMs = startTimeMs.value;
            if (startMs <= 0) {
              final saved = getSavedStep1(userId);
              startMs = saved?['startTimeMs'] as int? ?? 0;
              if (startMs <= 0) {
                startMs = await SuperOfferNativeManager.getInstallTime(pkg);
              }
              if (startMs <= 0) {
                startMs = DateTime.now().millisecondsSinceEpoch;
              }
              startTimeMs.value = startMs;
            }
            final sec = await SuperOfferNativeManager.getAppUsageDuration(
              pkg,
              startMs,
            );
            if (sec > usedSeconds.value) {
              usedSeconds.value = sec;
            }
          }
        }
      } else {
        // 🚀 PERMISSION OFF FLOW:
        // Counts elapsed time outside Game Dost across app restarts, even without Open App click!
        int leaveTime = lastLaunchTime.value;
        if (leaveTime <= 0) {
          leaveTime = getStep1LeaveTime(userId);
        }
        if (leaveTime > 0) {
          final int now = DateTime.now().millisecondsSinceEpoch;
          final int elapsedSec = ((now - leaveTime) / 1000).floor();
          if (elapsedSec > 0) {
            final saved = getSavedStep1(userId);
            final int baseSec = (saved?['usedSeconds'] as num?)?.toInt() ?? usedSeconds.value;
            final int newSec = (baseSec + elapsedSec).clamp(0, effectiveTargetSeconds);
            usedSeconds.value = newSec;

            // Persist immediately so app restart preserves progress!
            final currentData = saved != null ? Map<String, dynamic>.from(saved) : <String, dynamic>{};
            currentData['usedSeconds'] = newSec;
            if (pkg.isNotEmpty) currentData['packageName'] = pkg;
            currentData['isInstalled'] = isInstalled.value;
            currentData['superOfferId'] = effectiveSoId;
            saveStep1(userId, currentData);
          }
          // Reset so time is paused while user is inside Game Dost
          lastLaunchTime.value = 0;
          setStep1LeaveTime(userId, 0);
        }
      }
    }, [activePkg.value, userId, effectiveTargetSeconds, isInstalled.value]);

    // Check real app installation status (STRICTLY only after user clicks the ad)
    final checkInstallStatus = useCallback(() async {
      if (isInstalled.value) return;

      final clickMs = getFirstAdClick(userId);
      // STRICT REQUIREMENT: Only track installation AFTER ad has been clicked!
      if (clickMs <= 0) {
        return;
      }

      // 1. Check if a brand new app was installed on device strictly after clicking the Ad
      final recentPkg = await SuperOfferNativeManager.getRecentlyInstalledPackage(
        clickMs,
      );
      if (recentPkg != null && recentPkg.isNotEmpty) {
        SuperOfferStep2ListScreen.clearPackageLocallyUninstalled(recentPkg);
        activePkg.value = recentPkg;
        isInstalled.value = true;
        startTimeMs.value = clickMs;
        saveStep1(userId, {
          'packageName': recentPkg,
          'isInstalled': true,
          'startTimeMs': clickMs,
          'adClicked': true,
          'superOfferId': effectiveSoId,
        });
        final sec = await SuperOfferNativeManager.getAppUsageDuration(recentPkg, clickMs);
        if (sec > usedSeconds.value) {
          usedSeconds.value = sec;
        }
        return;
      }

      // 2. If a specific package name was strictly configured by Admin in backend:
      if (configPkg.isNotEmpty) {
        final installed = await SuperOfferNativeManager.isAppInstalled(configPkg);
        if (installed) {
          // Strictly verify that this configured app was installed AFTER clicking the ad!
          final installTime = await SuperOfferNativeManager.getInstallTime(configPkg);
          if (installTime >= (clickMs - 5000)) {
            SuperOfferStep2ListScreen.clearPackageLocallyUninstalled(configPkg);
            activePkg.value = configPkg;
            isInstalled.value = true;
            startTimeMs.value = clickMs;
            saveStep1(userId, {
              'packageName': configPkg,
              'isInstalled': true,
              'startTimeMs': clickMs,
              'adClicked': true,
              'superOfferId': effectiveSoId,
            });
            final sec = await SuperOfferNativeManager.getAppUsageDuration(configPkg, clickMs);
            if (sec > usedSeconds.value) {
              usedSeconds.value = sec;
            }
            return;
          }
        }
      }
    }, [configPkg, userId, isInstalled.value]);

    useEffect(() {
      AdManager().preloadRewarded();
      // App restart / background recovery: only check if ad was already clicked
      final clickMs = getFirstAdClick(userId);
      if (clickMs > 0 && !isInstalled.value) {
        checkInstallStatus();
      }
      return null;
    }, const []);

    Future<void> showTaskNotCompletedPopup() async {
      clearAdClick(userId);
      clearStep1(userId);
      startTimeMs.value = 0;
      isTracking.value = false;
      if (isDialogShowing.value) return;
      isDialogShowing.value = true;
      
      await Future.delayed(const Duration(milliseconds: 350));
      if (!context.mounted) {
        isDialogShowing.value = false;
        return;
      }

      try {
        await CustomStatusPopup.showFailed(
          context: context,
          tag: 'Oops!',
          title: 'Task Not Completed!',
          message: 'App not installed! Please install the app and open it to complete the task.',
          primaryButtonText: 'TRY AGAIN',
        );
      } catch (_) {
      } finally {
        isDialogShowing.value = false;
      }
    }

    useEffect(() {
      if (isInstalled.value) {
        updateUsage();
        final timer = Timer.periodic(const Duration(seconds: 2), (_) {
          updateUsage();
        });
        return timer.cancel;
      } else {
        // Only if ad has been clicked, check periodically for install completion
        final clickMs = getFirstAdClick(userId);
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

    // On screen start / app restart: check if pending usage should be applied immediately
    useEffect(() {
      final bool isPermRequired = SuperOfferNativeManager.isPermissionRequired();
      if (!isPermRequired) {
        Future.microtask(() => updateUsage());
      }
      return null;
    }, const []);

    useOnAppLifecycleStateChange((previous, current) async {
      final bool isPermRequired = SuperOfferNativeManager.isPermissionRequired();
      if (current == AppLifecycleState.paused || current == AppLifecycleState.inactive || current == AppLifecycleState.hidden) {
        if (!isPermRequired) {
          final existing = getStep1LeaveTime(userId);
          if (existing <= 0) {
            final now = DateTime.now().millisecondsSinceEpoch;
            lastLaunchTime.value = now;
            setStep1LeaveTime(userId, now);
          }
        }
      } else if (current == AppLifecycleState.resumed) {
        final clickMs = getFirstAdClick(userId);
        if (clickMs > 0 && !isInstalled.value) {
          await checkInstallStatus();
        }
        await updateUsage();
      }
    });

    final isClaiming = useState(false);

    Future<void> handleClaimAndNavigate() async {
      TrackMyUserService.triggerDynamicEvent(
        screen: 'super_offer',
        action: 'step1_claim_reward_click',
      );
      if (isClaiming.value) return;
      if (!isInstalled.value) {
        await showTaskNotCompletedPopup();
        return;
      }
      if (usedSeconds.value < effectiveTargetSeconds) {
        CustomStatusPopup.showFailed(
          context: context,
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
        var pkg = activePkg.value.trim();
        if (pkg.isEmpty) {
          final saved = getSavedStep1(userId);
          if (saved != null && saved['packageName'] != null) {
            pkg = saved['packageName'].toString().trim();
          }
        }
        if (pkg.isEmpty) {
          final recent = await SuperOfferNativeManager.getRecentlyInstalledPackage(
            startTimeMs.value - 60000,
          );
          if (recent != null && recent.isNotEmpty) {
            pkg = recent;
          }
        }
        final resolvedName = pkg.isNotEmpty ? (await SuperOfferNativeManager.getAppName(pkg)) : null;
        final actualName = (resolvedName != null && resolvedName.isNotEmpty)
            ? resolvedName
            : (SplashService.superOfferConfig['appName']?.toString() ?? 'Super Offer App');

        final int activeMethod = (SplashService.superOfferConfig['activeMethod'] as num?)?.toInt() ?? 4;
        // Method 1 & 2 are SINGLE-STEP: No verification, no screenshot, complete on step 1!
        // Method 3: Multi-step WITHOUT screenshot (Step 1 -> Usage steps)
        // Method 4: Multi-step WITH screenshot (Step 1 -> Screenshot -> Usage steps)
        final bool isVerificationEnabled = (activeMethod == 3 || activeMethod == 4);
        final bool isScreenshotEnabled = (activeMethod == 4) &&
            (SplashService.superOfferConfig['screenshotVerificationEnabled'] != false);

        final claimRes = await CloudFunctions.claimSuperOffer(
          effectiveCoins,
          0,
          method: isVerificationEnabled ? (isScreenshotEnabled ? 'method4' : 'method3') : 'method2',
          userId: userId,
          packageName: pkg,
          appName: actualName,
          superOfferId: effectiveSoId.isNotEmpty ? effectiveSoId : null,
        );

        if (claimRes['alreadyInstalled'] == true) {
          clearAdClick(userId);
          clearStep1(userId);
          startTimeMs.value = 0;
          clickTime.value = null;
          isTracking.value = false;
          isInstalled.value = false;
          usedSeconds.value = 0;
          remainingChecks.value = 3;
          isAdWatched.value = false;
          activePkg.value = configPkg;
          isClaiming.value = false;
          if (context.mounted) {
            CustomToast.showToast(
              context,
              msg: claimRes['message']?.toString() ?? 'Already installed! Please install a new app.',
            );
          }
          return;
        }

        final claimedSoId = (claimRes['superOfferId'] ?? claimRes['data']?['superOfferId'])?.toString() ?? (effectiveSoId.isNotEmpty ? effectiveSoId : '');

        if (isVerificationEnabled) {
            final realInstallTime = (pkg.isNotEmpty) ? await SuperOfferNativeManager.getInstallTime(pkg) : 0;
            final actualSavedAt = (realInstallTime > 0) ? realInstallTime : DateTime.now().millisecondsSinceEpoch;
            final actualTimeStr = SuperOfferStep2ListScreen.formatInstallTime(actualSavedAt);

            SuperOfferStep2ListScreen.saveOffer(userId, {
              'packageName': pkg,
              'appName': actualName,
              'coins': effectiveCoins,
              'superOfferId': claimedSoId,
              'installTimeText': actualTimeStr,
              'savedAt': actualSavedAt,
            'step1Claimed': true,
            'proofSubmitted': !isScreenshotEnabled,
            'proofStatus': isScreenshotEnabled ? 'not_submitted' : 'approved',
            'isVerificationEnabled': true,
            'configSnapshot': SplashService.superOfferConfig,
          });
          SplashService.superOfferConfig['superOfferId'] = claimedSoId;
          // Step 1 completed: Reset isOfferUnlocked to false so new offer card does not flash 'Complete Now'
          SuperOfferWidget.setOfferUnlocked(userId, false);
        } else {
          SuperOfferStep2ListScreen.removeOffer(userId, pkg);
          SuperOfferWidget.setOfferUnlocked(userId, false);
          SplashService.superOfferConfig['superOfferId'] = '';
        }

        if (!isVerificationEnabled) {
          SuperOfferWidget.recordClaimTs(userId);
          SuperOfferStep2ListScreen.removeOffer(userId, pkg);
        }
        clearStep1(userId);
        ref.invalidate(DashboardService.userDataProvider(userId));
        ref.invalidate(superOfferVerifierProvider(userId));
        ref.invalidate(pendingOffersProvider(userId));

        if (context.mounted) {
          if (!isVerificationEnabled) {
            CustomToast.showToast(
              context,
              msg: '+$effectiveCoins Coins claimed successfully!',
            );
            Navigator.pop(context);
          } else {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) => SuperOfferStep2ListScreen(
                  userId: userId,
                  coins: effectiveCoins,
                  packageName: pkg,
                  appName: actualName,
                  installTimeText: 'Installed just now',
                ),
              ),
            );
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

    Future<void> handleWatchAd() async {
      if (isAdLoading.value) return;

      final bool isPermRequired = SuperOfferNativeManager.isPermissionRequired();
      if (isPermRequired) {
        final hasPermission = await SuperOfferNativeManager.checkUsagePermission();
        if (!hasPermission) {
          if (!context.mounted) return;
          await CustomStatusPopup.showUsagePermission(
            context: context,
            onAllow: () async {
              await SuperOfferNativeManager.openUsageSettings();
            },
          );
          return;
        }
      }

      activePkg.value = configPkg;
      isInstalled.value = false;
      isAdLoading.value = true;
      try {
        if (!context.mounted) return;
        await AdManager().showRewardedAd(
          context: context,
          onReward: () async {},
          onAdClicked: () async {
            isTracking.value = true;
            clickTime.value = DateTime.now();
            recordAdClick(userId);
            final clickMs = getFirstAdClick(userId);
            startTimeMs.value = clickMs;
            saveStep1(userId, {
              'packageName': configPkg,
              'isInstalled': false,
              'startTimeMs': clickMs,
              'adClicked': true,
              'superOfferId': effectiveSoId,
            });
          },
          onAdClosed: (bool success) async {
            final clickMs = getFirstAdClick(userId);
            if (clickMs <= 0) {
              // User closed ad WITHOUT clicking it!
              clearAdClick(userId);
              clearStep1(userId);
              startTimeMs.value = 0;
              isTracking.value = false;
              if (context.mounted) {
                await showTaskNotCompletedPopup();
              }
              return;
            }

            // User DID click the ad -> check if app is installed
            await checkInstallStatus();
            if (!isInstalled.value) {
              // Ad cut / closed but app was not installed -> RESET ad click immediately!
              clearAdClick(userId);
              clearStep1(userId);
              startTimeMs.value = 0;
              isTracking.value = false;
              if (context.mounted) {
                await showTaskNotCompletedPopup();
              }
            }
          },
          onAdFailed: () {
            clearAdClick(userId);
            clearStep1(userId);
            startTimeMs.value = 0;
            isTracking.value = false;
            if (context.mounted) {
              CustomToast.showToast(
                context,
                msg: 'Ad failed to load. Please check internet and try again.',
              );
            }
          },
        );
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
      // Block back navigation completely while Ad is loading or claiming
      if (isAdLoading.value || isClaiming.value) {
        return false;
      }

      if (!isInstalled.value) {
        clearAdClick(userId);
        clearStep1(userId);
        startTimeMs.value = 0;
        isTracking.value = false;
        return true;
      }

      // 1. If usage is completed but reward has not been collected yet
      if (isCompleted) {
        final result = await showModalBottomSheet<bool>(
          context: context,
          isDismissible: true,
          useSafeArea: true,
          backgroundColor: Colors.transparent,
          isScrollControlled: true,
          barrierColor: Colors.black.withValues(alpha: 0.70),
          builder: (ctx) {
            return CustomStatusPopup(
              type: StatusPopupType.success,
              tag: 'Reward Waiting!',
              title: 'Collect Your Reward!',
              message:
                  'You have completed the task! Don\'t forget to collect your +$effectiveCoins Coins before leaving.',
              primaryButtonText: 'COLLECT NOW',
              primaryButtonColor: const Color(0xFF16A34A),
              onPrimaryTap: () {
                Navigator.pop(ctx, false);
                handleClaimAndNavigate();
              },
              secondaryButtonText: 'EXIT ANYWAY',
              onSecondaryTap: () {
                Navigator.pop(ctx, true);
              },
            );
          },
        );

        return result ?? false;
      }

      // If task is incomplete, allow immediate exit without warning popup
      return true;
    }

    return PopScope(
      canPop: !isCompleted && !isAdLoading.value && !isClaiming.value,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          if (!isInstalled.value) {
            clearAdClick(userId);
            clearStep1(userId);
            startTimeMs.value = 0;
            isTracking.value = false;
          }
          return;
        }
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
          body: SafeArea(
            child: Column(
              children: [
                // 1. TOP HEADER BAR
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
                  child: Row(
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

                      Text(
                        'Super Offer',
                        style: GoogleFonts.plusJakartaSans(
                          color: const Color(0xFF451010),
                          fontSize: 19.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),

                      const Spacer(),

                      GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          if (tutorialUrl.trim().isNotEmpty) {
                            LaunchUrl.inWeb(url: tutorialUrl.trim(), context: context);
                          } else {
                            CustomToast.showToast(
                              context,
                              msg: 'No tutorial video available.',
                            );
                          }
                        },
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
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
                              Icon(
                                Icons.play_circle_fill_rounded,
                                color: const Color(0xFF451010),
                                size: 14.sp,
                              ),
                              SizedBox(width: 4.w),
                              Text(
                                'Tutorial',
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF451010),
                                  fontSize: 11.sp,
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

                // 2. MAIN SCROLLABLE CONTENT (MATCHING APP BOUNCING SCROLL)
                Expanded(
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
                  child: Column(
                    children: [
                      // ========================================================================= //
                      // 🟢 STEP 2: POST-INSTALL APP USAGE PROGRESS & CLAIM REWARD SCREEN          //
                      // (Shows Install completed card, Live App Usage Progress Bar, Open/Claim)   //
                      // ========================================================================= //
                      if (isInstalled.value) ...[
                        // 🟢 CARD 1: INSTALL APP (MINT GREEN TINTED CARD)
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFFF0FDF4),
                                Color(0xFFDCFCE7),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(20.r),
                            border: Border.all(
                              color: const Color(0xFF86EFAC),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF16A34A).withValues(alpha: 0.12),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 44.w,
                                height: 44.w,
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.download_rounded,
                                  color: const Color(0xFF16A34A),
                                  size: 22.sp,
                                ),
                              ),
                              SizedBox(width: 14.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Install App',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF065F46),
                                        fontSize: 16.sp,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(height: 1.h),
                                    Text(
                                      'Download the advertised app',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF047857),
                                        fontSize: 12.5.sp,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8.r),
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
                                      'Completed',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF15803D),
                                        fontSize: 11.sp,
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

                        // 🟣 CARD 2: USE APP & LIVE APP USAGE PROGRESS (LAVENDER PURPLE TINTED CARD)
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.all(16.w),
                          decoration: BoxDecoration(
                            color: isCompleted
                                ? const Color(0xFFEBF9F1)
                                : const Color(0xFFFFFDF9),
                            borderRadius: BorderRadius.circular(22.r),
                            border: Border.all(
                              color: isCompleted
                                  ? const Color(0xFF86EFAC)
                                  : const Color(0xFFEDE6DA),
                              width: 1,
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
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFFFF8E1),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.sports_esports_rounded,
                                      color: const Color(0xFF451010),
                                      size: 22.sp,
                                    ),
                                  ),
                                  SizedBox(width: 14.w),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Use App',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFF451010),
                                            fontSize: 16.5.sp,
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
                                            fontSize: 12.5.sp,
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
                                      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFDCFCE7),
                                        borderRadius: BorderRadius.circular(8.r),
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
                                              fontSize: 11.sp,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),

                              SizedBox(height: 18.h),

                              // APP USAGE PROGRESS HEADER
                              Row(
                                children: [
                                  Icon(
                                    Icons.insights_rounded,
                                    color: const Color(0xFF451010),
                                    size: 18.sp,
                                  ),
                                  SizedBox(width: 6.w),
                                  Text(
                                    'App Usage Progress',
                                    style: GoogleFonts.plusJakartaSans(
                                      color: const Color(0xFF451010),
                                      fontSize: 15.sp,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.1,
                                    ),
                                  ),
                                ],
                              ),

                              SizedBox(height: 10.h),

                              // LIVE PROGRESS BAR (WARM PASTEL TRACK + DARK/MINT FILL)
                              Container(
                                height: 12.h,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEDE6DA),
                                  borderRadius: BorderRadius.circular(6.r),
                                ),
                                child: FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: progressRatio,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: isCompleted
                                          ? const Color(0xFF16A34A)
                                          : const Color(0xFF451010),
                                      borderRadius: BorderRadius.circular(6.r),
                                    ),
                                  ),
                                ),
                              ),

                              SizedBox(height: 14.h),

                              // AMBER CALLOUT: ⚡ Play the games or sign up in the app!
                              Container(
                                width: double.infinity,
                                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFBEB),
                                  borderRadius: BorderRadius.circular(10.r),
                                  border: Border.all(
                                    color: const Color(0xFFFDE68A),
                                    width: 1,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.flash_on_rounded,
                                      color: const Color(0xFFD97706),
                                      size: 16.sp,
                                    ),
                                    SizedBox(width: 6.w),
                                    Expanded(
                                      child: Text(
                                        'Play the games or sign up in the app!',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF92400E),
                                          fontSize: 12.5.sp,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              SizedBox(height: 8.h),

                              // SUBTEXT: Your progress updates automatically as you use the app
                              Text(
                                'Your progress updates automatically as you use the app',
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF6B6A75),
                                  fontSize: 11.5.sp,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),

                              SizedBox(height: 14.h),

                              // WARNING CARD (Ban warning & 3 hours retention rule)
                              Container(
                                width: double.infinity,
                                padding: EdgeInsets.all(12.w),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF2F2),
                                  borderRadius: BorderRadius.circular(12.r),
                                  border: Border.all(
                                    color: const Color(0xFFFECACA),
                                    width: 1,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          Icons.warning_amber_rounded,
                                          color: const Color(0xFFDC2626),
                                          size: 18.sp,
                                        ),
                                        SizedBox(width: 6.w),
                                        Expanded(
                                          child: Text.rich(
                                            TextSpan(
                                              children: [
                                                TextSpan(
                                                  text: 'Warning: ',
                                                  style: GoogleFonts.plusJakartaSans(
                                                    color: const Color(0xFFDC2626),
                                                    fontSize: 11.5.sp,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                                TextSpan(
                                                  text:
                                                      'Installing any app other than the advertised app will result in a permanent account ban and redeem rejection.',
                                                  style: GoogleFonts.plusJakartaSans(
                                                    color: const Color(0xFF991B1B),
                                                    fontSize: 11.5.sp,
                                                    fontWeight: FontWeight.w600,
                                                    height: 1.3,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: 8.h),
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          Icons.info_outline_rounded,
                                          color: const Color(0xFFB45309),
                                          size: 15.sp,
                                        ),
                                        SizedBox(width: 6.w),
                                        Expanded(
                                          child: Text(
                                            "Do not delete the installed app for at least 3 hours or your rewards will be deducted.",
                                            style: GoogleFonts.plusJakartaSans(
                                              color: const Color(0xFF92400E),
                                              fontSize: 11.5.sp,
                                              fontWeight: FontWeight.w600,
                                              height: 1.3,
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

                        SizedBox(height: 20.h),

                        // BOTTOM BUTTONS: CLAIM REWARD (IF COMPLETED) OR (OPEN APP & CHECK USAGE)
                        if (isCompleted)
                          GestureDetector(
                            onTap: isClaiming.value ? null : handleClaimAndNavigate,
                            child: _LuminousShimmerButton(
                              child: Container(
                                height: 54.h,
                                width: double.infinity,
                                padding: EdgeInsets.symmetric(horizontal: 18.w),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF451010),
                                  borderRadius: BorderRadius.circular(18.r),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF451010)
                                          .withValues(alpha: 0.24),
                                      blurRadius: 14,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: isClaiming.value
                                    ? Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          SizedBox(
                                            width: 17.sp,
                                            height: 17.sp,
                                            child: const CircularProgressIndicator(
                                              strokeWidth: 2.2,
                                              color: Color(0xFFFFCC00),
                                            ),
                                          ),
                                          SizedBox(width: 10.w),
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
                                    : (SplashService.superOfferConfig['superOfferVerificationEnabled'] != false)
                                        ? Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                'Collect Reward',
                                                style: GoogleFonts.plusJakartaSans(
                                                  color: Colors.white,
                                                  fontSize: 15.5.sp,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: -0.2,
                                                ),
                                              ),
                                              Container(
                                                width: 32.w,
                                                height: 32.w,
                                                decoration: const BoxDecoration(
                                                  color: Color(0xFFFFCC00),
                                                  shape: BoxShape.circle,
                                                ),
                                                alignment: Alignment.center,
                                                child: Icon(
                                                  Icons.arrow_forward_rounded,
                                                  color: const Color(0xFF451010),
                                                  size: 17.sp,
                                                ),
                                              ),
                                            ],
                                          )
                                        : Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    'Collect Reward',
                                                    style: GoogleFonts.plusJakartaSans(
                                                      color: Colors.white,
                                                      fontSize: 15.5.sp,
                                                      fontWeight: FontWeight.w800,
                                                      letterSpacing: -0.2,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              Container(
                                                padding: EdgeInsets.symmetric(
                                                  horizontal: 10.w,
                                                  vertical: 5.h,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFFFCC00),
                                                  borderRadius: BorderRadius.circular(12.r),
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
                                                    SizedBox(width: 4.w),
                                                    Text(
                                                      '+$effectiveCoins',
                                                      style: GoogleFonts.plusJakartaSans(
                                                        color: const Color(0xFF451010),
                                                        fontSize: 13.5.sp,
                                                        fontWeight: FontWeight.w800,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                              ),
                            ),
                          )
                        else
                          Row(
                            children: [
                              // 1. OPEN APP BUTTON
                              Expanded(
                                flex: 5,
                                child: GestureDetector(
                                  onTap: () async {
                                    HapticFeedback.lightImpact();
                                    if (SuperOfferNativeManager.isPermissionRequired()) {
                                      final hasPermission = await SuperOfferNativeManager.checkUsagePermission();
                                      if (!hasPermission) {
                                        if (!context.mounted) return;
                                        await CustomStatusPopup.showUsagePermission(
                                          context: context,
                                          onAllow: () async {
                                            await SuperOfferNativeManager.openUsageSettings();
                                          },
                                        );
                                        return;
                                      }
                                    }
                                    final pkg = activePkg.value.trim();
                                    if (pkg.isNotEmpty) {
                                      int startMs = startTimeMs.value;
                                      if (startMs <= 0) {
                                        startMs = DateTime.now().millisecondsSinceEpoch;
                                        startTimeMs.value = startMs;
                                      }
                                      saveStep1(userId, {
                                        'packageName': pkg,
                                        'isInstalled': true,
                                        'startTimeMs': startMs,
                                        'superOfferId': effectiveSoId,
                                      });
                                      final now = DateTime.now().millisecondsSinceEpoch;
                                      lastLaunchTime.value = now;
                                      setStep1LeaveTime(userId, now);
                                      final launched = await SuperOfferNativeManager.launchApp(pkg);
                                      if (!launched && context.mounted) {
                                        clearStep1(userId);
                                        isAdWatched.value = false;
                                        isInstalled.value = false;
                                        usedSeconds.value = 0;
                                        startTimeMs.value = 0;
                                      }
                                    } else if (context.mounted) {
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
                                      borderRadius: BorderRadius.circular(16.r),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF451010).withValues(alpha: 0.2),
                                          blurRadius: 10,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.play_circle_fill_rounded,
                                          color: Colors.white,
                                          size: 20.sp,
                                        ),
                                        SizedBox(width: 6.w),
                                        Text(
                                          'OPEN APP',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: Colors.white,
                                            fontSize: 14.5.sp,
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

                              // 2. CHECK USAGE BUTTON
                              Expanded(
                                flex: 5,
                                child: GestureDetector(
                                  onTap: () async {
                                    HapticFeedback.lightImpact();
                                    final bool isPermRequired = SuperOfferNativeManager.isPermissionRequired();
                                    if (isPermRequired) {
                                      final hasPerm = await SuperOfferNativeManager.checkUsagePermission();
                                      if (!hasPerm && context.mounted) {
                                        await CustomStatusPopup.showUsagePermission(
                                          context: context,
                                          onAllow: () async {
                                            await SuperOfferNativeManager.openUsageSettings();
                                          },
                                        );
                                        return;
                                      }
                                    }
                                    await updateUsage();
                                    if (context.mounted) {
                                      final sec = usedSeconds.value;
                                      if (sec >= effectiveTargetSeconds) {
                                        handleClaimAndNavigate();
                                      } else {
                                        final nextLeft = remainingChecks.value - 1;
                                        if (nextLeft <= 0) {
                                          // 3 checks exhausted & time still incomplete -> Reset to Step 1 screen
                                          remainingChecks.value = 3;
                                          isInstalled.value = false;
                                          usedSeconds.value = 0;
                                          activePkg.value = '';
                                          startTimeMs.value = 0;
                                          isTracking.value = false;
                                          clickTime.value = null;
                                          clearAdClick(userId);
                                          clearStep1(userId);
                                          if (context.mounted) {
                                            CustomToast.showToast(
                                              context,
                                              msg: 'Time not completed! 3 checks exhausted. Please try again.',
                                            );
                                          }
                                        } else {
                                          remainingChecks.value = nextLeft;
                                          final currentSaved = getSavedStep1(userId) ?? {};
                                          saveStep1(userId, {
                                            ...currentSaved,
                                            'checksLeft': nextLeft,
                                          });
                                          CustomToast.showToast(
                                            context,
                                            msg: 'Active time: ${sec}s / ${effectiveTargetSeconds}s ($nextLeft left)',
                                          );
                                        }
                                      }
                                    }
                                  },
                                  child: Container(
                                    height: 50.h,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFF8E1),
                                      borderRadius: BorderRadius.circular(25.r),
                                      border: Border.all(
                                        color: const Color(0xFF451010),
                                        width: 1.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF451010).withValues(alpha: 0.12),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.sync_rounded,
                                          color: const Color(0xFF451010),
                                          size: 18.sp,
                                        ),
                                        SizedBox(width: 5.w),
                                        Flexible(
                                          child: Text(
                                            'Check (${remainingChecks.value} left)',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.plusJakartaSans(
                                              color: const Color(0xFF451010),
                                              fontSize: 13.5.sp,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.1,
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
                      // ========================================================================= //
                      // 🟢 STEP 1: FINISH THIS STEP FOR UNLOCK (REQUIREMENTS & STEPS PIPELINE)     //
                      // (Shows Step 1 Watch Ad -> Step 2 Install -> Step 3 Use -> Step 4 Collect) //
                      // ========================================================================= //
                      ] else ...[
                        // BEFORE INSTALL: CONNECTED STEPS & REQUIREMENTS PIPELINE
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 4.w),
                              child: Row(
                                children: [
                                  Container(
                                    padding: EdgeInsets.all(7.w),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFF8E1),
                                      borderRadius: BorderRadius.circular(11.r),
                                      border: Border.all(
                                        color: const Color(0xFFFFCC00).withValues(alpha: 0.5),
                                        width: 1,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.lock_open_rounded,
                                      color: const Color(0xFF451010),
                                      size: 19.sp,
                                    ),
                                  ),
                                  SizedBox(width: 10.w),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Finish this step for unlock',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF451010),
                                          fontSize: 16.sp,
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
                            ),
                            SizedBox(height: 16.h),
                            _buildConnectedStepCard(
                              stepNumber: 1,
                              title: 'Watch Ad',
                              subtitle: 'Click "WATCH AD" below to watch the sponsored video.',
                              icon: Icons.play_arrow_rounded,
                              iconColor: const Color(0xFF451010),
                              iconBg: const Color(0xFFFAF6F0),
                              isLast: false,
                            ),
                            _buildConnectedStepCard(
                              stepNumber: 2,
                              title: 'Install App',
                              subtitle: 'Install the advertised app from Google Play Store.',
                              icon: Icons.download_rounded,
                              iconColor: const Color(0xFF451010),
                              iconBg: const Color(0xFFFAF6F0),
                              isLast: false,
                            ),
                            _buildConnectedStepCard(
                              stepNumber: 3,
                              title: 'Use App for $durationText',
                              subtitle: 'Open and stay active in the app for at least $durationText.',
                              icon: Icons.timer_rounded,
                              iconColor: const Color(0xFF451010),
                              iconBg: const Color(0xFFFAF6F0),
                              isLast: false,
                            ),
                            _buildConnectedStepCard(
                              stepNumber: 4,
                              title: 'Collect Reward',
                              subtitle: 'Return back to collect your rewards!',
                              icon: Icons.stars_rounded,
                              iconColor: const Color(0xFF451010),
                              iconBg: const Color(0xFFFAF6F0),
                              isLast: true,
                            ),

                            SizedBox(height: 16.h),

                            // IMPORTANT NOTE FOR ALREADY INSTALLED APPS
                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(16.r),
                                border: Border.all(
                                  color: const Color(0xFFFDE68A),
                                  width: 1.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFD97706).withValues(alpha: 0.06),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 32.w,
                                    height: 32.w,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEF3C7),
                                      borderRadius: BorderRadius.circular(10.r),
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      Icons.lightbulb_rounded,
                                      color: const Color(0xFFD97706),
                                      size: 18.sp,
                                    ),
                                  ),
                                  SizedBox(width: 10.w),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Important Note',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFF92400E),
                                            fontSize: 13.sp,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        SizedBox(height: 3.h),
                                        Text(
                                          'If the advertised app is already installed on your phone, simply close the ad and watch a new ad to get a new app.',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFFB45309),
                                            fontSize: 11.5.sp,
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

                            if (!isInstalled.value) ...[
                              SizedBox(height: 20.h),

                              // BOTTOM MAIN WATCH AD BUTTON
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
                                        borderRadius: BorderRadius.circular(16.r),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFF451010).withValues(alpha: 0.2),
                                            blurRadius: 10,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: Center(
                                        child: isAdLoading.value
                                            ? Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  SizedBox(
                                                    width: 18.w,
                                                    height: 18.w,
                                                    child: const CircularProgressIndicator(
                                                      strokeWidth: 2.5,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                  SizedBox(width: 10.w),
                                                  Text(
                                                    'LOADING AD...',
                                                    style: GoogleFonts.plusJakartaSans(
                                                      color: Colors.white,
                                                      fontSize: 15.sp,
                                                      fontWeight: FontWeight.w800,
                                                      letterSpacing: 0.3,
                                                    ),
                                                  ),
                                                ],
                                              )
                                            : Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.play_circle_fill_rounded,
                                                    color: Colors.white,
                                                    size: 22.sp,
                                                  ),
                                                  SizedBox(width: 8.w),
                                                  Text(
                                                    'WATCH AD',
                                                    style: GoogleFonts.plusJakartaSans(
                                                      color: Colors.white,
                                                      fontSize: 16.sp,
                                                      fontWeight: FontWeight.w800,
                                                      letterSpacing: 0.3,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                      ),
                                    ),

                                    // CIRCULAR WHITE & BLACK AD BADGE
                                    Positioned(
                                      top: -8.h,
                                      right: 12.w,
                                      child: Container(
                                        width: 24.w,
                                        height: 24.w,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: const Color(0xFFFFCC00),
                                          border: Border.all(
                                            color: const Color(0xFF451010),
                                            width: 1.5,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.25),
                                              blurRadius: 5,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          'AD',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFF451010),
                                            fontSize: 9.5.sp,
                                            fontWeight: FontWeight.w900,
                                            height: 1.0,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(height: MediaQuery.of(context).padding.bottom + 16.h),
                            ],
                          ],
                        ),
                      ],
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

  Widget _buildConnectedStepCard({
    required int stepNumber,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required bool isLast,
  }) {
    return Container(
      margin: EdgeInsets.only(bottom: isLast ? 0 : 10.h),
      padding: EdgeInsets.symmetric(horizontal: 13.w, vertical: 12.h),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF9),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
          color: const Color(0xFFEDE6DA),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF451010).withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left: Butter-Yellow Step Number Badge
          Container(
            width: 42.w,
            height: 42.w,
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8E1),
              borderRadius: BorderRadius.circular(13.r),
              border: Border.all(
                color: const Color(0xFFFFCC00),
                width: 1,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              '0$stepNumber',
              style: GoogleFonts.plusJakartaSans(
                color: const Color(0xFF451010),
                fontSize: 15.sp,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          SizedBox(width: 12.w),

          // Center: Title & Subtitle
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF451010),
                    fontSize: 14.5.sp,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF6B6A75),
                    fontSize: 11.5.sp,
                    fontWeight: FontWeight.w500,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 10.w),

          // Right: Gradient-Tinted Icon (Icon Only, No Solid Circle BG)
          Container(
            width: 36.w,
            height: 36.w,
            decoration: BoxDecoration(
              color: iconBg,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: ShaderMask(
              shaderCallback: (bounds) => LinearGradient(
                colors: switch (stepNumber) {
                  1 => const [Color(0xFFFBBF24), Color(0xFFD97706)], // Amber
                  2 => const [Color(0xFF4ADE80), Color(0xFF16A34A)], // Emerald
                  3 => const [Color(0xFF38BDF8), Color(0xFF0284C7)], // Sky
                  _ => const [Color(0xFFFB7185), Color(0xFFE11D48)], // Rose
                },
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ).createShader(bounds),
              blendMode: BlendMode.srcIn,
              child: Icon(
                icon,
                color: Colors.white,
                size: 22.sp,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Luminous Unified Full-Button Shimmer Sweep (Properly Rounded & Confined)
class _LuminousShimmerButton extends HookWidget {
  const _LuminousShimmerButton({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ctrl = useAnimationController(
      duration: const Duration(milliseconds: 2800),
    );

    useEffect(() {
      ctrl.repeat();
      return null;
    }, [ctrl]);

    return ClipRRect(
      borderRadius: BorderRadius.circular(25.r),
      child: AnimatedBuilder(
        animation: ctrl,
        builder: (context, child) {
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) {
              final double offset = (ctrl.value * 2.8) - 1.4;
              return LinearGradient(
                begin: const Alignment(-1.0, -0.3),
                end: const Alignment(1.0, 0.3),
                colors: [
                  Colors.white.withValues(alpha: 0.0),
                  Colors.white.withValues(alpha: 0.22),
                  Colors.white.withValues(alpha: 0.85),
                  Colors.white.withValues(alpha: 0.22),
                  Colors.white.withValues(alpha: 0.0),
                ],
                stops: const [0.0, 0.35, 0.5, 0.65, 1.0],
                transform: _OffsetGradientTransform(offset),
              ).createShader(bounds);
            },
            child: child,
          );
        },
        child: child,
      ),
    );
  }
}

class _OffsetGradientTransform extends GradientTransform {
  const _OffsetGradientTransform(this.offset);
  final double offset;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(bounds.width * offset, 0.0, 0.0);
  }
}
