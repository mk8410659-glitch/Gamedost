// ignore_for_file: unused_import, deprecated_member_use, depend_on_referenced_packages
import 'dart:async';
import 'dart:ui' as ui;

import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:get_storage/get_storage.dart';
import '../../../../../utils/routes/routes_import.gr.dart';

import '../../../../../services/ad_manager.dart';
import '../../../../../services/analytics_service.dart';
import '../../../../../services/cloud_functions.dart';
import '../../../../../services/launch_url.dart';
import '../../../../b_splash_stage/splash_service.dart';
import '../../../../../services/trackmyuser_service.dart';
import '../../../../../utils/helper/helper.dart';
import '../../../../../widgets/common/custom_elevated_button.dart';
import '../../../../../widgets/common/custom_loading.dart';
import '../../../provider/dashboard_provider.dart';
import 'super_offer_provider.dart';
import '../../../../../widgets/common/custom_status_popup.dart';
import 'super_offer_native_manager.dart';
import 'super_offer_step1_screen.dart';
import 'super_offer_step2_list_screen.dart';

class SuperOfferWidget extends HookConsumerWidget {
  const SuperOfferWidget({
    super.key,
    required this.gems,
    required this.gemsRequired,
    required this.coins,
    required this.adsRequired,
    required this.installTask,
    this.superOfferVerificationEnabled = true,
    required this.userId,
    required this.dailyGemsForInstall,
    required this.gameGems,
    required this.installGems,
    required this.eligible,
    required this.lastClaimedAt,
    required this.hoursGap,
    this.gapMinutes = 60,
    this.isUnlocked = false,
    this.limitType = 'hours',
  });

  final int gems;
  final int coins;
  final int gemsRequired;
  final bool adsRequired;
  final bool installTask;
  final bool superOfferVerificationEnabled;
  final String userId;
  final int gameGems;
  final int installGems;
  final int dailyGemsForInstall;
  final bool eligible;
  final DateTime? lastClaimedAt;
  final int hoursGap;
  final int gapMinutes;
  final bool isUnlocked;
  final String limitType;

  static const String _unlockedStorageKey = 'super_offer_unlocked';
  static const String _lastClaimStorageKey = 'super_offer_last_claim_ts';

  static bool isOfferUnlocked(String userId) {
    try {
      final box = GetStorage();
      final uid = userId.trim();
      final unlocked = (box.read<bool>('${_unlockedStorageKey}_$uid') ?? false) ||
                       (box.read<bool>(_unlockedStorageKey) ?? false);
      if (!unlocked) return false;
      final unlockDateStr = box.read<String>('super_offer_unlocked_date_$uid') ??
                            box.read<String>('super_offer_unlocked_date');
      final todayStr = DateTime.now().toIso8601String().split('T')[0];
      if (unlockDateStr != null && unlockDateStr != todayStr) {
        box.write('${_unlockedStorageKey}_$uid', false);
        box.write(_unlockedStorageKey, false);
        return false;
      }
      final unlockTs = box.read<int>('super_offer_unlocked_ts_$uid') ??
                       box.read<int>('super_offer_unlocked_ts') ?? 0;
      final claimTs = getLastClaimTs(userId) ?? 0;
      if (claimTs > 0 && unlockTs > 0 && claimTs >= unlockTs) {
        box.write('${_unlockedStorageKey}_$uid', false);
        box.write(_unlockedStorageKey, false);
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static void setOfferUnlocked(String userId, bool unlocked) {
    try {
      final box = GetStorage();
      final uid = userId.trim();
      box.write('${_unlockedStorageKey}_$uid', unlocked);
      box.write(_unlockedStorageKey, unlocked);
      if (unlocked) {
        final todayStr = DateTime.now().toIso8601String().split('T')[0];
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        box.write('super_offer_unlocked_date_$uid', todayStr);
        box.write('super_offer_unlocked_date', todayStr);
        box.write('super_offer_unlocked_ts_$uid', nowMs);
        box.write('super_offer_unlocked_ts', nowMs);
      } else {
        box.remove('super_offer_unlocked_date_$uid');
        box.remove('super_offer_unlocked_date');
        box.remove('super_offer_unlocked_ts_$uid');
        box.remove('super_offer_unlocked_ts');
        SplashService.superOfferConfig['superOfferId'] = '';
      }
    } catch (_) {}
  }

  static int? getLastClaimTs(String userId) {
    try {
      final box = GetStorage();
      return box.read<int>('${_lastClaimStorageKey}_$userId');
    } catch (_) {
      return null;
    }
  }

  static void recordClaimTs(String userId) {
    try {
      final box = GetStorage();
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      box.write('${_lastClaimStorageKey}_$userId', nowMs);
      box.write(_lastClaimStorageKey, nowMs);
      final currentClaims = (SplashService.superOfferConfig['claimsToday'] as num?)?.toInt() ?? 0;
      SplashService.superOfferConfig['claimsToday'] = currentClaims + 1;
      setOfferUnlocked(userId, false);
    } catch (_) {}
  }

  static void clearClaimTs(String userId) {
    try {
      final box = GetStorage();
      final uid = userId.trim();
      box.remove('${_lastClaimStorageKey}_$uid');
      box.remove(_lastClaimStorageKey);
    } catch (_) {}
  }

  void showResultDialog(
    BuildContext context,
    WidgetRef ref,
    int coins,
    int gemsRequired,
    bool success, {
    bool alreadyClaimed = false,
  }) {
    if (success) {
      CustomStatusPopup.showSuccess(
        context: context,
        title: 'Offer Completed!',
        message: 'You have earned +$coins Coins!',
        primaryButtonText: alreadyClaimed ? 'AWESOME' : 'CLAIM NOW',
        onPrimaryTap: () async {
          if (!alreadyClaimed) {
            recordClaimTs(userId);
            ref.invalidate(DashboardService.userDataProvider(userId));
            ref.invalidate(superOfferVerifierProvider(userId));
            await CloudFunctions.claimSuperOffer(coins, gemsRequired);
            ref.invalidate(DashboardService.userDataProvider(userId));
            ref.invalidate(superOfferVerifierProvider(userId));
          }
        },
      );
    } else {
      CustomStatusPopup.showFailed(
        context: context,
        tag: 'Oops!',
        title: 'Task Not Completed!',
        message: 'Task was not completed! Please install the app and complete the steps to receive your reward.',
        primaryButtonText: 'TRY AGAIN',
      );
    }
  }

  void lessGemsPopup({
    required BuildContext context,
    required int gameGems,
    required int installGems,
  }) {
    CustomStatusPopup.showWarning(
      context: context,
      tag: 'Need More Gems',
      title: 'Not Enough Gems',
      message: 'You need more gems to unlock Super Offer. Play games to get more gems!',
      primaryButtonText: 'PLAY GAME',
      primaryButtonColor: const Color(0xFF451010),
      onPrimaryTap: () {
        AutoRouter.of(context).push(
          ArrowWaveScreenRoute(
            userId: userId,
            gameGems: gameGems,
            installGems: installGems,
            dailyGemsForInstall: dailyGemsForInstall,
            gemsRequired: gemsRequired,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isTracking = useState(false);
    final clickTime = useState<DateTime?>(null);
    final lifecycleState = useAppLifecycleState();

    final localClaimTs = getLastClaimTs(userId);
    final DateTime? localClaimDate = localClaimTs != null ? DateTime.fromMillisecondsSinceEpoch(localClaimTs) : null;
    final effectiveMinutes = gapMinutes > 0 ? gapMinutes : (hoursGap * 60);

    final config = SplashService.superOfferConfig;
    final int dailyLimit = (config['dailyLimit'] as num?)?.toInt() ??
        int.tryParse(config['superOfferDailyLimit']?.toString() ?? '') ??
        int.tryParse(config['dailyLimit']?.toString() ?? '') ??
        1;
    final int claimsToday = (config['claimsToday'] as num?)?.toInt() ?? 0;

    final now = DateTime.now();

    final pendingOffersAsync = ref.watch(pendingOffersProvider(userId));
    final backendOffers = pendingOffersAsync.value;
    final localSaved = SuperOfferStep2ListScreen.getSavedOffers(userId);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final hasRecentLocal = localSaved.any((o) {
      final sAt = (o['savedAt'] as num?)?.toInt() ?? 0;
      return (nowMs - sAt) < 45000;
    });

    if (installTask && pendingOffersAsync.hasValue && !pendingOffersAsync.isLoading && (backendOffers == null || backendOffers.isEmpty) && !hasRecentLocal) {
      SuperOfferStep2ListScreen.clearAllOffers(userId);
    }

    final Map<String, Map<String, dynamic>> offersMap = {};
    for (final o in localSaved) {
      final k = (o['packageName'] ?? o['appName'] ?? o['superOfferId'] ?? '').toString().trim().toLowerCase();
      if (k.isNotEmpty) offersMap[k] = Map<String, dynamic>.from(o);
    }
    if (backendOffers != null) {
      for (final o in backendOffers) {
        final k = (o['packageName'] ?? o['appName'] ?? o['superOfferId'] ?? '').toString().trim().toLowerCase();
        if (k.isNotEmpty) {
          if (offersMap.containsKey(k)) {
            final localItem = offersMap[k]!;
            final bool isLocalProofSubmitted = (localItem['proofSubmitted'] == true) ||
                localItem['proofStatus'] == 'pending' ||
                localItem['proofStatus'] == 'approved';

            offersMap[k] = {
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
            offersMap[k] = Map<String, dynamic>.from(o);
          }
        }
      }
    }
    final effectiveOffers = offersMap.values.toList();
    final hasPendingStep2 = effectiveOffers.any((e) {
      final status = e['status']?.toString().toLowerCase().trim() ?? '';
      if (status == 'removed' || status == 'uninstalled') return false;
      final snap = e['configSnapshot'];
      final m = (snap is Map && snap['activeMethod'] != null)
          ? (snap['activeMethod'] as num?)?.toInt()
          : ((e['activeMethod'] as num?)?.toInt() ?? (SplashService.superOfferConfig['activeMethod'] as num?)?.toInt());
      final isScreenshotOn = (m == 4) || (m == null && (e['isVerificationEnabled'] != false));
      if (isScreenshotOn) {
        final pStatus = e['proofStatus']?.toString().toLowerCase().trim() ?? '';
        final isSub = (e['proofSubmitted'] == true) || pStatus == 'pending' || pStatus == 'approved';
        return !isSub;
      }
      return false;
    });

    final bool isDailyLimitReached = (limitType == 'daily') && dailyLimit > 0 && claimsToday >= dailyLimit;

    // A claim made within the last 45 seconds means the offer was just completed
    final bool isRecentlyClaimed = localClaimDate != null && now.difference(localClaimDate).inSeconds < 45;

    final box = GetStorage();
    final unlockTs = box.read<int>('super_offer_unlocked_ts_$userId') ?? box.read<int>('super_offer_unlocked_ts') ?? 0;
    final bool isJustLocallyUnlocked = unlockTs > 0 && (nowMs - unlockTs) < 15000;

    if (isDailyLimitReached) {
      if (isOfferUnlocked(userId)) {
        setOfferUnlocked(userId, false);
      }
      SuperOfferStep1Screen.clearStep1(userId);
    } else if (isUnlocked && !isRecentlyClaimed) {
      setOfferUnlocked(userId, true);
    } else if (!isUnlocked && !isJustLocallyUnlocked) {
      // 🔒 Server is authoritative: if server says Locked (e.g. Admin locked it), force local state to locked!
      if (isOfferUnlocked(userId)) {
        setOfferUnlocked(userId, false);
      }
      SuperOfferStep1Screen.clearStep1(userId);
    }

    final bool isLocallyUnlocked = !isRecentlyClaimed && (isUnlocked || (isOfferUnlocked(userId) && isJustLocallyUnlocked)) && !isDailyLimitReached;
    final bool hasPendingStep1 = isLocallyUnlocked &&
        (SuperOfferStep1Screen.getSavedStep1(userId) != null || SuperOfferStep1Screen.getFirstAdClick(userId) > 0 || isOfferUnlocked(userId));
    final bool hasPendingOffers = hasPendingStep1;
    final bool isUserInProgress = hasPendingOffers || isLocallyUnlocked;

    // In Method 4, or when offer is already unlocked/in progress,
    // do NOT start cooldown timer or daily limit lock!
    final DateTime? serverClaimDate = lastClaimedAt;
    final DateTime? mostRecentClaim = (serverClaimDate != null && localClaimDate != null)
        ? (serverClaimDate.isAfter(localClaimDate) ? serverClaimDate : localClaimDate)
        : (serverClaimDate ?? localClaimDate);

    final bool isCooldownActive = !isUserInProgress &&
        limitType == 'hours' &&
        mostRecentClaim != null &&
        now.difference(mostRecentClaim).inMinutes < effectiveMinutes;

    final bool isJustClaimedLocally = !isUserInProgress &&
        isDailyLimitReached &&
        localClaimDate != null &&
        now.difference(localClaimDate).inSeconds < 30;

    final bool isOfferLocked = !isUserInProgress && (isDailyLimitReached ||
        isCooldownActive ||
        (!eligible) ||
        isJustClaimedLocally);

    final isTimerExpired = useState<bool>(false);

    useEffect(() {
      isTimerExpired.value = false;
      Future.microtask(() async {
        if (!context.mounted) return;
        await SuperOfferStep2ListScreen.checkAndDeductUninstalledOffers(context, ref, userId);
      });
      return null;
    }, [lastClaimedAt, eligible, isDailyLimitReached, isUserInProgress]);

    final bool effectiveEligible = isUserInProgress
        ? true
        : (isDailyLimitReached || isCooldownActive
            ? false
            : (isTimerExpired.value
                ? true
                : (isOfferLocked ? false : eligible)));

    final DateTime? effectiveLastClaimedAt = isUserInProgress
        ? null
        : (mostRecentClaim ?? (isOfferLocked ? now : null));

    final remainingTime = useState<Duration>(Duration.zero);

    useEffect(() {
      if (hasPendingStep2 || effectiveEligible || effectiveLastClaimedAt == null || isDailyLimitReached) return null;

      void updateTime() {
        final nextAvailable = effectiveLastClaimedAt.add(Duration(minutes: effectiveMinutes));
        final diff = nextAvailable.difference(DateTime.now());
        if (diff.isNegative || diff.inSeconds <= 0) {
          remainingTime.value = Duration.zero;
          if (!isTimerExpired.value) {
            isTimerExpired.value = true;
            clearClaimTs(userId);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              ref.invalidate(superOfferVerifierProvider(userId));
            });
          }
        } else {
          isTimerExpired.value = false;
          remainingTime.value = diff;
        }
      }

      updateTime();
      final timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        updateTime();
      });

      return timer.cancel;
    }, [effectiveEligible, effectiveLastClaimedAt, gapMinutes, hoursGap, isDailyLimitReached]);

    String formatDuration(Duration duration) {
      if (isDailyLimitReached) {
        return 'Tomorrow';
      }
      if (effectiveLastClaimedAt == null) {
        return '00:00:00';
      }
      final effectiveMinutes = gapMinutes > 0 ? gapMinutes : (hoursGap * 60);
      if (effectiveMinutes >= 1440) {
        return 'Tomorrow';
      }
      if (duration.inSeconds <= 0) {
        return '00:00:00';
      }
      final hours = duration.inHours.toString().padLeft(2, '0');
      final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
      final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
      return '$hours:$minutes:$seconds';
    }

    useValueChanged<AppLifecycleState?, void>(lifecycleState, (_, __) {
      if (isTracking.value &&
          lifecycleState == AppLifecycleState.resumed &&
          clickTime.value != null) {
        final secondsSpent = DateTime.now()
            .difference(clickTime.value!)
            .inSeconds;

        isTracking.value = false;
        clickTime.value = null;

        Future.microtask(() {
          if (!context.mounted) return;
          showResultDialog(context, ref, coins, gemsRequired, secondsSpent > 90);
        });
      }
    });

    final isButtonLoading = useState<bool>(false);
    final buttonLoadingText = useState<String>('Loading...');

    final currentPkg = config['packageName']?.toString() ?? '';

    final int activeMethod = (config['activeMethod'] as num?)?.toInt() ??
        (superOfferVerificationEnabled ? ((config['screenshotVerificationEnabled'] == true) ? 4 : 3) : (installTask ? 2 : 1));
    final List steps = config['usageSteps'] is List ? (config['usageSteps'] as List) : [];
    final bool isMultiStep = (activeMethod == 3 || activeMethod == 4);
    int displayCoins = coins;
    if (isMultiStep) {
      final int configuredReward = ((config['reward'] as num?)?.toInt() ?? 0);
      final int installCoins = configuredReward > 100 ? configuredReward : (coins > 0 ? coins : (configuredReward > 0 ? configuredReward : 768));
      final bool isScreenshotEnabled = (activeMethod == 4 && config['screenshotVerificationEnabled'] != false);
      final int screenshotCoins = config['screenshotCoins'] != null
          ? (int.tryParse(config['screenshotCoins'].toString()) ?? (installCoins * 0.75).round())
          : (installCoins * 0.75).round();

      int totalUsageCoins = 0;
      for (var s in steps) {
        if (s is Map && s['coins'] != null) {
          totalUsageCoins += (s['coins'] as num).toInt();
        }
      }

      displayCoins = installCoins + (isScreenshotEnabled ? screenshotCoins : 0) + totalUsageCoins;
    }

    final bool isAlreadyUnlocked = !installTask
        ? isLocallyUnlocked
        : (hasPendingOffers || isLocallyUnlocked);

    final isUnlockedState = useState<bool>(isAlreadyUnlocked);

    useEffect(() {
      if (isRecentlyClaimed || isDailyLimitReached || isCooldownActive || !isAlreadyUnlocked) {
        isUnlockedState.value = isAlreadyUnlocked;
      } else if (isAlreadyUnlocked) {
        isUnlockedState.value = true;
      }
      if (isAlreadyUnlocked && !installTask) {
        AdManager().preloadRewarded();
      }
      return null;
    }, [isAlreadyUnlocked, isUnlocked, hasPendingStep1, installTask, isOfferLocked, isDailyLimitReached, isCooldownActive, isRecentlyClaimed]);

    final bool isEffectiveUnlocked = isAlreadyUnlocked || isUnlockedState.value;

    Future<void> handleTap() async {
      if (isButtonLoading.value) return;

      if (!isEffectiveUnlocked && gems < gemsRequired) {
        lessGemsPopup(
          context: context,
          gameGems: gameGems,
          installGems: installGems,
        );
        return;
      }

      // FLOW 1: Method 1 (installTask == false) -> Watch Ad flow
      if (!installTask) {
        // Step 1: If not unlocked yet -> Deduct Gems & Show "Watch Ad" Button (Do NOT auto-load ad)
        if (!isEffectiveUnlocked) {
          buttonLoadingText.value = 'Unlocking...';
          isButtonLoading.value = true;
          // Preload rewarded ad concurrently with gem deduction (User has intent to watch)
          AdManager().preloadRewarded();
          try {
            final res = await CloudFunctions.deductSuperOfferGems(gemsRequired, packageName: currentPkg);
            if (res != null) {
              final freshSoId = (res['superOfferId'] ?? res['configSnapshot']?['superOfferId'])?.toString() ?? '';
              if (freshSoId.isNotEmpty) {
                SplashService.superOfferConfig['superOfferId'] = freshSoId;
              }
              clearClaimTs(userId);
              setOfferUnlocked(userId, true);
              TrackMyUserService.triggerDynamicEvent(
                screen: 'super_offer',
                action: 'unlock_offer_success',
              );
              isUnlockedState.value = true;
              ref.invalidate(DashboardService.userDataProvider(userId));
              ref.invalidate(superOfferVerifierProvider(userId));
              AdManager().preloadRewarded();
            }
          } catch (_) {
          } finally {
            isButtonLoading.value = false;
          }
          return;
        }

        // Step 2: Already Unlocked -> User clicked "Watch Ad" button!
        if (!adsRequired) {
          buttonLoadingText.value = 'Claiming...';
          isButtonLoading.value = true;
          try {
            await CloudFunctions.claimSuperOffer(coins, 0, userId: userId);
            recordClaimTs(userId);
            setOfferUnlocked(userId, false);
            isUnlockedState.value = false;
            ref.invalidate(DashboardService.userDataProvider(userId));
            ref.invalidate(superOfferVerifierProvider(userId));
            if (context.mounted) {
              showResultDialog(context, ref, coins, 0, true, alreadyClaimed: true);
            }
          } catch (_) {
          } finally {
            isButtonLoading.value = false;
          }
          return;
        }

        // Ad is required -> NOW change button to 'Loading ad...' and play rewarded ad!
        buttonLoadingText.value = 'Loading ad...';
        isButtonLoading.value = true;
        final adCompleter = Completer<void>();
        try {
          await AdManager().showRewardedAd(
            context: context,
            onReward: () async {},
            onAdClicked: () async {},
            onAdClosed: (bool success) async {
              try {
                buttonLoadingText.value = 'Claiming...';
                await CloudFunctions.claimSuperOffer(coins, 0, userId: userId);
                recordClaimTs(userId);
                setOfferUnlocked(userId, false);
                isUnlockedState.value = false;
                ref.invalidate(DashboardService.userDataProvider(userId));
                ref.invalidate(superOfferVerifierProvider(userId));
                if (context.mounted) {
                  showResultDialog(context, ref, coins, 0, true, alreadyClaimed: true);
                }
              } catch (e) {
                debugPrint('❌ Error claiming super offer step 2: $e');
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: Colors.red,
                      content: Text('Claim failed: ${e.toString().replaceAll("Exception:", "").trim()}'),
                    ),
                  );
                }
              } finally {
                isButtonLoading.value = false;
                if (!adCompleter.isCompleted) {
                  adCompleter.complete();
                }
              }
            },
            onAdFailed: () async {
              try {
                buttonLoadingText.value = 'Claiming...';
                await CloudFunctions.claimSuperOffer(coins, 0, userId: userId);
                recordClaimTs(userId);
                setOfferUnlocked(userId, false);
                isUnlockedState.value = false;
                ref.invalidate(DashboardService.userDataProvider(userId));
                ref.invalidate(superOfferVerifierProvider(userId));
                if (context.mounted) {
                  showResultDialog(context, ref, coins, 0, true, alreadyClaimed: true);
                }
              } catch (e) {
                debugPrint('❌ Error claiming super offer step 2 on ad fail: $e');
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: Colors.red,
                      content: Text('Claim failed: ${e.toString().replaceAll("Exception:", "").trim()}'),
                    ),
                  );
                }
              } finally {
                isButtonLoading.value = false;
                if (!adCompleter.isCompleted) {
                  adCompleter.complete();
                }
              }
            },
          );
          await adCompleter.future.timeout(
            const Duration(seconds: 45),
            onTimeout: () {},
          );
        } finally {
          isButtonLoading.value = false;
        }
        return;
      }

      // FLOW 2: Method 2 (installTask == true, superOfferVerificationEnabled == false)
      final bool isMultiStepMethod = (activeMethod == 3 || activeMethod == 4);
      if (!superOfferVerificationEnabled && !isMultiStepMethod) {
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

        if (!isEffectiveUnlocked) {
          buttonLoadingText.value = 'Unlocking...';
          isButtonLoading.value = true;
          try {
            final res = await CloudFunctions.deductSuperOfferGems(gemsRequired, packageName: currentPkg);
            if (res != null) {
              String freshSoId = (res['superOfferId'] ?? res['configSnapshot']?['superOfferId'])?.toString() ?? '';
              if (freshSoId.isEmpty) {
                final cleanPkg = currentPkg.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
                freshSoId = 'SO_${cleanPkg.isNotEmpty ? cleanPkg : "app"}_${DateTime.now().microsecondsSinceEpoch}';
              }
              SplashService.superOfferConfig['superOfferId'] = freshSoId;
              if (currentPkg.isNotEmpty) {
                SuperOfferStep2ListScreen.clearPackageLocallyUninstalled(currentPkg);
              }
              clearClaimTs(userId);
              setOfferUnlocked(userId, true);
              TrackMyUserService.triggerDynamicEvent(
                screen: 'super_offer',
                action: 'unlock_offer_success',
              );
              SuperOfferStep1Screen.clearStep1(userId);
              isUnlockedState.value = true;
              ref.invalidate(DashboardService.userDataProvider(userId));
              ref.invalidate(superOfferVerifierProvider(userId));
              refreshSuperOfferProviders(ref, userId);
            } else {
              return;
            }
          } catch (_) {
            return;
          } finally {
            isButtonLoading.value = false;
          }
        }

        final initialUsageSeconds = (config['initialUsageSeconds'] as num?)?.toInt() ??
            int.tryParse(config['initialUsageSeconds']?.toString() ?? '') ??
            120;

        String existingSoId = (SplashService.superOfferConfig['superOfferId']?.toString() ?? '').trim();
        if (existingSoId.isEmpty) {
          final cleanPkg = currentPkg.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
          existingSoId = 'SO_${cleanPkg.isNotEmpty ? cleanPkg : "app"}_${DateTime.now().microsecondsSinceEpoch}';
          SplashService.superOfferConfig['superOfferId'] = existingSoId;
        }
        if (!context.mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => SuperOfferStep1Screen(
              userId: userId,
              coins: coins,
              gemsRequired: 0,
              packageName: currentPkg,
              superOfferId: existingSoId.isNotEmpty ? existingSoId : null,
              targetSeconds: initialUsageSeconds,
            ),
          ),
        );

        if (!context.mounted) return;
        isUnlockedState.value = isOfferUnlocked(userId);
        Future.microtask(() async {
          try {
            await SuperOfferStep2ListScreen.syncSavedOffers(userId);
            if (context.mounted) {
              ref.invalidate(DashboardService.userDataProvider(userId));
              refreshSuperOfferProviders(ref, userId, force: true);
            }
          } catch (_) {}
        });
        return;
      }

      // FLOW 2: superOfferVerificationEnabled == true (Verification ON)
      // Case 2A: Offer is already unlocked or pending
      if (isEffectiveUnlocked) {
        if (!hasPendingStep2) {
          // If Step 1 is in progress (unlocked but not claimed yet), open Step 1 Screen instantly!
          final initialUsageSeconds = (config['initialUsageSeconds'] as num?)?.toInt() ??
              int.tryParse(config['initialUsageSeconds']?.toString() ?? '') ??
              120;

          String existingSoId = (SplashService.superOfferConfig['superOfferId']?.toString() ?? '').trim();
          if (existingSoId.isEmpty) {
            final cleanPkg = currentPkg.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
            existingSoId = 'SO_${cleanPkg.isNotEmpty ? cleanPkg : "app"}_${DateTime.now().microsecondsSinceEpoch}';
            SplashService.superOfferConfig['superOfferId'] = existingSoId;
          }
          if (!context.mounted) return;
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => SuperOfferStep1Screen(
                userId: userId,
                coins: coins,
                gemsRequired: 0,
                packageName: currentPkg,
                superOfferId: existingSoId.isNotEmpty ? existingSoId : null,
                targetSeconds: initialUsageSeconds,
              ),
            ),
          );

          if (!context.mounted) return;
          isUnlockedState.value = isOfferUnlocked(userId);
          Future.microtask(() async {
            try {
              await SuperOfferStep2ListScreen.syncSavedOffers(userId);
              if (context.mounted) {
                ref.invalidate(DashboardService.userDataProvider(userId));
                refreshSuperOfferProviders(ref, userId, force: true);
              }
            } catch (_) {}
          });
          return;
        }

        final savedList = SuperOfferStep2ListScreen.getSavedOffers(userId);

        final pendingOffer = savedList.firstWhere(
          (e) => (e['packageName'] == currentPkg || e['appName'] == config['appName']),
          orElse: () => savedList.firstWhere(
            (e) => e['status'] != 'removed' && e['status'] != 'uninstalled',
            orElse: () => savedList.isNotEmpty ? savedList.first : <String, dynamic>{},
          ),
        );

        // If Step 1 was already claimed and waiting for proof review or usage steps:
        final activePackageName = pendingOffer['packageName']?.toString() ?? currentPkg;
        final activeAppName = pendingOffer['appName']?.toString() ?? config['appName']?.toString() ?? 'Super Offer App';
        final activeCoins = (pendingOffer['coins'] as num?)?.toInt() ?? coins;

        if (!context.mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => SuperOfferStep2ListScreen(
              userId: userId,
              coins: activeCoins,
              packageName: activePackageName,
              appName: activeAppName,
              installTimeText: 'Pending Verification',
            ),
          ),
        );

        if (context.mounted) {
          try {
            ref.invalidate(DashboardService.userDataProvider(userId));
            refreshSuperOfferProviders(ref, userId, force: true);
            isUnlockedState.value = isOfferUnlocked(userId);
            SuperOfferStep2ListScreen.syncSavedOffers(userId);
          } catch (_) {}
        }
        return;
      }

      // Case 2B: Unlocking for the first time
      // STEP A: App Usage Permission Check FIRST!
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

      // STEP B: Deduct Gems Instantly & Change Button to Complete Now
      isButtonLoading.value = true;
      try {
        final res = await CloudFunctions.deductSuperOfferGems(gemsRequired, packageName: currentPkg);
        if (res != null) {
          String freshSoId = (res['superOfferId'] ?? res['configSnapshot']?['superOfferId'])?.toString() ?? '';
          if (freshSoId.isEmpty) {
            final cleanPkg = currentPkg.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
            freshSoId = 'SO_${cleanPkg.isNotEmpty ? cleanPkg : "app"}_${DateTime.now().microsecondsSinceEpoch}';
          }
          SplashService.superOfferConfig['superOfferId'] = freshSoId;
          if (currentPkg.isNotEmpty) {
            SuperOfferStep2ListScreen.clearPackageLocallyUninstalled(currentPkg);
          }
          clearClaimTs(userId);
          setOfferUnlocked(userId, true);
          TrackMyUserService.triggerDynamicEvent(
            screen: 'super_offer',
            action: 'unlock_offer_success',
          );
          SuperOfferStep1Screen.clearStep1(userId);
          isUnlockedState.value = true;
          ref.invalidate(DashboardService.userDataProvider(userId));
          ref.invalidate(superOfferVerifierProvider(userId));
          refreshSuperOfferProviders(ref, userId);

          final appName = config['appName']?.toString() ?? 'Super Offer App';

          if (currentPkg.isNotEmpty) {
            final activeMethodNum = (config['activeMethod'] as num?)?.toInt() ?? 4;
            await CloudFunctions.logSuperOfferActivity(
              packageName: currentPkg,
              appName: appName,
              stepNumber: 1,
              stepName: 'Install App & Launch',
              stepType: 'install',
              status: 'started',
              coins: 0,
              superOfferId: freshSoId.isNotEmpty ? freshSoId : '',
              activeMethod: activeMethodNum,
            );
          }

          // Open SuperOfferStep1Screen so they can do the install/watch ad task
          final initialUsageSeconds = (config['initialUsageSeconds'] as num?)?.toInt() ??
              int.tryParse(config['initialUsageSeconds']?.toString() ?? '') ??
              120;

          // Immediately turn off button loading before navigating so back press never shows loading
          isButtonLoading.value = false;

          if (context.mounted) {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => SuperOfferStep1Screen(
                  userId: userId,
                  coins: coins,
                  gemsRequired: 0,
                  packageName: currentPkg,
                  superOfferId: freshSoId.isNotEmpty ? freshSoId : null,
                  targetSeconds: initialUsageSeconds,
                ),
              ),
            );

            if (context.mounted) {
              isUnlockedState.value = isOfferUnlocked(userId);
              Future.microtask(() async {
                try {
                  await SuperOfferStep2ListScreen.syncSavedOffers(userId);
                  if (context.mounted) {
                    ref.invalidate(DashboardService.userDataProvider(userId));
                    refreshSuperOfferProviders(ref, userId, force: true);
                  }
                } catch (_) {}
              });
            }
          }
        }
      } catch (_) {
      } finally {
        isButtonLoading.value = false;
      }
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28.r),
        border: Border.all(
          color: const Color(0xFFFFD000),
          width: 1.6,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF650D12).withValues(alpha: 0.12),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: const Color(0xFFFFB800).withValues(alpha: 0.16),
            blurRadius: 14,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26.r),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Color(0xFFFFD000),
                Color(0xFFFFF3B8),
                Color(0xFFFFFFFF),
              ],
              stops: [0.0, 0.45, 0.85],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Golden Gradient Reward Showcase Section
              Padding(
                padding: EdgeInsets.fromLTRB(16.w, 18.h, 16.w, 12.h),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Left: Large 3D Fire Reward Icon with Golden Pedestal Glow
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 68.w,
                          height: 68.w,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                Colors.white.withValues(alpha: 0.9),
                                const Color(0xFFFFD000).withValues(alpha: 0.25),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 64.w,
                          height: 64.w,
                          child: Image.asset(
                            'assets/icons/suprerofferdhn.png',
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.high,
                            errorBuilder: (_, __, ___) => Image.asset(
                              'assets/icons/super.png',
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(width: 10.w),

                    // Center: SUPER REWARD Pill + Golden Coins Icon & +20 Amount
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFFFD000), Color(0xFFFFB800)],
                              ),
                              borderRadius: BorderRadius.circular(20.r),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFFFB800).withValues(alpha: 0.3),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Text(
                              'SUPER REWARD',
                              maxLines: 1,
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF650D12),
                                fontSize: 10.sp,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.7,
                              ),
                            ),
                          ),
                          SizedBox(height: 8.h),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Image.asset(
                                'assets/icons/money.png',
                                height: 24.w,
                                width: 24.w,
                                fit: BoxFit.contain,
                              ),
                              SizedBox(width: 6.w),
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '+$displayCoins',
                                    maxLines: 1,
                                    style: GoogleFonts.plusJakartaSans(
                                      color: const Color(0xFF650D12),
                                      fontSize: 26.sp,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -0.5,
                                      height: 1.0,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 8.w),

                    // Right: Interactive Dark Maroon Fee Button
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        if (!isEffectiveUnlocked && gems < gemsRequired) {
                          lessGemsPopup(
                            context: context,
                            gameGems: gameGems,
                            installGems: installGems,
                          );
                        } else if (!isButtonLoading.value &&
                            !isOfferLocked &&
                            (effectiveEligible || isEffectiveUnlocked)) {
                          handleTap();
                        }
                      },
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 8.h),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF781218), Color(0xFF52080D)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          borderRadius: BorderRadius.circular(14.r),
                          border: Border.all(
                            color: const Color(0xFFFFD000),
                            width: 1.4,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF650D12).withValues(alpha: 0.25),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Image.asset(
                              'assets/icons/value.png',
                              width: 16.w,
                              height: 16.w,
                              fit: BoxFit.contain,
                            ),
                            SizedBox(width: 5.w),
                            Text(
                              '$gemsRequired',
                              style: GoogleFonts.plusJakartaSans(
                                color: Colors.white,
                                fontSize: 13.5.sp,
                                fontWeight: FontWeight.w900,
                                height: 1.0,
                              ),
                            ),
                            SizedBox(width: 4.w),
                            Text(
                              'Fee',
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFFFFD000),
                                fontSize: 11.5.sp,
                                fontWeight: FontWeight.w800,
                                height: 1.0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Bottom Full-Width Maroon Action Button with Glowing Golden Border
              Padding(
                padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 16.h),
                child: (isButtonLoading.value ||
                        hasPendingStep1 ||
                        (!isOfferLocked &&
                            (effectiveEligible || isEffectiveUnlocked)))
                    ? GestureDetector(
                        onTap: handleTap,
                        child: Container(
                          height: 54.h,
                          width: double.infinity,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFF650D12),
                            borderRadius: BorderRadius.circular(27.r),
                            border: Border.all(
                              color: const Color(0xFFFFD000),
                              width: 2.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFFB800).withValues(alpha: 0.45),
                                blurRadius: 12,
                                spreadRadius: 0.5,
                                offset: const Offset(0, 3),
                              ),
                              BoxShadow(
                                color: const Color(0xFF650D12).withValues(alpha: 0.25),
                                blurRadius: 10,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: isButtonLoading.value
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: 16.sp,
                                      height: 16.sp,
                                      child: const CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Color(0xFFFFD000),
                                      ),
                                    ),
                                    SizedBox(width: 9.w),
                                    Text(
                                      buttonLoadingText.value,
                                      style: GoogleFonts.plusJakartaSans(
                                        color: Colors.white,
                                        fontSize: 14.sp,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                )
                              : Row(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      !isEffectiveUnlocked
                                          ? Icons.lock_outline_rounded
                                          : (!installTask
                                              ? Icons.play_circle_filled_rounded
                                              : Icons.play_arrow_rounded),
                                      color: const Color(0xFFFFD000),
                                      size: 20.sp,
                                    ),
                                    SizedBox(width: 8.w),
                                    Text(
                                      !isEffectiveUnlocked
                                          ? 'Unlock Offer'
                                          : (!installTask
                                              ? 'Watch Ad'
                                              : 'Complete Now'),
                                      style: GoogleFonts.plusJakartaSans(
                                        color: Colors.white,
                                        fontSize: 15.5.sp,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                    SizedBox(width: 7.w),
                                    const _AnimatedButtonArrow(),
                                  ],
                                ),
                        ),
                      )
                    : Container(
                        height: 54.h,
                        width: double.infinity,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFDF7),
                          borderRadius: BorderRadius.circular(27.r),
                          border: Border.all(
                            color: const Color(0xFFFFD000).withValues(alpha: 0.5),
                            width: 1.4,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              isDailyLimitReached
                                  ? Icons.calendar_today_rounded
                                  : Icons.timer_outlined,
                              color: const Color(0xFF650D12),
                              size: 17.sp,
                            ),
                            SizedBox(width: 7.w),
                            Text(
                              formatDuration(remainingTime.value),
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF650D12),
                                fontSize: 14.sp,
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
      ),
    );
  }
}

class _AnimatedButtonArrow extends HookWidget {
  const _AnimatedButtonArrow();

  @override
  Widget build(BuildContext context) {
    final controller = useAnimationController(
      duration: const Duration(milliseconds: 650),
    );

    useEffect(() {
      controller.repeat(reverse: true);
      return null;
    }, [controller]);

    final slideAnimation = useAnimation(
      Tween<double>(begin: 0.0, end: 3.5.w).animate(
        CurvedAnimation(
          parent: controller,
          curve: Curves.easeInOut,
        ),
      ),
    );

    return Transform.translate(
      offset: Offset(slideAnimation, 0),
      child: Icon(
        Icons.arrow_forward_rounded,
        color: Colors.white,
        size: 13.sp,
      ),
    );
  }
}
