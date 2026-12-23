import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_storage/get_storage.dart';

import '../../../../b_splash_stage/splash_service.dart';
import '../../../../../services/cloud_functions.dart';
import '../../../../../widgets/common/custom_status_popup.dart';
import '../../../../../widgets/common/custom_toast.dart';
import '../super_offer/super_offer_native_manager.dart';

/// Centralized Manager for Arrow Wave Install Task Flow
/// Handles Storage Isolation, Duration Lock-in, Usage Tracking, and Claiming.
class ArrowWaveTaskManager extends ChangeNotifier {
  static final ArrowWaveTaskManager instance = ArrowWaveTaskManager._internal();
  factory ArrowWaveTaskManager() => instance;
  ArrowWaveTaskManager._internal();

  static const String _storageKey = 'diamond_catch_install_task';

  String _currentUserId = '';
  bool _hasActiveTask = false;
  bool _isInstalled = false;
  String? _packageName;
  String? _appName;
  int _targetSeconds = 120;
  int _usedSeconds = 0;
  int _startTimeMs = 0;
  Timer? _pollingTimer;
  bool _isClaiming = false;

  // Getters
  bool get hasActiveTask => _hasActiveTask;
  bool get isInstalled => _isInstalled;
  String? get packageName => _packageName;
  String? get appName => _appName;
  int get targetSeconds => _targetSeconds;
  int get usedSeconds => _usedSeconds;
  int get startTimeMs => _startTimeMs;
  bool get isClaiming => _isClaiming;
  bool get isCompleted => _isInstalled && _usedSeconds >= _targetSeconds;
  double get progress => _targetSeconds > 0 ? (_usedSeconds / _targetSeconds).clamp(0.0, 1.0) : 0.0;
  int get remainingSeconds => (_targetSeconds - _usedSeconds).clamp(0, _targetSeconds);

  // ---------------------------------------------------------------------------
  // STORAGE HELPERS (Strictly isolated to diamond_catch_install_task_$userId)
  // ---------------------------------------------------------------------------

  static Map<String, dynamic>? getSavedTask(String userId) {
    if (userId.isEmpty) return null;
    try {
      final box = GetStorage();
      final data = box.read('${_storageKey}_$userId');
      if (data != null && data is Map) {
        return Map<String, dynamic>.from(data);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static void saveTask(String userId, Map<String, dynamic> data) {
    if (userId.isEmpty) return;
    try {
      final box = GetStorage();
      box.write('${_storageKey}_$userId', data);
    } catch (_) {}
  }

  static void clearTask(String userId) {
    if (userId.isEmpty) return;
    try {
      final box = GetStorage();
      box.remove('${_storageKey}_$userId');
    } catch (_) {}
  }

  /// Lock-in Duration Snapshot:
  /// Reads existing task's locked duration, or snapshots current admin config value.
  static int getTargetSeconds(String userId) {
    final saved = getSavedTask(userId);
    if (saved != null && saved['targetSeconds'] != null) {
      final int? s = (saved['targetSeconds'] as num?)?.toInt() ??
          int.tryParse(saved['targetSeconds'].toString());
      if (s != null && s > 0) return s;
    }
    final configSeconds = (SplashService.superOfferConfig['gameInstallUsageSeconds'] as num?)?.toInt() ??
        int.tryParse(SplashService.superOfferConfig['gameInstallUsageSeconds']?.toString() ?? '') ??
        (SplashService.superOfferConfig['initialUsageSeconds'] as num?)?.toInt() ??
        int.tryParse(SplashService.superOfferConfig['initialUsageSeconds']?.toString() ?? '') ??
        120;
    return configSeconds > 0 ? configSeconds : 120;
  }

  // ---------------------------------------------------------------------------
  // STATIC NATIVE & CONVENIENCE WRAPPERS
  // ---------------------------------------------------------------------------

  static Future<bool> checkPermission() => SuperOfferNativeManager.checkUsagePermission();
  static Future<void> openSettings() => SuperOfferNativeManager.openUsageSettings();
  static Future<String?> getRecentlyInstalledPackage([int? sinceMs]) =>
      SuperOfferNativeManager.getRecentlyInstalledPackage(sinceMs ?? (DateTime.now().millisecondsSinceEpoch - 3600000));
  static Future<String?> getAppName(String packageName) => SuperOfferNativeManager.getAppName(packageName);
  static Future<int> getUsageDuration(String packageName, [int? sinceMs]) =>
      SuperOfferNativeManager.getAppUsageDuration(packageName, sinceMs ?? (DateTime.now().millisecondsSinceEpoch - 3600000));
  static Future<void> launchApp(String packageName) => SuperOfferNativeManager.launchApp(packageName);

  static void startTask({
    required String userId,
    required int startTimeMs,
    int? targetSeconds,
  }) {
    final finalTargetSeconds = targetSeconds ?? getTargetSeconds(userId);
    saveTask(userId, {
      'targetSeconds': finalTargetSeconds,
      'startTimeMs': startTimeMs,
      'isInstalled': false,
      'packageName': null,
      'claimed': false,
    });
    instance._currentUserId = userId;
    instance._startTimeMs = startTimeMs;
    instance._targetSeconds = finalTargetSeconds;
    instance._hasActiveTask = true;
    instance._isInstalled = false;
    instance._packageName = null;
    instance._appName = null;
    instance._usedSeconds = 0;
    instance.notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // LIFECYCLE & TASK ACTIONS
  // ---------------------------------------------------------------------------

  /// Initialize and restore user's active task on screen load
  void initUserTask(String userId) {
    _currentUserId = userId;
    final saved = getSavedTask(userId);
    if (saved != null && saved['claimed'] != true) {
      _hasActiveTask = true;
      _startTimeMs = (saved['startTimeMs'] as num?)?.toInt() ?? 0;
      _isInstalled = saved['isInstalled'] == true;
      _packageName = saved['packageName']?.toString();
      _targetSeconds = (saved['targetSeconds'] as num?)?.toInt() ?? getTargetSeconds(userId);

      if (_isInstalled && _packageName != null && _packageName!.isNotEmpty) {
        _resolveAppName();
        startUsagePolling();
      }
    } else {
      _hasActiveTask = false;
      _isInstalled = false;
      _packageName = null;
      _appName = null;
      _usedSeconds = 0;
      _startTimeMs = 0;
      _targetSeconds = getTargetSeconds(userId);
      stopUsagePolling();
    }
    notifyListeners();
  }

  /// Check App Usage Permission and prompt with CustomStatusPopup if missing
  Future<bool> checkAndPromptPermission(BuildContext context) async {
    final hasPerm = await SuperOfferNativeManager.checkUsagePermission();
    if (!hasPerm) {
      if (!context.mounted) return false;
      await CustomStatusPopup.showUsagePermission(
        context: context,
        onAllow: () async {
          await SuperOfferNativeManager.openUsageSettings();
        },
      );
      return false;
    }
    return true;
  }

  /// Start a new install task (records startTimeMs & locked targetSeconds)
  void startInstallTask(String userId) {
    _currentUserId = userId;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _startTimeMs = nowMs;
    _targetSeconds = getTargetSeconds(userId);
    _hasActiveTask = true;
    _isInstalled = false;
    _packageName = null;
    _appName = null;
    _usedSeconds = 0;

    saveTask(userId, {
      'targetSeconds': _targetSeconds,
      'startTimeMs': nowMs,
      'isInstalled': false,
      'packageName': null,
      'claimed': false,
    });
    notifyListeners();
  }

  /// Check if an app was newly installed after watching ad
  Future<bool> checkInstallStatus() async {
    if (_currentUserId.isEmpty || _startTimeMs <= 0) return false;

    final recentPkg = await SuperOfferNativeManager.getRecentlyInstalledPackage(_startTimeMs - 5000);
    if (recentPkg != null && recentPkg.isNotEmpty) {
      _packageName = recentPkg;
      _isInstalled = true;
      saveTask(_currentUserId, {
        'targetSeconds': _targetSeconds,
        'startTimeMs': _startTimeMs,
        'isInstalled': true,
        'packageName': recentPkg,
        'claimed': false,
      });
      await _resolveAppName();
      startUsagePolling();
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Poll real-time app usage duration
  Future<void> pollUsage() async {
    if (!_isInstalled || _packageName == null || _packageName!.isEmpty || _startTimeMs <= 0) return;
    final sec = await SuperOfferNativeManager.getAppUsageDuration(_packageName!, _startTimeMs);
    if (sec > _usedSeconds) {
      _usedSeconds = sec;
      notifyListeners();
    }
  }

  void startUsagePolling() {
    _pollingTimer?.cancel();
    pollUsage();
    _pollingTimer = Timer.periodic(const Duration(seconds: 2), (_) => pollUsage());
  }

  void stopUsagePolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  Future<void> launchInstalledApp() async {
    if (_packageName != null && _packageName!.isNotEmpty) {
      await SuperOfferNativeManager.launchApp(_packageName!);
    }
  }

  /// Claim the install task reward
  Future<bool> claimReward({
    required BuildContext context,
    int gemsToClaim = 5,
    VoidCallback? onSuccess,
  }) async {
    if (_isClaiming) return false;
    if (!_isInstalled || _usedSeconds < _targetSeconds) {
      CustomStatusPopup.showFailed(
        context: context,
        tag: 'Oops!',
        title: 'Task Incomplete!',
        message: 'Please open and use the installed app for at least ${_targetSeconds}s before claiming. (If game: play 2-3 levels, if app: sign up & explore)',
        primaryButtonText: 'OK, GOT IT',
      );
      return false;
    }

    _isClaiming = true;
    notifyListeners();
    HapticFeedback.heavyImpact();

    try {
      final configGems = (SplashService.superOfferConfig['gameGems'] as num?)?.toInt() ??
          int.tryParse(SplashService.superOfferConfig['gameGems']?.toString() ?? '') ??
          10;
      final int finalGems = gemsToClaim > 0 ? gemsToClaim : configGems;
      await CloudFunctions.claimGems(finalGems, true);

      clearTask(_currentUserId);
      stopUsagePolling();
      _hasActiveTask = false;
      _isClaiming = false;
      notifyListeners();

      if (onSuccess != null) onSuccess();
      return true;
    } catch (e) {
      _isClaiming = false;
      notifyListeners();
      if (context.mounted) {
        CustomToast.showToast(context, msg: 'Failed to claim reward: $e');
      }
      return false;
    }
  }

  Future<void> _resolveAppName() async {
    if (_packageName != null && _packageName!.isNotEmpty) {
      final name = await SuperOfferNativeManager.getAppName(_packageName!);
      if (name != null && name.isNotEmpty) {
        _appName = name;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    stopUsagePolling();
    super.dispose();
  }
}
