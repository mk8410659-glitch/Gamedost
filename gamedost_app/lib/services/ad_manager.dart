import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:topon_ad_plugin/topon_ad_plugin.dart';

import '../utils/constant/constant.dart';
import 'analytics_service.dart';
import 'local_storage.dart';

class AdManager {
  static final AdManager _instance = AdManager._internal();
  factory AdManager() => _instance;
  AdManager._internal();

  bool _isSdkInitialized = false;
  String _initializedAppId = '';
  String _initializedAppKey = '';

  Completer<void>? _splashCompleter;
  Timer? _splashTimeoutTimer;
  final Random _random = Random();

  int _pickRandomClickTarget(List<int> options) {
    if (options.isEmpty) return 3;
    return options[_random.nextInt(options.length)];
  }

  /// Ensures a valid target click threshold is assigned and persisted across restarts.
  int syncButtonClickAdTarget() {
    final options = AdKeys.buttonClickAdOptions;
    final currentConfig = AdKeys.buttonClickAdCountRaw;
    final savedConfig = LocalStorage.getButtonClickAdConfig();
    int savedTarget = LocalStorage.getButtonClickAdTarget();

    if (savedConfig != currentConfig || savedTarget <= 0 || !options.contains(savedTarget)) {
      savedTarget = _pickRandomClickTarget(options);
      LocalStorage.setButtonClickAdConfig(currentConfig);
      LocalStorage.setButtonClickAdTarget(savedTarget);
    }
    return savedTarget;
  }

  Future<void> handleButtonClickAd({
    required bool isButtonEnabled,
    required VoidCallback onProceed,
    BuildContext? context,
  }) async {
    if (!AdKeys.isAdsEnabled || !isButtonEnabled) {
      onProceed();
      return;
    }

    final target = syncButtonClickAdTarget();
    final nextCount = LocalStorage.getButtonClickAdCount() + 1;
    LocalStorage.setButtonClickAdCount(nextCount);

    if (nextCount >= target) {
      LocalStorage.setButtonClickAdCount(0);
      final newTarget = _pickRandomClickTarget(AdKeys.buttonClickAdOptions);
      LocalStorage.setButtonClickAdTarget(newTarget);

      BuildContext? dialogContext;
      bool isDialogDismissed = false;
      void dismissLoadingDialog() {
        if (!isDialogDismissed && dialogContext != null) {
          isDialogDismissed = true;
          try {
            if (Navigator.of(dialogContext!).canPop()) {
              Navigator.of(dialogContext!).pop();
            }
          } catch (_) {}
        }
      }

      if (context != null && context.mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          useRootNavigator: true,
          builder: (ctx) {
            dialogContext = ctx;
            return PopScope(
              canPop: false,
              child: Center(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 40),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF262426)),
                        ),
                      ),
                      SizedBox(width: 18),
                      Text(
                        'Loading ad...',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E293B),
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      }

      if (AdKeys.buttonClickAdType == 'rewarded' && context != null && context.mounted) {
        await showRewardedAd(
          context: context,
          onReward: () async {},
          onAdShown: dismissLoadingDialog,
          onAdClosed: (_) {
            dismissLoadingDialog();
            onProceed();
          },
          onAdFailed: () {
            dismissLoadingDialog();
            onProceed();
          },
        );
      } else {
        await showInterstitialAd(
          onAdShown: dismissLoadingDialog,
          onAdFailed: dismissLoadingDialog,
          onClosed: () {
            dismissLoadingDialog();
            onProceed();
          },
        );
      }
    } else {
      onProceed();
    }
  }

  bool _isRewardedLoaded = false;
  bool _isInterstitialLoaded = false;
  ToponNativeAdInfo? _cachedNativeAd;
  final ValueNotifier<ToponNativeAdInfo?> nativeAdNotifier = ValueNotifier<ToponNativeAdInfo?>(null);

  Future<bool>? _rewardedLoadFuture;
  Future<bool>? _interstitialLoadFuture;

  VoidCallback? _onRewardEarned;
  VoidCallback? _onRewardedAdClosed;
  VoidCallback? _onInterstitialClosed;
  Future<void> Function()? _onRewardAdClicked;

  bool get isRewardedLoaded => _isRewardedLoaded;
  bool get isInterstitialLoaded => _isInterstitialLoaded;
  ToponNativeAdInfo? get cachedNativeAd => _cachedNativeAd;

  /* ---------------- INIT ---------------- */

  Future<bool> initSdk() async {
    if (_isSdkInitialized &&
        _initializedAppId == AdKeys.appId &&
        _initializedAppKey == AdKeys.appKey) {
      return true;
    }

    final result = await ToponAdPlugin.initializeSdk(
      appId: AdKeys.appId,
      appKey: AdKeys.appKey,
    );

    if (result) {
      _isSdkInitialized = true;
      _initializedAppId = AdKeys.appId;
      _initializedAppKey = AdKeys.appKey;
      ToponAdPlugin.setUpListeners();
      ToponAdPlugin.onEvent = _handleAdEvents;
    }

    return result;
  }

  Future<bool> reinitIfNeeded() async {
    if (!_isSdkInitialized ||
        _initializedAppId != AdKeys.appId ||
        _initializedAppKey != AdKeys.appKey) {
      return initSdk();
    }
    return true;
  }

  /// Loads and shows Splash Ad if enabled, then completes when dismissed, failed, or timed out.
  Future<void> showSplashAdAndWait({Duration loadTimeout = const Duration(seconds: 6)}) async {
    if (!AdKeys.isAdsEnabled ||
        !AdKeys.isSplashAdEnabled ||
        AdKeys.splashKey.trim().isEmpty) {
      return;
    }

    await reinitIfNeeded();

    if (_splashCompleter != null && !_splashCompleter!.isCompleted) {
      return _splashCompleter!.future;
    }

    _splashCompleter = Completer<void>();
    _splashTimeoutTimer?.cancel();
    _splashTimeoutTimer = Timer(loadTimeout, _completeSplashAd);

    try {
      final started = await ToponAdPlugin.loadSplashAd(
        placementId: AdKeys.splashKey.trim(),
      );
      if (!started) {
        _completeSplashAd();
      }
    } catch (_) {
      _completeSplashAd();
    }

    return _splashCompleter!.future;
  }

  void _completeSplashAd() {
    _splashTimeoutTimer?.cancel();
    _splashTimeoutTimer = null;
    if (_splashCompleter != null && !_splashCompleter!.isCompleted) {
      _splashCompleter!.complete();
    }
  }

  /* ---------------- SMART PRELOAD ---------------- */

  /// Preload rewarded video ad safely in background.
  Future<bool> preloadRewarded() async {
    if (!AdKeys.isAdsEnabled || AdKeys.rewardedKey.trim().isEmpty) {
      _isRewardedLoaded = false;
      return false;
    }
    if (_isRewardedLoaded) return true;
    if (_rewardedLoadFuture != null) return _rewardedLoadFuture!;

    _rewardedLoadFuture = _loadRewarded();
    try {
      final res = await _rewardedLoadFuture!;
      return res;
    } catch (_) {
      return false;
    } finally {
      _rewardedLoadFuture = null;
    }
  }

  /// Preload interstitial ad safely in background.
  Future<bool> preloadInterstitial() async {
    if (!AdKeys.isAdsEnabled || AdKeys.interstitialKey.trim().isEmpty) {
      _isInterstitialLoaded = false;
      return false;
    }
    if (_isInterstitialLoaded) return true;
    if (_interstitialLoadFuture != null) return _interstitialLoadFuture!;

    _interstitialLoadFuture = _loadInterstitial();
    try {
      final res = await _interstitialLoadFuture!;
      return res;
    } catch (_) {
      return false;
    } finally {
      _interstitialLoadFuture = null;
    }
  }

  Future<bool> _loadRewarded() async {
    if (AdKeys.rewardedKey.trim().isEmpty) {
      _isRewardedLoaded = false;
      return false;
    }
    try {
      _isRewardedLoaded = await ToponAdPlugin.loadRewardedAd(
        placementId: AdKeys.rewardedKey,
      );
    } catch (e) {
      _isRewardedLoaded = false;
    }
    return _isRewardedLoaded;
  }

  Future<bool> _loadInterstitial() async {
    if (AdKeys.interstitialKey.trim().isEmpty) {
      _isInterstitialLoaded = false;
      return false;
    }
    try {
      _isInterstitialLoaded = await ToponAdPlugin.loadInterstitialAd(
        placementId: AdKeys.interstitialKey,
      );
    } catch (e) {
      _isInterstitialLoaded = false;
    }
    return _isInterstitialLoaded;
  }

  /* ---------------- NATIVE AD ---------------- */

  Future<ToponNativeAdInfo?>? _nativeLoadFuture;

  /// Loads native ad from TopOn SDK
  Future<ToponNativeAdInfo?> loadNativeAd() async {
    if (!AdKeys.isAdsEnabled || !AdKeys.isHomeNativeEnabled || AdKeys.nativeKey.trim().isEmpty) {
      return null;
    }
    if (_cachedNativeAd != null) {
      return _cachedNativeAd;
    }
    if (_nativeLoadFuture != null) {
      return await _nativeLoadFuture;
    }
    _nativeLoadFuture = _performLoadNativeAd();
    try {
      final res = await _nativeLoadFuture;
      return res;
    } finally {
      _nativeLoadFuture = null;
    }
  }

  Future<ToponNativeAdInfo?> _performLoadNativeAd() async {
    try {
      final bool loaded = await ToponAdPlugin.loadNativeAd(
        placementId: AdKeys.nativeKey,
      );
      if (loaded) {
        final info = await ToponAdPlugin.getNativeAdInfo();
        if (info != null) {
          _cachedNativeAd = info;
          nativeAdNotifier.value = info;
          return info;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Triggers click on TopOn native ad
  Future<bool> clickNativeAd() async {
    try {
      return await ToponAdPlugin.clickNativeAd();
    } catch (_) {
      return false;
    }
  }

  /* ---------------- SHOW REWARDED ---------------- */

  Future<void> showRewardedAd({
    required BuildContext context,
    required Future<void> Function() onReward,
    Future<void> Function()? onAdClicked,
    Function(bool)? onAdClosed,
    VoidCallback? onAdShown,
    VoidCallback? onAdFailed,
    bool showLoading = false,
    String loadingTitle = 'Loading ad...',
  }) async {
    BuildContext? dialogContext;
    bool isDialogDismissed = false;

    void dismissLoadingDialog() {
      if (!isDialogDismissed && dialogContext != null) {
        isDialogDismissed = true;
        try {
          if (Navigator.of(dialogContext!).canPop()) {
            Navigator.of(dialogContext!).pop();
          }
        } catch (_) {}
      }
    }

    if (showLoading && context.mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        useRootNavigator: true,
        builder: (ctx) {
          dialogContext = ctx;
          return PopScope(
            canPop: false,
            child: Center(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 40),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF262426)),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Flexible(
                      child: Text(
                        loadingTitle,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E293B),
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
      await Future.delayed(const Duration(milliseconds: 250));
    }

    if (!AdKeys.isAdsEnabled || AdKeys.rewardedKey.trim().isEmpty) {
      dismissLoadingDialog();
      if (onAdFailed != null) {
        onAdFailed();
      }
      return;
    }

    // If an existing preload is running in background, await it
    if (_rewardedLoadFuture != null) {
      try {
        await _rewardedLoadFuture;
      } catch (_) {}
    }

    // If not loaded yet, initiate preload
    if (!_isRewardedLoaded) {
      await preloadRewarded();
    }

    // Wait briefly for TopOn callback if ad is still buffering (up to 3 seconds)
    if (!_isRewardedLoaded) {
      int retries = 0;
      while (!_isRewardedLoaded && retries < 12) {
        await Future.delayed(const Duration(milliseconds: 250));
        retries++;
      }
    }

    if (!_isRewardedLoaded) {
      dismissLoadingDialog();
      if (!context.mounted) return;
      if (onAdFailed != null) {
        onAdFailed();
      }
      return;
    }

    final completer = Completer<void>();
    bool hasEarnedReward = false;

    /// Reward callback
    _onRewardEarned = () async {
      hasEarnedReward = true;
      AnalyticsService.logAdRewardEarned(
        adFormat: 'rewarded_video',
        provider: 'topon',
      );
      await onReward();
    };

    /// Close callback
    _onRewardedAdClosed = () async {
      _isRewardedLoaded = false;
      if (onAdClosed != null) {
        onAdClosed(hasEarnedReward);
      }
      if (!completer.isCompleted) {
        completer.complete();
      }
    };

    /// Click callback
    _onRewardAdClicked = onAdClicked;

    dismissLoadingDialog();

    bool result = await ToponAdPlugin.showRewardedAd();

    // Cached ad was stale (flag true but SDK not ready) -> send fresh load request & retry once
    if (!result) {
      _isRewardedLoaded = false;
      final reloaded = await preloadRewarded();
      if (reloaded && _isRewardedLoaded) {
        result = await ToponAdPlugin.showRewardedAd();
      }
    }

    if (result) {
      if (onAdShown != null) {
        onAdShown();
      }
    } else {
      _isRewardedLoaded = false;
      if (onAdFailed != null) {
        onAdFailed();
      }
      if (!completer.isCompleted) {
        completer.complete();
      }
    }

    return completer.future;
  }

  /* ---------------- SHOW INTERSTITIAL ---------------- */

  Future<void> showInterstitialAd({
    required VoidCallback onClosed,
    VoidCallback? onAdShown,
    VoidCallback? onAdFailed,
  }) async {
    if (!AdKeys.isAdsEnabled || AdKeys.interstitialKey.trim().isEmpty) {
      onClosed.call();
      return;
    }

    if (!_isInterstitialLoaded) {
      await _loadInterstitial();
    }

    if (!_isInterstitialLoaded) {
      if (onAdFailed != null) {
        onAdFailed();
      }
      // Fallback: call completion directly when ad is unavailable
      onClosed.call();
      return;
    }

    final completer = Completer<void>();

    _onInterstitialClosed = () async {
      _isInterstitialLoaded = false;
      onClosed.call();

      if (!completer.isCompleted) {
        completer.complete();
      }
    };

    final result = await ToponAdPlugin.showInterstitialAd();

    if (result) {
      if (onAdShown != null) {
        onAdShown();
      }
    } else {
      _isInterstitialLoaded = false;
      if (onAdFailed != null) {
        onAdFailed();
      }
      if (!completer.isCompleted) {
        completer.complete();
      }
    }

    return completer.future;
  }

  static DateTime? _lastFullscreenAdTime;

  static int get cooldownRemainingSeconds {
    if (_lastFullscreenAdTime == null) return 0;
    final elapsed = DateTime.now().difference(_lastFullscreenAdTime!).inSeconds;
    final remaining = AdKeys.adCooldownSeconds - elapsed;
    return remaining > 0 ? remaining : 0;
  }

  static bool get isFullscreenAdCoolingDown => cooldownRemainingSeconds > 0;

  static void markFullscreenAdShown() {
    _lastFullscreenAdTime = DateTime.now();
  }

  /// Displays the configured fullscreen placement ('interstitial' or 'rewarded')
  /// with safety cooldown checks and a smooth "Showing ad..." loading spinner overlay.
  /// If placement is 'none', disabled, or on cooldown, immediately invokes onComplete().
  Future<void> showActionPlacementAd({
    required BuildContext context,
    required String placement,
    required FutureOr<void> Function() onComplete,
    String loadingTitle = 'Showing ad...',
  }) async {
    final cleanPlacement = placement.trim().toLowerCase();

    // 1. If ads disabled globally or action set to 'none'
    if (!AdKeys.isAdsEnabled || cleanPlacement == 'none' || cleanPlacement.isEmpty) {
      await onComplete();
      return;
    }

    // 2. Check safety cooldown between fullscreen ads
    if (isFullscreenAdCoolingDown) {
      await onComplete();
      return;
    }

    if (cleanPlacement != 'interstitial' && cleanPlacement != 'rewarded') {
      await onComplete();
      return;
    }

    if (!context.mounted) {
      await onComplete();
      return;
    }

    // 3. Show smooth loading overlay dialog
    BuildContext? dialogContext;
    bool isDialogDismissed = false;

    void dismissLoadingDialog() {
      if (!isDialogDismissed && dialogContext != null) {
        isDialogDismissed = true;
        try {
          if (Navigator.of(dialogContext!).canPop()) {
            Navigator.of(dialogContext!).pop();
          }
        } catch (_) {}
      }
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (ctx) {
        dialogContext = ctx;
        return PopScope(
          canPop: false,
          child: Center(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 40),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.15),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF262426)),
                    ),
                  ),
                  const SizedBox(width: 18),
                  Flexible(
                    child: Text(
                      loadingTitle,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E293B),
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    // Give dialog time to mount
    await Future.delayed(const Duration(milliseconds: 300));

    try {
      if (cleanPlacement == 'interstitial') {
        if (!_isInterstitialLoaded) {
          await preloadInterstitial().timeout(
            const Duration(seconds: 4),
            onTimeout: () => false,
          );
        }

        dismissLoadingDialog();

        if (_isInterstitialLoaded) {
          await showInterstitialAd(
            onClosed: () {
              markFullscreenAdShown();
            },
            onAdFailed: () {},
          );
        }
      } else if (cleanPlacement == 'rewarded') {
        if (!_isRewardedLoaded) {
          await preloadRewarded().timeout(
            const Duration(seconds: 4),
            onTimeout: () => false,
          );
        }

        dismissLoadingDialog();

        if (_isRewardedLoaded && context.mounted) {
          await showRewardedAd(
            context: context,
            onReward: () async {
              markFullscreenAdShown();
            },
            onAdClicked: () async {},
            onAdClosed: (_) {
              markFullscreenAdShown();
            },
          );
        }
      }
    } catch (_) {
    } finally {
      dismissLoadingDialog();
      await onComplete();
    }
  }

  /* ---------------- EVENT HANDLER ---------------- */

  void _handleAdEvents(String method, dynamic arguments) {
    switch (method) {
      //! ===== REWARDED =====

      case 'onRewardedVideoAdLoaded':
        _isRewardedLoaded = true;
        break;

      case 'onRewardedVideoAdFailed':
        _isRewardedLoaded = false;
        break;

      case 'onReward':
        _onRewardEarned?.call();
        _onRewardEarned = null;
        break;

      case 'onRewardedVideoAdClosed':
        _onRewardedAdClosed?.call();
        _onRewardedAdClosed = null;
        break;

      /// User clicked ad
      case 'onRewardedVideoAdPlayClicked':
        _onRewardAdClicked?.call().catchError((_) {});
        break;

      //! ===== INTERSTITIAL =====

      case 'onInterstitialAdLoaded':
        _isInterstitialLoaded = true;
        break;

      case 'onInterstitialAdLoadFail':
        _isInterstitialLoaded = false;
        break;

      case 'onInterstitialAdClose':
        _onInterstitialClosed?.call();
        _onInterstitialClosed = null;
        break;

      //! ===== NATIVE AD =====
      case 'onNativeAdLoaded':
        ToponAdPlugin.getNativeAdInfo().then((info) {
          if (info != null) {
            _cachedNativeAd = info;
            nativeAdNotifier.value = info;
          }
        }).catchError((_) {});
        break;

      case 'onNativeAdLoadFail':
        break;

      //! ===== SPLASH AD =====
      case 'onSplashAdLoaded':
        break;

      case 'onSplashAdShow':
        _splashTimeoutTimer?.cancel();
        _splashTimeoutTimer = Timer(const Duration(seconds: 30), _completeSplashAd);
        break;

      case 'onSplashAdDismiss':
      case 'onSplashAdError':
        _completeSplashAd();
        break;
    }
  }
}
