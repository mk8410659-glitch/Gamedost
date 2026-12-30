import 'dart:convert';

mixin AppConst {
  static String get serverBaseUrl =>
      utf8.decode(base64.decode('aHR0cHM6Ly9nYW1lZG9zdC56b2RwbGF5Z2FtZXMuY29t'));

  static const String appBaseUrl =
      'https://play.google.com/store/apps/details?id=';

  static const String defaultAppName = 'gamedost';

  static const int maxAccountPerDevice = 1;
  static const int maxStreak = 7;

  // Filled from SplashService.urlConfig at runtime.
  static String whatsappLink = '';
  static String youtubeLink = '';
  static String telegramLink = '';
  static String instagramLink = '';

  // API Key - Set via Firebase Remote Config for security
  // Removed hardcoded key to prevent exposure via APK decompilation
  static String apiKey = '';

  static Map<String, dynamic> get apiHeader => {
        'Content-Type': 'application/json',
        if (apiKey.isNotEmpty) 'x-api-key': apiKey,
      };

  static const String defaultOneSignalAppId = '';
  static String oneSignalAppId = defaultOneSignalAppId;

  static String get fetchDailyTask => '$serverBaseUrl/get-daily-task';
  static String get fetchGames => '$serverBaseUrl/get-games';
  static String get fetchReadTskUrl => '$serverBaseUrl/get-read-earn-url';
  static String get dailyTaskPostback => '$serverBaseUrl/daily-task-postback';
  static String get dailyTaskVerifyOcr => '$serverBaseUrl/daily-task-verify-ocr';
  static String get readTskPostback => '$serverBaseUrl/read-earn-postback';
  static String get superOfferVerify => '$serverBaseUrl/super-offer-verify';
  static String get arrowWaveVerify => '$serverBaseUrl/arrow-wave-verify';
  static String get fetchWatchEarnTasks => '$serverBaseUrl/get-watch-earn-tasks';
  static String get watchEarnPostback => '$serverBaseUrl/watch-earn-postback';
  static String get watchVideoVerifyOcr => '$serverBaseUrl/watch-video-verify-ocr';
  static String get getServerTime => '$serverBaseUrl/getServerTime';
  static String get getAppData => '$serverBaseUrl/get-app-data';
  static String get trackBannerClickApi => '$serverBaseUrl/api/banner/click';
  static String get trackMyUserConfig => '$serverBaseUrl/api/trackmyuser/config';

  static String get submitPromotionRequest =>
      '$serverBaseUrl/submit-promotion-request';
  static String get getPromotionRequests =>
      '$serverBaseUrl/get-promotion-requests';
  static String get submitSupportRequest =>
      '$serverBaseUrl/submit-support-request';
  static String get getSupportRequests =>
      '$serverBaseUrl/get-support-requests';
  static String get getRewardHistory =>
      '$serverBaseUrl/api/get-reward-history';
  static String get getDailyTaskHistory =>
      '$serverBaseUrl/api/get-daily-task-history';
  static String get getPayoutHistory =>
      '$serverBaseUrl/api/get-payout-history';
  static String get getWalletMethods =>
      '$serverBaseUrl/api/get-wallet-methods';
  static String get streakRewardApi => '$serverBaseUrl/api/reward/streak';
  static String get promoCodeRewardApi => '$serverBaseUrl/api/reward/promo-code';
  static String get promoCodeDoubleRewardApi => '$serverBaseUrl/api/promo-code/double-reward';
  static String get claimInstalledPromoCodeApi => '$serverBaseUrl/api/promo-code/claim-installed';
  static String get requestPayoutApi => '$serverBaseUrl/api/payout/request';
  static String get userSyncApi => '$serverBaseUrl/api/user-sync';
  static String get saveUserDetailsApi => '$serverBaseUrl/api/save-user-details';
  static String get joinGiveawayApi => '$serverBaseUrl/api/giveaways/join';
  static String get claimGiveawayRewardApi => '$serverBaseUrl/api/giveaway/claim-reward';
  static String get claimGemsApi => '$serverBaseUrl/api/reward/gems';
  static String get claimSuperOfferApi => '$serverBaseUrl/api/reward/super-offer';
  static String get followRewardApi => '$serverBaseUrl/api/reward/follow';
  static String get completeBattleInstallTaskApi => '$serverBaseUrl/api/complete-battle-install-task';
  static String get applyReferralApi => '$serverBaseUrl/api/referral/apply';
  static String get dailyChallengeStatusApi => '$serverBaseUrl/api/daily-challenge/status';
  static String get claimDailyChallengeRewardApi => '$serverBaseUrl/api/daily-challenge/claim';
  static String get logSuperOfferActivityApi => '$serverBaseUrl/api/super-offer/log-activity';
  static String get submitSuperOfferScreenshotApi => '$serverBaseUrl/api/super-offer/submit-screenshot';
  static String get getSuperOfferProofStatusApi => '$serverBaseUrl/api/super-offer/proof-status';
  static String get getUserPendingOffersApi => '$serverBaseUrl/api/super-offer/user-pending-offers';
  static String get deductSuperOfferGemsApi => '$serverBaseUrl/api/super-offer/deduct-gems';
  static String get claimSuperOfferUsageStepApi => '$serverBaseUrl/api/super-offer/claim-usage-step';
  static String get skipSuperOfferUsageStepApi => '$serverBaseUrl/api/super-offer/skip-usage-step';
  static String get removeSuperOfferApi => '$serverBaseUrl/api/super-offer/remove-offer';
}

mixin AdKeys {
  static const String defaultAppId = 'h6b3379bc6a0ab';
  static const String defaultAppKey = 'a00396525994c0fda39578e258f52c26f';

  static String appId = defaultAppId;
  static String appKey = defaultAppKey;

  // Configured dynamically from Admin Panel > Ads Config
  static String splashKey = '';
  static bool isSplashAdEnabled = false;
  static String interstitialKey = '';
  static String rewardedKey = '';
  static String nativeKey = '';
  static String bannerKey = '';
  static bool isAdsEnabled = true;

  // Rate Limiting & Cooldowns
  static int adCooldownSeconds = 60;
  static int nativeAdRefreshCount = 4;

  // Native Ad Screen Toggles (all default OFF)
  static bool isHomeNativeEnabled = false;
  static bool isWalletNativeEnabled = false;
  static bool isOfferwallNativeEnabled = false;
  static bool isPlayGamesNativeEnabled = false;
  static bool isHistoryNativeEnabled = false;
  static bool isBattleArenaNativeEnabled = false;
  static bool isSuperOfferNativeEnabled = false;
  static bool isDailyChallengeNativeEnabled = false;
  static bool isWatchVideoNativeEnabled = false;

  // Fullscreen Action Placements ("none", "interstitial", "rewarded")
  static String redeemAdPlacement = 'none';
  static String promoCodeAdPlacement = 'none';
  static bool promoCode2xEnabled = false;
  static String playGamesAdPlacement = 'none';
  static String readEarnAdPlacement = 'none';
  static String watchEarnAdPlacement = 'none';

  // Button / Card Click Counter Ads (all default OFF)
  static String buttonClickAdCountRaw = '3';
  static List<int> get buttonClickAdOptions {
    final parsed = buttonClickAdCountRaw
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .where((n) => n != null && n >= 1)
        .cast<int>()
        .toList();
    return parsed.isNotEmpty ? parsed : [3];
  }
  static String buttonClickAdType = 'interstitial';
  static bool isSuperOfferCardClickAdEnabled = false;
  static bool isArrowWaveCardClickAdEnabled = false;
  static bool isDailyTaskCardClickAdEnabled = false;
  static bool isPromoCodeCardClickAdEnabled = false;
  static bool isGiveawayCardClickAdEnabled = false;
  static bool isBattlePandaCardClickAdEnabled = false;
  static bool isPlayGamesCardClickAdEnabled = false;
  static bool isWatchVideoCardClickAdEnabled = false;
  static bool isReadArticleCardClickAdEnabled = false;
  static bool isWalletCardClickAdEnabled = false;
  static bool isArrowWavePlayBtnClickAdEnabled = false;

  static void updateFromConfig({
    String? topOnAppId,
    String? topOnAppKey,
    String? splash,
    bool? splashEnabled,
    String? interstitial,
    String? rewarded,
    String? native,
    String? banner,
    bool? enabled,
    int? adCooldown,
    int? nativeRefreshCount,
    bool? homeNative,
    bool? walletNative,
    bool? offerwallNative,
    bool? playGamesNative,
    bool? historyNative,
    bool? battleArenaNative,
    bool? superOfferNative,
    bool? dailyChallengeNative,
    bool? watchVideoNative,
    String? redeemPlacement,
    String? promoCodePlacement,
    bool? promoCode2x,
    String? playGamesPlacement,
    String? readEarnPlacement,
    String? watchEarnPlacement,
    String? clickAdCount,
    String? clickAdType,
    bool? superOfferCardClickAd,
    bool? arrowWaveCardClickAd,
    bool? dailyTaskCardClickAd,
    bool? promoCodeCardClickAd,
    bool? giveawayCardClickAd,
    bool? battlePandaCardClickAd,
    bool? playGamesCardClickAd,
    bool? watchVideoCardClickAd,
    bool? readArticleCardClickAd,
    bool? walletCardClickAd,
    bool? arrowWavePlayBtnClickAd,
  }) {
    final cleanAppId = (topOnAppId ?? '').trim();
    final cleanAppKey = (topOnAppKey ?? '').trim();
    appId = cleanAppId.isNotEmpty ? cleanAppId : defaultAppId;
    appKey = cleanAppKey.isNotEmpty ? cleanAppKey : defaultAppKey;
    splashKey = (splash ?? '').trim();
    if (splashEnabled != null) isSplashAdEnabled = splashEnabled;
    interstitialKey = (interstitial ?? '').trim();
    rewardedKey = (rewarded ?? '').trim();
    nativeKey = (native ?? '').trim();
    bannerKey = (banner ?? '').trim();
    if (enabled != null) isAdsEnabled = enabled;
    if (adCooldown != null && adCooldown >= 0) adCooldownSeconds = adCooldown;
    if (nativeRefreshCount != null && nativeRefreshCount >= 1) nativeAdRefreshCount = nativeRefreshCount;

    if (homeNative != null) isHomeNativeEnabled = homeNative;
    if (walletNative != null) isWalletNativeEnabled = walletNative;
    if (offerwallNative != null) isOfferwallNativeEnabled = offerwallNative;
    if (playGamesNative != null) isPlayGamesNativeEnabled = playGamesNative;
    if (historyNative != null) isHistoryNativeEnabled = historyNative;
    if (battleArenaNative != null) isBattleArenaNativeEnabled = battleArenaNative;
    if (superOfferNative != null) isSuperOfferNativeEnabled = superOfferNative;
    if (dailyChallengeNative != null) isDailyChallengeNativeEnabled = dailyChallengeNative;
    if (watchVideoNative != null) isWatchVideoNativeEnabled = watchVideoNative;

    if (redeemPlacement != null) redeemAdPlacement = redeemPlacement.trim().toLowerCase();
    if (promoCodePlacement != null) {
      promoCodeAdPlacement = promoCodePlacement.trim().toLowerCase();
      if (promoCodeAdPlacement == '2x') {
        promoCode2xEnabled = true;
      }
    }
    if (promoCode2x != null) promoCode2xEnabled = promoCode2x;
    if (playGamesPlacement != null) playGamesAdPlacement = playGamesPlacement.trim().toLowerCase();
    if (readEarnPlacement != null) readEarnAdPlacement = readEarnPlacement.trim().toLowerCase();
    if (watchEarnPlacement != null) watchEarnAdPlacement = watchEarnPlacement.trim().toLowerCase();

    if (clickAdCount != null && clickAdCount.trim().isNotEmpty) buttonClickAdCountRaw = clickAdCount.trim();
    if (clickAdType != null) buttonClickAdType = clickAdType.trim().toLowerCase();
    if (superOfferCardClickAd != null) isSuperOfferCardClickAdEnabled = superOfferCardClickAd;
    if (arrowWaveCardClickAd != null) isArrowWaveCardClickAdEnabled = arrowWaveCardClickAd;
    if (dailyTaskCardClickAd != null) isDailyTaskCardClickAdEnabled = dailyTaskCardClickAd;
    if (promoCodeCardClickAd != null) isPromoCodeCardClickAdEnabled = promoCodeCardClickAd;
    if (giveawayCardClickAd != null) isGiveawayCardClickAdEnabled = giveawayCardClickAd;
    if (battlePandaCardClickAd != null) isBattlePandaCardClickAdEnabled = battlePandaCardClickAd;
    if (playGamesCardClickAd != null) isPlayGamesCardClickAdEnabled = playGamesCardClickAd;
    if (watchVideoCardClickAd != null) isWatchVideoCardClickAdEnabled = watchVideoCardClickAd;
    if (readArticleCardClickAd != null) isReadArticleCardClickAdEnabled = readArticleCardClickAd;
    if (walletCardClickAd != null) isWalletCardClickAdEnabled = walletCardClickAd;
    if (arrowWavePlayBtnClickAd != null) isArrowWavePlayBtnClickAdEnabled = arrowWavePlayBtnClickAd;
  }
}

enum SocialMedia { whatsapp, youtube, telegram, instagram }

extension SocialMediaLink on SocialMedia {
  String get link {
    switch (this) {
      case SocialMedia.whatsapp:
        return AppConst.whatsappLink;
      case SocialMedia.youtube:
        return AppConst.youtubeLink;
      case SocialMedia.telegram:
        return AppConst.telegramLink;
      case SocialMedia.instagram:
        return AppConst.instagramLink;
    }
  }

  String get title {
    switch (this) {
      case SocialMedia.whatsapp:
        return 'join-whatsapp';
      case SocialMedia.youtube:
        return 'subscribe-youtube';
      case SocialMedia.telegram:
        return 'join-telegram-group';
      case SocialMedia.instagram:
        return 'follow-instagram';
    }
  }
}
