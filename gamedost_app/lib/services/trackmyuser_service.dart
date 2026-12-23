import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:trackmyuser_sdk/trackmyuser.dart';
import 'package:trackmyuser_sdk/trackmyuserconfig.dart';
import 'package:trackmyuser_sdk/trackmyuserevent.dart';
import '../utils/constant/constant.dart';
import 'security_service.dart';

class TrackMyUserMilestone {
  final int count;
  final String eventCode;

  const TrackMyUserMilestone({
    required this.count,
    required this.eventCode,
  });

  factory TrackMyUserMilestone.fromJson(Map<String, dynamic> json) {
    final rawCount = json['count'] ?? json['milestoneCount'];
    return TrackMyUserMilestone(
      count: int.tryParse(rawCount?.toString() ?? '1') ?? 1,
      eventCode: (json['eventCode'] ?? json['trackCode'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
    'count': count,
    'eventCode': eventCode,
  };
}

class TrackMyUserEventRule {
  final String screenName;
  final String actionName;
  final String eventCode;
  final bool isEnabled;
  final String mode; // 'single' or 'milestones'
  final int triggerCount;
  final String triggerType; // 'every' or 'once'
  final List<TrackMyUserMilestone> milestones;

  const TrackMyUserEventRule({
    required this.screenName,
    required this.actionName,
    required this.eventCode,
    this.isEnabled = true,
    this.mode = 'single',
    this.triggerCount = 1,
    this.triggerType = 'every',
    this.milestones = const [],
  });

  factory TrackMyUserEventRule.fromJson(Map<String, dynamic> json) {
    final rawMs = json['milestones'];
    List<TrackMyUserMilestone> msList = [];
    if (rawMs is List) {
      for (var item in rawMs) {
        if (item is Map) {
          final m = TrackMyUserMilestone.fromJson(Map<String, dynamic>.from(item));
          if (m.count > 0 && m.eventCode.isNotEmpty) {
            msList.add(m);
          }
        }
      }
    }
    msList.sort((a, b) => a.count.compareTo(b.count));

    final rawMode = (json['mode'] ?? '').toString().trim().toLowerCase();
    final mode = (rawMode == 'milestones' || msList.isNotEmpty) ? 'milestones' : 'single';

    return TrackMyUserEventRule(
      screenName: (json['screenName'] ?? '').toString().trim().toLowerCase(),
      actionName: (json['actionName'] ?? '').toString().trim().toLowerCase(),
      eventCode: (json['eventCode'] ?? '').toString().trim(),
      isEnabled: json['isEnabled'] != false,
      mode: mode,
      triggerCount: int.tryParse(json['triggerCount']?.toString() ?? '1') ?? 1,
      triggerType: (json['triggerType'] ?? 'every').toString().trim().toLowerCase(),
      milestones: msList,
    );
  }

  Map<String, dynamic> toJson() => {
    'screenName': screenName,
    'actionName': actionName,
    'eventCode': eventCode,
    'isEnabled': isEnabled,
    'mode': mode,
    'triggerCount': triggerCount,
    'triggerType': triggerType,
    'milestones': milestones.map((m) => m.toJson()).toList(),
  };
}

class TrackMyUserService {
  static const String _defaultSdkKey = '55b1d53c-3999-4e7d-b35a-50c97a153db6';
  static String _activeSdkKey = _defaultSdkKey;
  static String _currentUserId = '';
  static bool _isMasterEnabled = false;
  static bool _isSdkInitialized = false;

  static final GetStorage _storage = GetStorage();
  static const String _kRulesStorageKey = 'tmu_dynamic_rules_cache';
  static const String _kSdkKeyStorage = 'tmu_sdk_key_cache';
  static const String _kEnabledStorage = 'tmu_enabled_cache';

  // In-memory list of active dynamic event rules
  static final List<TrackMyUserEventRule> _rules = [];

  /// Initialize TrackMyUser SDK on app startup
  static void init() {
    _loadLocalCache();
    if (_isMasterEnabled && _activeSdkKey.isNotEmpty) {
      _initSdk();
    }
    // Automatically fetch fresh config from backend API in background
    fetchRemoteConfig();
  }

  static void _initSdk() {
    if (_activeSdkKey.isEmpty) return;
    try {
      final TrackmyuserKey key = TrackmyuserKey();
      key.setAndroidKey(_activeSdkKey);

      final TrackmyuserConfig config = TrackmyuserConfig(key);
      config.deferredDeeplinkCallback = (Map<String, String> params) {};

      TrackmyuserSdk.init(config);
      _isSdkInitialized = true;
    } catch (_) {}
  }

  static void _loadLocalCache() {
    try {
      final savedSdkKey = _storage.read<String>(_kSdkKeyStorage);
      if (savedSdkKey != null && savedSdkKey.isNotEmpty) {
        _activeSdkKey = savedSdkKey;
      }
      final savedEnabled = _storage.read<bool>(_kEnabledStorage);
      if (savedEnabled != null) {
        _isMasterEnabled = savedEnabled;
      }
      final savedRules = _storage.read<List>(_kRulesStorageKey);
      if (savedRules != null) {
        _rules.clear();
        for (var item in savedRules) {
          if (item is Map) {
            final rule = TrackMyUserEventRule.fromJson(Map<String, dynamic>.from(item));
            _rules.add(rule);
          }
        }
      }
    } catch (_) {}
  }

  /// Screen aliases mapping between Game Dost app and admin configurations
  static List<String> _getScreenAliases(String screen) {
    final lower = screen.trim().toLowerCase();
    if (lower == 'arrow_wave' || lower == 'fruit_catch' || lower == 'diamond_catch') {
      return ['arrow_wave', 'fruit_catch', 'diamond_catch'];
    }
    if (lower == 'read_earn' || lower == 'read_tsk') {
      return ['read_earn', 'read_tsk'];
    }
    if (lower == 'watch_earn' || lower == 'watch_video') {
      return ['watch_earn', 'watch_video'];
    }
    if (lower == 'redeem' || lower == 'wallet') {
      return ['redeem', 'wallet'];
    }
    return [lower];
  }

  /// Apply dynamic configuration loaded from Admin Backend (via get-app-data or standalone /config)
  static void applyRemoteConfig(Map<String, dynamic> data) {
    try {
      final String? remoteSdkKey = data['sdkKey']?.toString().trim();
      final bool? remoteEnabled = data['isEnabled'] as bool?;

      if (remoteEnabled != null) {
        _isMasterEnabled = remoteEnabled;
        _storage.write(_kEnabledStorage, remoteEnabled);
      }

      if (remoteSdkKey != null && remoteSdkKey.isNotEmpty) {
        final bool keyChanged = remoteSdkKey != _activeSdkKey;
        _activeSdkKey = remoteSdkKey;
        _storage.write(_kSdkKeyStorage, remoteSdkKey);
        if (_isMasterEnabled && (keyChanged || !_isSdkInitialized)) {
          _initSdk();
        }
      }

      final dynamic rawEvents = data['events'];
      if (rawEvents is List) {
        _rules.clear();
        for (var item in rawEvents) {
          if (item is Map) {
            final rule = TrackMyUserEventRule.fromJson(Map<String, dynamic>.from(item));
            if (rule.actionName.isNotEmpty && (rule.eventCode.isNotEmpty || rule.milestones.isNotEmpty)) {
              _rules.add(rule);
            }
          }
        }
        _storage.write(_kRulesStorageKey, _rules.map((r) => r.toJson()).toList());
        if (_lastTotalCoins > 0 || _lastCurrentCoins > 0) {
          syncCoinBalance(totalCoins: _lastTotalCoins, currentCoins: _lastCurrentCoins);
        }
      }
    } catch (_) {}
  }

  /// Fetch dynamic config standalone from API with full payload encryption
  static Future<void> fetchRemoteConfig() async {
    try {
      final url = Uri.parse(AppConst.trackMyUserConfig);
      final rawInput = {
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };
      final encryptedPayload = SecurityService.encryptPayload(rawInput);

      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          ...AppConst.apiHeader,
        },
        body: jsonEncode({'payload': encryptedPayload}),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        Map<String, dynamic> data = jsonDecode(response.body);
        if (data['responsePayload'] != null) {
          final decryptedStr = SecurityService.decryptPayload(data['responsePayload'].toString());
          if (decryptedStr.isNotEmpty) {
            try {
              data = Map<String, dynamic>.from(jsonDecode(decryptedStr));
            } catch (_) {}
          }
        }

        if (data['success'] == true) {
          applyRemoteConfig(data);
        }
      }
    } catch (_) {}
  }

  /// Dynamically triggers an event configured in Admin Panel with single-frequency or multi-milestones support
  static void triggerDynamicEvent({
    required String screen,
    required String action,
    num? revenue,
    String currency = 'INR',
  }) {
    if (!_isMasterEnabled) return;

    final sNorm = screen.trim().toLowerCase();
    final aNorm = action.trim().toLowerCase();
    final screenAliases = _getScreenAliases(sNorm);

    // Find all matching active rules
    final matchingRules = _rules.where((rule) {
      if (!rule.isEnabled) return false;
      if (rule.actionName != aNorm) return false;
      return rule.screenName.isEmpty ||
          rule.screenName == '*' ||
          screenAliases.contains(rule.screenName);
    }).toList();

    for (final rule in matchingRules) {
      _executeRule(rule, revenue: revenue, currency: currency);
    }
  }

  static void _executeRule(
    TrackMyUserEventRule rule, {
    num? revenue,
    String currency = 'INR',
  }) {
    // Unique counter key for this screen + action rule
    final counterKey = 'tmu_count_${rule.screenName}_${rule.actionName}';
    final int currentCount = (_storage.read<int>(counterKey) ?? 0) + 1;
    _storage.write(counterKey, currentCount);

    if (rule.mode == 'milestones' && rule.milestones.isNotEmpty) {
      // MULTI-MILESTONES MODE:
      // Each milestone has its own eventCode and triggers once when currentCount reaches milestone.count
      for (final ms in rule.milestones) {
        final firedKey = 'tmu_fired_${rule.screenName}_${rule.actionName}_${ms.count}';
        final hasFired = _storage.read<bool>(firedKey) ?? false;

        if (currentCount >= ms.count && !hasFired) {
          _storage.write(firedKey, true);
          if (ms.eventCode.isNotEmpty) {
            trackEvent(ms.eventCode, screenName: rule.screenName, actionName: rule.actionName, revenue: revenue, currency: currency);
          }
        }
      }
    } else {
      // SINGLE FREQUENCY MODE:
      final target = rule.triggerCount > 0 ? rule.triggerCount : 1;
      final code = rule.eventCode;
      if (code.isEmpty) return;

      if (rule.triggerType == 'once') {
        final onceKey = 'tmu_once_${rule.screenName}_${rule.actionName}';
        final hasFired = _storage.read<bool>(onceKey) ?? false;
        if (currentCount >= target && !hasFired) {
          _storage.write(onceKey, true);
          trackEvent(code, screenName: rule.screenName, actionName: rule.actionName, revenue: revenue, currency: currency);
        }
      } else {
        // 'every' (default) -> triggers on every N-th completion (e.g. 5, 10, 15, 20...)
        if (target <= 1 || (currentCount % target == 0)) {
          trackEvent(code, screenName: rule.screenName, actionName: rule.actionName, revenue: revenue, currency: currency);
        }
      }
    }
  }

  static num _lastTotalCoins = 0;
  static num _lastCurrentCoins = 0;

  /// Syncs user's newly earned coins (ignoring pre-existing balance) and fires matching 'coins_collected' rules
  static void syncCoinBalance({
    required num totalCoins,
    required num currentCoins,
  }) {
    _lastTotalCoins = totalCoins;
    _lastCurrentCoins = currentCoins;
    if (!_isMasterEnabled) return;

    final int rawTotal = (totalCoins > 0 ? totalCoins : currentCoins).floor();
    if (rawTotal < 0) return;

    const String baselineKey = 'tmu_coin_baseline_v2';
    int? baseline = _storage.read<int>(baselineKey);
    if (baseline == null) {
      baseline = rawTotal;
      _storage.write(baselineKey, baseline);
      debugPrint('🪙 [TMU] Initialized coin baseline=$baseline (old coins ignored)');
      return;
    }

    if (rawTotal < baseline) {
      baseline = rawTotal;
      _storage.write(baselineKey, baseline);
    }

    final int earnedCoins = rawTotal - baseline;
    debugPrint('🪙 [TMU] syncCoinBalance: earned=$earnedCoins (total=$rawTotal, baseline=$baseline), rules=${_rules.length}');
    if (earnedCoins <= 0) return;

    final coinRules = _rules.where((rule) {
      if (!rule.isEnabled) return false;
      if (rule.actionName != 'coins_collected') return false;
      return rule.screenName == 'global_coins' ||
          rule.screenName == '*' ||
          rule.screenName == 'all' ||
          rule.screenName.isEmpty;
    }).toList();

    for (final rule in coinRules) {
      if (rule.mode == 'milestones' && rule.milestones.isNotEmpty) {
        for (final ms in rule.milestones) {
          final firedKey = 'tmu_coin_ms_v2_${rule.screenName}_${ms.count}';
          final hasFired = _storage.read<bool>(firedKey) ?? false;
          if (earnedCoins >= ms.count && !hasFired) {
            _storage.write(firedKey, true);
            if (ms.eventCode.isNotEmpty) {
              trackEvent(ms.eventCode, screenName: rule.screenName, actionName: rule.actionName);
            }
          }
        }
      } else {
        final int target = rule.triggerCount > 0 ? rule.triggerCount : 1;
        final String code = rule.eventCode;
        if (code.isEmpty) continue;

        if (rule.triggerType == 'once') {
          final onceKey = 'tmu_coin_once_v2_${rule.screenName}_$target';
          final hasFired = _storage.read<bool>(onceKey) ?? false;
          if (earnedCoins >= target && !hasFired) {
            _storage.write(onceKey, true);
            trackEvent(code, screenName: rule.screenName, actionName: rule.actionName);
          }
        } else {
          // 'every' N newly earned coins (e.g. 10, 20, 30...)
          final bucketKey = 'tmu_coin_bucket_v2_${rule.screenName}_$target';
          final int lastBucket = _storage.read<int>(bucketKey) ?? 0;
          final int currentBucket = earnedCoins ~/ target;
          if (currentBucket > lastBucket) {
            _storage.write(bucketKey, currentBucket);
            trackEvent(code, screenName: rule.screenName, actionName: rule.actionName);
          }
        }
      }
    }
  }

  /// Attach user ID to attribution session and events
  static void setUserId(String userId) {
    if (userId.isEmpty) return;
    _currentUserId = userId;
    if (!_isMasterEnabled) return;
    try {
      TrackmyuserSdk.setUserId(userId);
    } catch (_) {}
  }

  /// Track raw in-app event code with optional revenue
  static void trackEvent(
    String eventName, {
    String screenName = '',
    String actionName = '',
    num? revenue,
    String currency = 'INR',
  }) {
    if (!_isMasterEnabled || eventName.isEmpty) return;
    try {
      debugPrint('🚀 [TMU] Firing TrackMyUser event: $eventName (revenue=$revenue)');
      final TrackmyuserEvent event = TrackmyuserEvent(eventName);
      if (revenue != null) {
        event.setRevenue(currency, revenue.toDouble());
      }
      TrackmyuserSdk.trackEvent(event);
      _reportEventLog(
        eventCode: eventName,
        screenName: screenName,
        actionName: actionName,
        status: 'success',
        revenue: revenue,
      );
    } catch (e) {
      _reportEventLog(
        eventCode: eventName,
        screenName: screenName,
        actionName: actionName,
        status: 'failed',
        errorMessage: e.toString(),
        revenue: revenue,
      );
    }
  }

  static void _reportEventLog({
    required String eventCode,
    required String screenName,
    required String actionName,
    required String status,
    String errorMessage = '',
    num? revenue,
  }) {
    try {
      final resolvedUserId = _currentUserId.isNotEmpty
          ? _currentUserId
          : (FirebaseAuth.instance.currentUser?.uid ?? '');
      final logUrl = AppConst.trackMyUserConfig.replaceFirst('/config', '/log-event');
      final encryptedPayload = SecurityService.encryptPayload({
        'userId': resolvedUserId,
        'screenName': screenName,
        'actionName': actionName,
        'eventCode': eventCode,
        'status': status,
        'errorMessage': errorMessage,
        'revenue': revenue,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
      http.post(
        Uri.parse(logUrl),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          ...AppConst.apiHeader,
        },
        body: jsonEncode({'payload': encryptedPayload}),
      ).catchError((_) => http.Response('', 500));
    } catch (_) {}
  }
}
