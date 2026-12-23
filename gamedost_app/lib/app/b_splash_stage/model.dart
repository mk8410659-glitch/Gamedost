import 'package:cloud_firestore/cloud_firestore.dart';

class UpdateConfig {
  final bool updateAvailable;
  final String latestVersion;
  final String message;
  final String updateUrl;

  const UpdateConfig({
    this.updateAvailable = false,
    this.latestVersion = '',
    this.message = '',
    this.updateUrl = '',
  });

  factory UpdateConfig.fromMap(Map<String, dynamic>? map, String buildNumber) {
    final data = map ?? {};

    final int currentBuild =
        int.tryParse(data['currentBuildNumber']?.toString() ?? '1') ?? 1;

    final bool updateAvailable = int.parse(buildNumber) < currentBuild;

    return UpdateConfig(
      updateAvailable: updateAvailable,
      latestVersion: data['currentVersion'] ?? '',
      message: data['message'] ?? '',
      updateUrl: (data['updateUrl'] ?? '').toString().trim(),
    );
  }
}

class MaintenanceConfig {
  final bool enabled;
  final Timestamp completedAt;
  final List<String> excludedUserIds;

  MaintenanceConfig({
    this.enabled = false,
    Timestamp? completedAt,
    this.excludedUserIds = const [],
  }) : completedAt = completedAt ?? Timestamp.fromDate(DateTime.now());

  bool isExcluded(String? userId) {
    if (userId == null || userId.trim().isEmpty || excludedUserIds.isEmpty) return false;
    final normalized = userId.trim().toLowerCase();
    return excludedUserIds.any((id) => id.trim().toLowerCase() == normalized);
  }

  factory MaintenanceConfig.fromMap(Map<String, dynamic>? map) {
    final data = map ?? {};
    Timestamp? parsedTimestamp;
    
    final rawVal = data['completedAt'];
    if (rawVal != null) {
      if (rawVal is Timestamp) {
        parsedTimestamp = rawVal;
      } else if (rawVal is String) {
        final parsedDt = DateTime.tryParse(rawVal);
        if (parsedDt != null) {
          parsedTimestamp = Timestamp.fromDate(parsedDt);
        }
      } else if (rawVal is int) {
        parsedTimestamp = Timestamp.fromMillisecondsSinceEpoch(rawVal);
      }
    }

    List<String> parsedExcluded = [];
    final rawExcluded = data['excludedUserIds'];
    if (rawExcluded is List) {
      parsedExcluded = rawExcluded
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    } else if (rawExcluded is String && rawExcluded.trim().isNotEmpty) {
      parsedExcluded = rawExcluded
          .split(RegExp(r'[\n,]'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    return MaintenanceConfig(
      enabled: data['enabled'] ?? false,
      completedAt: parsedTimestamp,
      excludedUserIds: parsedExcluded,
    );
  }
}


class SpinConfig {
  final int dailyMax;
  final List<int> items;
  final bool rewardedAds;

  SpinConfig({
    this.dailyMax = 0,
    this.items = const [],
    this.rewardedAds = false,
  });

  factory SpinConfig.fromMap(Map<String, dynamic>? map) {
    final data = map ?? {};

    return SpinConfig(
      dailyMax: data['dailyMax'] ?? 0,
      items: List<int>.from(data['items'] ?? []),
      rewardedAds: data['rewardedAds'] ?? false,
    );
  }
}

// streak config - coins,
class StreakConfig {
  final int coins;
  final bool rewardedAds;

  StreakConfig({this.coins = 0, this.rewardedAds = false});

  factory StreakConfig.fromMap(Map<String, dynamic>? map) {
    final data = map ?? {};

    return StreakConfig(
      coins: data['coins'] ?? 0,
      rewardedAds: data['rewardedAds'] ?? false,
    );
  }
}

class ServerTime {
  final int leaderboardTimeLeft;
  final int serverTime;

  ServerTime({required this.leaderboardTimeLeft, required this.serverTime});

  factory ServerTime.fromMap(Map<String, dynamic>? map) {
    final data = map ?? {};

    return ServerTime(
      leaderboardTimeLeft: data['leaderboardTimeLeft'] ?? 0,
      serverTime: data['serverTime'] ?? 0,
    );
  }
}

class UrlConfig {
  final String privacyPolicy;
  final String termsOfService;
  final String supportMail;
  final String whatsappLink;
  final String youtubeLink;
  final String telegramLink;
  final String instagramLink;
  final String dailyTaskTutorial;
  final String playGamesTutorial;
  final String giveawayTutorial;
  final String taskTutorial;
  final String surveyTutorial;
  final String readEarnTutorial;
  final String watchEarnTutorial;

  UrlConfig({
    this.privacyPolicy = '',
    this.termsOfService = '',
    this.supportMail = '',
    this.whatsappLink = '',
    this.youtubeLink = '',
    this.telegramLink = '',
    this.instagramLink = '',
    this.dailyTaskTutorial = '',
    this.giveawayTutorial = '',
    this.playGamesTutorial = '',
    this.readEarnTutorial = '',
    this.surveyTutorial = '',
    this.taskTutorial = '',
    this.watchEarnTutorial = '',
  });

  factory UrlConfig.fromMap(Map<String, dynamic>? map) {
    final data = map ?? {};

    return UrlConfig(
      privacyPolicy: data['privacyPolicy'] ?? '',
      termsOfService: data['termsOfService'] ?? '',
      supportMail: (data['supportMail'] ?? '').toString().trim(),
      whatsappLink: data['whatsappLink'] ?? '',
      youtubeLink: data['youtubeLink'] ?? '',
      telegramLink: data['telegramLink'] ?? '',
      instagramLink: data['instagramLink'] ?? '',
      dailyTaskTutorial: data['dailyTaskTutorial'] ?? '',
      playGamesTutorial: data['playGamesTutorial'] ?? '',
      giveawayTutorial: data['giveawayTutorial'] ?? '',
      readEarnTutorial: data['readEarnTutorial'] ?? '',
      surveyTutorial: data['surveyTutorial'] ?? '',
      taskTutorial: data['taskTutorial'] ?? '',
      watchEarnTutorial: data['watchEarnTutorial'] ?? '',
    );
  }
}

class WelcomePopupConfig {
  final bool enabled;
  final String imageUrl;
  final String title;
  final String message;
  final String buttonName;
  final String buttonClickUrl;
  final int cap;

  WelcomePopupConfig({
    this.enabled = false,
    this.imageUrl = '',
    this.title = '',
    this.message = '',
    this.buttonName = '',
    this.buttonClickUrl = '',
    this.cap = 0,
  });

  factory WelcomePopupConfig.fromMap(Map<String, dynamic>? map) {
    final data = map ?? {};
    return WelcomePopupConfig(
      enabled: data['enabled'] ?? false,
      imageUrl: data['imageUrl'] ?? '',
      title: data['title'] ?? '',
      message: data['message'] ?? '',
      buttonName: data['buttonName'] ?? '',
      buttonClickUrl: data['buttonClickUrl'] ?? '',
      cap: data['cap'] ?? 0,
    );
  }
}

class HomeBanner {
  final String imageUrl;
  final String clickUrl;
  final bool enabled;

  const HomeBanner({
    required this.imageUrl,
    required this.clickUrl,
    this.enabled = true,
  });

  factory HomeBanner.fromMap(Map<String, dynamic> map) {
    return HomeBanner(
      imageUrl: (map['imageUrl'] ?? map['image'] ?? map['bannerUrl'] ?? map['banner'])?.toString() ?? '',
      clickUrl: (map['clickUrl'] ?? map['url'] ?? map['linkUrl'] ?? map['link'])?.toString() ?? '',
      enabled: map['enabled'] != false,
    );
  }
}

class ScreenBanner {
  final String imageUrl;
  final String clickUrl;
  final bool enabled;

  const ScreenBanner({
    required this.imageUrl,
    required this.clickUrl,
    this.enabled = true,
  });

  factory ScreenBanner.fromMap(Map<String, dynamic> map) {
    final img = (map['imageUrl'] ?? map['image'] ?? map['bannerUrl'] ?? map['banner'])?.toString().trim() ?? '';
    final link = (map['clickUrl'] ?? map['url'] ?? map['linkUrl'] ?? map['link'])?.toString().trim() ?? '';
    return ScreenBanner(
      imageUrl: img,
      clickUrl: link,
      enabled: map['enabled'] != false,
    );
  }
}

class AdsConfig {
  final String appId;
  final String appKey;
  final String splashKey;
  final bool isSplashAdEnabled;
  final String interstitialKey;
  final String rewardedKey;
  final String nativeKey;
  final String bannerKey;
  final bool enabled;

  // Rate Limiting & Cooldowns
  final int adCooldownSeconds;
  final int nativeAdRefreshCount;

  // Native Ad Screen Toggles
  final bool homeNativeEnabled;
  final bool walletNativeEnabled;
  final bool offerwallNativeEnabled;
  final bool playGamesNativeEnabled;
  final bool historyNativeEnabled;
  final bool battleArenaNativeEnabled;
  final bool superOfferNativeEnabled;
  final bool dailyChallengeNativeEnabled;
  final bool watchVideoNativeEnabled;

  // Fullscreen Action Placements
  final String redeemAdPlacement;
  final String promoCodeAdPlacement;
  final bool promoCode2xEnabled;
  final String playGamesAdPlacement;
  final String readEarnAdPlacement;
  final String watchEarnAdPlacement;

  // Button / Card Click Counter Ads (all default OFF)
  final String buttonClickAdCount;
  final String buttonClickAdType;
  final bool superOfferCardClickAdEnabled;
  final bool arrowWaveCardClickAdEnabled;
  final bool dailyTaskCardClickAdEnabled;
  final bool promoCodeCardClickAdEnabled;
  final bool giveawayCardClickAdEnabled;
  final bool battlePandaCardClickAdEnabled;
  final bool playGamesCardClickAdEnabled;
  final bool watchVideoCardClickAdEnabled;
  final bool readArticleCardClickAdEnabled;
  final bool walletCardClickAdEnabled;
  final bool arrowWavePlayBtnClickAdEnabled;

  const AdsConfig({
    this.appId = '',
    this.appKey = '',
    this.splashKey = '',
    this.isSplashAdEnabled = false,
    this.interstitialKey = '',
    this.rewardedKey = '',
    this.nativeKey = '',
    this.bannerKey = '',
    this.enabled = true,
    this.adCooldownSeconds = 60,
    this.nativeAdRefreshCount = 4,
    this.homeNativeEnabled = false,
    this.walletNativeEnabled = false,
    this.offerwallNativeEnabled = false,
    this.playGamesNativeEnabled = false,
    this.historyNativeEnabled = false,
    this.battleArenaNativeEnabled = false,
    this.superOfferNativeEnabled = false,
    this.dailyChallengeNativeEnabled = false,
    this.watchVideoNativeEnabled = false,
    this.redeemAdPlacement = 'none',
    this.promoCodeAdPlacement = 'none',
    this.promoCode2xEnabled = false,
    this.playGamesAdPlacement = 'none',
    this.readEarnAdPlacement = 'none',
    this.watchEarnAdPlacement = 'none',
    this.buttonClickAdCount = '3',
    this.buttonClickAdType = 'interstitial',
    this.superOfferCardClickAdEnabled = false,
    this.arrowWaveCardClickAdEnabled = false,
    this.dailyTaskCardClickAdEnabled = false,
    this.promoCodeCardClickAdEnabled = false,
    this.giveawayCardClickAdEnabled = false,
    this.battlePandaCardClickAdEnabled = false,
    this.playGamesCardClickAdEnabled = false,
    this.watchVideoCardClickAdEnabled = false,
    this.readArticleCardClickAdEnabled = false,
    this.walletCardClickAdEnabled = false,
    this.arrowWavePlayBtnClickAdEnabled = false,
  });

  factory AdsConfig.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const AdsConfig();
    return AdsConfig(
      appId: (map['appId'] ?? '').toString().trim(),
      appKey: (map['appKey'] ?? '').toString().trim(),
      splashKey: (map['splashKey'] ?? '').toString().trim(),
      isSplashAdEnabled: map['isSplashAdEnabled'] == true || map['isSplashAdEnabled'] == 'true',
      interstitialKey: (map['interstitialKey'] ?? '').toString().trim(),
      rewardedKey: (map['rewardedKey'] ?? '').toString().trim(),
      nativeKey: (map['nativeKey'] ?? '').toString().trim(),
      bannerKey: (map['bannerKey'] ?? '').toString().trim(),
      enabled: map['enabled'] != false && map['isAdsEnabled'] != false,
      adCooldownSeconds: int.tryParse(map['adCooldownSeconds']?.toString() ?? '') ?? 60,
      nativeAdRefreshCount: int.tryParse(map['nativeAdRefreshCount']?.toString() ?? '') ?? 4,
      homeNativeEnabled: map['homeNativeEnabled'] == true,
      walletNativeEnabled: map['walletNativeEnabled'] == true,
      offerwallNativeEnabled: map['offerwallNativeEnabled'] == true,
      playGamesNativeEnabled: map['playGamesNativeEnabled'] == true,
      historyNativeEnabled: map['historyNativeEnabled'] == true,
      battleArenaNativeEnabled: map['battleArenaNativeEnabled'] == true,
      superOfferNativeEnabled: map['superOfferNativeEnabled'] == true,
      dailyChallengeNativeEnabled: map['dailyChallengeNativeEnabled'] == true,
      watchVideoNativeEnabled: map['watchVideoNativeEnabled'] == true,
      redeemAdPlacement: (map['redeemAdPlacement'] ?? 'none').toString().trim().toLowerCase(),
      promoCodeAdPlacement: (map['promoCodeAdPlacement'] ?? 'none').toString().trim().toLowerCase(),
      promoCode2xEnabled: map['promoCode2xEnabled'] == true,
      playGamesAdPlacement: (map['playGamesAdPlacement'] ?? 'none').toString().trim().toLowerCase(),
      readEarnAdPlacement: (map['readEarnAdPlacement'] ?? 'none').toString().trim().toLowerCase(),
      watchEarnAdPlacement: (map['watchEarnAdPlacement'] ?? 'none').toString().trim().toLowerCase(),
      buttonClickAdCount: (map['buttonClickAdCount'] ?? '3').toString().trim(),
      buttonClickAdType: (map['buttonClickAdType'] ?? 'interstitial').toString().trim().toLowerCase(),
      superOfferCardClickAdEnabled: map['superOfferCardClickAdEnabled'] == true,
      arrowWaveCardClickAdEnabled: map['arrowWaveCardClickAdEnabled'] == true || map['diamondCatchCardClickAdEnabled'] == true,
      dailyTaskCardClickAdEnabled: map['dailyTaskCardClickAdEnabled'] == true,
      promoCodeCardClickAdEnabled: map['promoCodeCardClickAdEnabled'] == true,
      giveawayCardClickAdEnabled: map['giveawayCardClickAdEnabled'] == true,
      battlePandaCardClickAdEnabled: map['battlePandaCardClickAdEnabled'] == true,
      playGamesCardClickAdEnabled: map['playGamesCardClickAdEnabled'] == true,
      watchVideoCardClickAdEnabled: map['watchVideoCardClickAdEnabled'] == true,
      readArticleCardClickAdEnabled: map['readArticleCardClickAdEnabled'] == true,
      walletCardClickAdEnabled: map['walletCardClickAdEnabled'] == true,
      arrowWavePlayBtnClickAdEnabled: map['arrowWavePlayBtnClickAdEnabled'] == true || map['diamondCatchPlayBtnClickAdEnabled'] == true,
    );
  }
}
