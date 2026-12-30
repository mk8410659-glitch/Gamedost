import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:get_storage/get_storage.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../../services/launch_url.dart';
import '../../../../../services/cloud_functions.dart';
import '../../../../../services/ad_manager.dart';
import '../../../../../services/trackmyuser_service.dart';
import '../../../../../widgets/common/custom_status_popup.dart';
import '../../../../b_splash_stage/splash_service.dart';
import '../../../provider/dashboard_provider.dart';
import 'super_offer_native_manager.dart';
import 'super_offer_widget.dart';
import 'super_offer_provider.dart';
import 'super_offer_step1_screen.dart';

class SuperOfferStep2ListScreen extends HookConsumerWidget {
  final String userId;
  final int coins;
  final String appName;
  final String? appIconUrl;
  final String installTimeText;
  final String? packageName;
  final String? initialProofStatus;
  final String? initialRejectionReason;

  const SuperOfferStep2ListScreen({
    super.key,
    required this.userId,
    required this.coins,
    this.appName = 'Newly Installed App',
    this.appIconUrl,
    this.installTimeText = 'Installed recently',
    this.packageName,
    this.initialProofStatus,
    this.initialRejectionReason,
  });

  static const String _storageKey = 'super_offer_saved_list';
  static final Set<String> _locallyUninstalledPackages = {};

  static bool isPackageLocallyUninstalled(String? pkg) {
    if (pkg == null || pkg.trim().isEmpty) return false;
    return _locallyUninstalledPackages.contains(pkg.trim().toLowerCase());
  }

  static void markPackageLocallyUninstalled(String? pkg) {
    if (pkg != null && pkg.trim().isNotEmpty) {
      _locallyUninstalledPackages.add(pkg.trim().toLowerCase());
    }
  }

  static void clearPackageLocallyUninstalled(String? pkg) {
    if (pkg != null && pkg.trim().isNotEmpty) {
      _locallyUninstalledPackages.remove(pkg.trim().toLowerCase());
    }
  }

  static List<Map<String, dynamic>> getSavedOffers(String userId) {
    if (userId.isEmpty) return [];
    try {
      final box = GetStorage();
      final raw = box.read('${_storageKey}_$userId');
      if (raw == null || raw is! List) return [];

      final int configuredReward = (SplashService.superOfferConfig['reward'] as num?)?.toInt() ??
          (int.tryParse(SplashService.superOfferConfig['reward']?.toString() ?? '') ?? 0);

      final List<Map<String, dynamic>> uniqueList = [];
      for (final e in raw) {
        if (e is Map) {
          final item = Map<String, dynamic>.from(e);
          final pkg = item['packageName']?.toString().trim() ?? '';
          final name = item['appName']?.toString().trim() ?? '';
          if (pkg.isEmpty && name.isEmpty) continue;
          final status = item['status']?.toString().toLowerCase().trim() ?? '';
          if (status == 'removed' || status == 'uninstalled') continue;
          if (_locallyUninstalledPackages.contains(pkg.toLowerCase()) ||
              _locallyUninstalledPackages.contains(name.toLowerCase())) {
            continue;
          }

          final int currentCoins = int.tryParse(item['coins']?.toString() ?? '0') ?? 0;
          if (configuredReward > 100 && currentCoins <= 100) {
            item['coins'] = configuredReward;
          }
          if (configuredReward > 100 && item['configSnapshot'] is Map) {
            final snap = Map<String, dynamic>.from(item['configSnapshot'] as Map);
            final int snapReward = int.tryParse(snap['reward']?.toString() ?? '0') ?? 0;
            if (snapReward <= 100) {
              snap['reward'] = configuredReward;
              item['configSnapshot'] = snap;
            }
          }

          final existingIdx = uniqueList.indexWhere((existing) {
            final exPkg = existing['packageName']?.toString().trim() ?? '';
            final exName = existing['appName']?.toString().trim() ?? '';
            return (pkg.isNotEmpty && exPkg.isNotEmpty && pkg.toLowerCase() == exPkg.toLowerCase()) ||
                   (name.isNotEmpty && exName.isNotEmpty && name.toLowerCase() == exName.toLowerCase());
          });

          final dynamic snap = item['configSnapshot'];
          final int itemActiveMethod = (snap is Map ? (snap['activeMethod'] as num?)?.toInt() : null) ??
              ((snap is Map && snap['screenshotVerificationEnabled'] == false) ? 3 : 4);
          if (itemActiveMethod == 3 || (snap is Map && snap['screenshotVerificationEnabled'] == false)) {
            item['proofSubmitted'] = true;
            item['proofStatus'] = 'approved';
          }

          final int itemSaved = (item['savedAt'] as num?)?.toInt() ?? getSavedTimestampMs(item['installedAt'] ?? item['installTimeText']);
          if (itemSaved > 0) {
            item['savedAt'] = itemSaved;
            item['installTimeText'] = formatInstallTime(itemSaved);
          }

          if (existingIdx == -1) {
            uniqueList.add(item);
          } else {
            // Keep earliest install timestamp
            final existing = uniqueList[existingIdx];
            final int exSaved = (existing['savedAt'] as num?)?.toInt() ?? 0;
            if (itemSaved > 0 && (exSaved <= 0 || itemSaved < exSaved)) {
              existing['savedAt'] = itemSaved;
              existing['installTimeText'] = formatInstallTime(itemSaved);
            }
          }
        }
      }

      box.write('${_storageKey}_$userId', uniqueList);
      return uniqueList;
    } catch (e) {
      return [];
    }
  }

  static void saveOffer(String userId, Map<String, dynamic> offer) {
    if (userId.isEmpty) return;
    try {
      final box = GetStorage();
      final list = getSavedOffers(userId);
      final targetPkg = offer['packageName']?.toString().trim() ?? '';
      final targetName = offer['appName']?.toString().trim() ?? '';
      if (targetPkg.isEmpty && targetName.isEmpty) return;
      _locallyUninstalledPackages.remove(targetPkg.toLowerCase());
      _locallyUninstalledPackages.remove(targetName.toLowerCase());

      bool oldProofSubmitted = false;
      String oldProofStatus = 'not_submitted';
      bool oldStep1Claimed = false;
      dynamic oldConfigSnapshot;
      int? oldSavedAt;
      String? oldSuperOfferId;

      final existingIndex = list.indexWhere((e) {
        final p = e['packageName']?.toString().trim() ?? '';
        final a = e['appName']?.toString().trim() ?? '';
        return (targetPkg.isNotEmpty && p.isNotEmpty && p.toLowerCase() == targetPkg.toLowerCase()) ||
               (targetName.isNotEmpty && a.isNotEmpty && a.toLowerCase() == targetName.toLowerCase());
      });

      if (existingIndex != -1) {
        final ex = list[existingIndex];
        final exSoId = ex['superOfferId']?.toString().trim() ?? '';
        final newSoId = offer['superOfferId']?.toString().trim() ?? '';
        final bool isSameSession = (exSoId.isEmpty || newSoId.isEmpty) ? true : (exSoId == newSoId);
        if (isSameSession) {
          oldProofSubmitted = ex['proofSubmitted'] == true;
          oldProofStatus = ex['proofStatus']?.toString() ?? 'not_submitted';
          oldStep1Claimed = ex['step1Claimed'] == true;
          oldConfigSnapshot = ex['configSnapshot'];
          oldSavedAt = (ex['savedAt'] as num?)?.toInt() ?? getSavedTimestampMs(ex['installedAt'] ?? ex['installTimeText']);
          if (exSoId.isNotEmpty) oldSuperOfferId = exSoId;
        }
      }

      list.removeWhere((e) {
        final p = e['packageName']?.toString().trim() ?? '';
        final a = e['appName']?.toString().trim() ?? '';
        return (targetPkg.isNotEmpty && p.isNotEmpty && p.toLowerCase() == targetPkg.toLowerCase()) ||
               (targetName.isNotEmpty && a.isNotEmpty && a.toLowerCase() == targetName.toLowerCase());
      });
      
      final newOffer = Map<String, dynamic>.from(offer);
      if ((newOffer['superOfferId'] == null || newOffer['superOfferId'].toString().trim().isEmpty) && oldSuperOfferId != null) {
        newOffer['superOfferId'] = oldSuperOfferId;
      }
      if (!newOffer.containsKey('proofSubmitted')) newOffer['proofSubmitted'] = oldProofSubmitted;
      if (!newOffer.containsKey('proofStatus')) newOffer['proofStatus'] = oldProofStatus;
      if (!newOffer.containsKey('step1Claimed')) newOffer['step1Claimed'] = oldStep1Claimed;
      if (!newOffer.containsKey('configSnapshot') && oldConfigSnapshot != null) newOffer['configSnapshot'] = oldConfigSnapshot;
      if (newOffer['configSnapshot'] == null) newOffer['configSnapshot'] = SplashService.superOfferConfig;

      // Preserve earliest install timestamp (NEVER overwrite with newer DateTime.now()!)
      final int curSavedAt = (newOffer['savedAt'] as num?)?.toInt() ?? getSavedTimestampMs(newOffer['installedAt'] ?? newOffer['installTimeText']);
      if (oldSavedAt != null && oldSavedAt > 0) {
        if (curSavedAt <= 0 || curSavedAt > oldSavedAt) {
          newOffer['savedAt'] = oldSavedAt;
        }
      } else if (curSavedAt > 0) {
        newOffer['savedAt'] = curSavedAt;
      }

      final finalSaved = (newOffer['savedAt'] as num?)?.toInt() ?? 0;
      if (finalSaved > 0) {
        newOffer['installTimeText'] = formatInstallTime(finalSaved);
      }
      
      if (offer['step1Claimed'] == true && !oldStep1Claimed) {
        final pkg = newOffer['packageName']?.toString() ?? targetPkg;
        if (pkg.isNotEmpty) {
          box.remove('so_completed_usage_${userId}_$pkg');
          box.remove('so_skipped_usage_${userId}_$pkg');
          for (int i = 1; i <= 10; i++) {
            box.remove('so_step_cooldown_${userId}_${pkg}_$i');
            box.remove('so_step_start_${userId}_${pkg}_$i');
            box.remove('so_step_used_${userId}_${pkg}_$i');
            box.remove('so_skip_unlock_${userId}_${pkg}_$i');
          }
        }
      }
      
      list.insert(0, newOffer);
      box.write('${_storageKey}_$userId', list);
    } catch (_) {
      // Storage error ignored
    }
  }

  static void removeOffer(String userId, String? packageName) {
    if (packageName == null || packageName.isEmpty) return;
    _locallyUninstalledPackages.add(packageName.trim().toLowerCase());
    try {
      final box = GetStorage();
      final list = getSavedOffers(userId);
      list.removeWhere((e) => (e['packageName']?.toString().trim().toLowerCase() ?? '') == packageName.trim().toLowerCase());
      box.write('${_storageKey}_$userId', list);

      // Clear all step-specific progress keys to avoid dirty state on re-unlock
      box.remove('so_completed_usage_${userId}_$packageName');
      box.remove('so_skipped_usage_${userId}_$packageName');
      for (int i = 1; i <= 10; i++) {
        box.remove('so_step_cooldown_${userId}_${packageName}_$i');
        box.remove('so_step_start_${userId}_${packageName}_$i');
        box.remove('so_step_used_${userId}_${packageName}_$i');
        box.remove('so_skip_unlock_${userId}_${packageName}_$i');
      }

      final activeRemaining = list.where((e) {
        final s = e['status']?.toString().toLowerCase().trim() ?? '';
        return s != 'removed' && s != 'uninstalled';
      }).toList();

      if (activeRemaining.isEmpty) {
        SuperOfferWidget.setOfferUnlocked(userId, false);
        SuperOfferStep1Screen.clearStep1(userId);
      }
    } catch (_) {
      // Storage error ignored
    }
  }

  static List<int> getCompletedUsageSteps(String userId, String packageName) {
    if (userId.isEmpty || packageName.isEmpty) return [];
    try {
      final box = GetStorage();
      final list = box.read('so_completed_usage_${userId}_$packageName');
      if (list is List) {
        return list.map((e) => int.tryParse(e.toString()) ?? 0).where((e) => e > 0).toList();
      }
    } catch (_) {}
    return [];
  }

  static void markUsageStepCompleted(String userId, String packageName, int stepNumber) {
    if (userId.isEmpty || packageName.isEmpty) return;
    try {
      final box = GetStorage();
      final list = getCompletedUsageSteps(userId, packageName);
      if (!list.contains(stepNumber)) {
        list.add(stepNumber);
        box.write('so_completed_usage_${userId}_$packageName', list);
      }
    } catch (_) {}
  }

  static void unmarkUsageStepCompleted(String userId, String packageName, int stepNumber) {
    if (userId.isEmpty || packageName.isEmpty) return;
    try {
      final box = GetStorage();
      final list = getCompletedUsageSteps(userId, packageName);
      if (list.contains(stepNumber)) {
        list.remove(stepNumber);
        box.write('so_completed_usage_${userId}_$packageName', list);
      }
    } catch (_) {}
  }

  static List<int> getSkippedUsageSteps(String userId, String packageName) {
    if (userId.isEmpty || packageName.isEmpty) return [];
    try {
      final box = GetStorage();
      final list = box.read('so_skipped_usage_${userId}_$packageName');
      if (list is List) {
        return list.map((e) => int.tryParse(e.toString()) ?? 0).where((e) => e > 0).toList();
      }
    } catch (_) {}
    return [];
  }

  static void markUsageStepSkipped(String userId, String packageName, int stepNumber) {
    if (userId.isEmpty || packageName.isEmpty) return;
    try {
      final box = GetStorage();
      final list = getSkippedUsageSteps(userId, packageName);
      if (!list.contains(stepNumber)) {
        list.add(stepNumber);
        box.write('so_skipped_usage_${userId}_$packageName', list);
      }
    } catch (_) {}
  }

  static void unmarkUsageStepSkipped(String userId, String packageName, int stepNumber) {
    if (userId.isEmpty || packageName.isEmpty) return;
    try {
      final box = GetStorage();
      final list = getSkippedUsageSteps(userId, packageName);
      if (list.contains(stepNumber)) {
        list.remove(stepNumber);
        box.write('so_skipped_usage_${userId}_$packageName', list);
      }
    } catch (_) {}
  }

  static const int _skipCountdownDurationSec = 3600; // 1 hour countdown on Skip button

  static int getStepSkipUnlockExpiry(String userId, String packageName, int stepNumber) {
    if (userId.isEmpty || packageName.isEmpty) return 0;
    try {
      final box = GetStorage();
      return (box.read('so_skip_unlock_${userId}_${packageName}_$stepNumber') as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static void setStepSkipUnlockExpiry(String userId, String packageName, int stepNumber, int expiryMs) {
    if (userId.isEmpty || packageName.isEmpty) return;
    try {
      final box = GetStorage();
      if (expiryMs <= 0) {
        box.remove('so_skip_unlock_${userId}_${packageName}_$stepNumber');
      } else {
        box.write('so_skip_unlock_${userId}_${packageName}_$stepNumber', expiryMs);
      }
    } catch (_) {}
  }

  static int getStepCooldownExpiry(String userId, String packageName, int stepNumber) {
    if (userId.isEmpty || packageName.isEmpty) return 0;
    try {
      final box = GetStorage();
      return (box.read('so_step_cooldown_${userId}_${packageName}_$stepNumber') as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static void setStepCooldownExpiry(String userId, String packageName, int stepNumber, int expiryMs) {
    if (userId.isEmpty || packageName.isEmpty) return;
    try {
      final box = GetStorage();
      box.write('so_step_cooldown_${userId}_${packageName}_$stepNumber', expiryMs);
    } catch (_) {}
  }

  static int getStepStartTime(String userId, String packageName, int stepNumber) {
    if (userId.isEmpty || packageName.isEmpty) return 0;
    try {
      final box = GetStorage();
      return (box.read('so_step_start_${userId}_${packageName}_$stepNumber') as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static void setStepStartTime(String userId, String packageName, int stepNumber, int timeMs) {
    if (userId.isEmpty || packageName.isEmpty) return;
    try {
      final box = GetStorage();
      box.write('so_step_start_${userId}_${packageName}_$stepNumber', timeMs);
    } catch (_) {}
  }

  static int getStepUsedSeconds(String userId, String packageName, int stepNumber) {
    if (userId.isEmpty || packageName.isEmpty) return 0;
    try {
      final box = GetStorage();
      return (box.read('so_step_used_${userId}_${packageName}_$stepNumber') as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static void setStepUsedSeconds(String userId, String packageName, int stepNumber, int seconds) {
    if (userId.isEmpty || packageName.isEmpty) return;
    try {
      final box = GetStorage();
      box.write('so_step_used_${userId}_${packageName}_$stepNumber', seconds);
    } catch (_) {}
  }

  static int getStepLeaveTime(String userId, String packageName, int stepNumber) {
    if (userId.isEmpty) return 0;
    try {
      final box = GetStorage();
      if (packageName.isNotEmpty) {
        final val = (box.read('so_step_leave_${userId}_${packageName}_$stepNumber') as num?)?.toInt() ?? 0;
        if (val > 0) return val;
      }
      return (box.read('so_step2_leave_time_$userId') as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static void setStepLeaveTime(String userId, String packageName, int stepNumber, int timeMs) {
    if (userId.isEmpty) return;
    try {
      final box = GetStorage();
      if (timeMs <= 0) {
        if (packageName.isNotEmpty) {
          box.remove('so_step_leave_${userId}_${packageName}_$stepNumber');
        }
        box.remove('so_step2_leave_time_$userId');
      } else {
        if (packageName.isNotEmpty) {
          box.write('so_step_leave_${userId}_${packageName}_$stepNumber', timeMs);
        }
        box.write('so_step2_leave_time_$userId', timeMs);
      }
    } catch (_) {}
  }

  static int getSavedTimestampMs(dynamic val) {
    if (val == null) return 0;
    if (val is int && val > 0) return val;
    if (val is num && val > 0) return val.toInt();
    if (val is DateTime) return val.millisecondsSinceEpoch;
    if (val is String && val.trim().isNotEmpty) {
      final str = val.trim();
      final numVal = int.tryParse(str);
      if (numVal != null && numVal > 1000000000000) {
        return numVal;
      }
      final parsedDt = DateTime.tryParse(str);
      if (parsedDt != null) {
        return parsedDt.millisecondsSinceEpoch;
      }
    }
    return 0;
  }

  static String formatInstallTime(dynamic rawTime, {int? savedAtMs}) {
    DateTime? dt;

    final int ts = (savedAtMs != null && savedAtMs > 0) ? savedAtMs : getSavedTimestampMs(rawTime);
    if (ts > 0) {
      dt = DateTime.fromMillisecondsSinceEpoch(ts);
    } else if (rawTime is DateTime) {
      dt = rawTime;
    }

    if (dt == null) return 'Installed recently';

    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inSeconds < 60 && diff.inSeconds >= -60) {
      return 'Installed less than a minute ago';
    } else if (diff.inMinutes < 60 && diff.inMinutes >= 1) {
      return 'Installed ${diff.inMinutes} ${diff.inMinutes == 1 ? "min" : "mins"} ago';
    } else if (diff.inHours < 24 && diff.inHours >= 1) {
      return 'Installed ${diff.inHours} ${diff.inHours == 1 ? "hr" : "hrs"} ago';
    } else if (diff.inDays == 1) {
      return 'Installed Yesterday';
    } else if (diff.inDays < 7 && diff.inDays >= 2) {
      return 'Installed ${diff.inDays} days ago';
    } else {
      final day = dt.day.toString().padLeft(2, '0');
      const monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final month = monthNames[dt.month - 1];
      final hour12 = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
      final min = dt.minute.toString().padLeft(2, '0');
      final ampm = dt.hour >= 12 ? 'PM' : 'AM';
      return 'Installed $day $month, $hour12:$min $ampm';
    }
  }

  static void clearAllOffers(String userId) {
    if (userId.isEmpty) return;
    try {
      final box = GetStorage();
      final list = getSavedOffers(userId);
      for (final item in list) {
        final pkg = item['packageName']?.toString();
        if (pkg != null && pkg.isNotEmpty) {
          box.remove('so_completed_usage_${userId}_$pkg');
          box.remove('so_skipped_usage_${userId}_$pkg');
          for (int i = 1; i <= 10; i++) {
            box.remove('so_step_cooldown_${userId}_${pkg}_$i');
            box.remove('so_step_start_${userId}_${pkg}_$i');
            box.remove('so_step_used_${userId}_${pkg}_$i');
            box.remove('so_skip_unlock_${userId}_${pkg}_$i');
          }
        }
      }
      box.write('${_storageKey}_$userId', <Map<String, dynamic>>[]);
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> syncSavedOffers(String userId) async {
    final localList = getSavedOffers(userId);
    if (userId.isEmpty) return localList;
    try {
      final dbOffers = await CloudFunctions.getUserPendingOffersDetails(userId: userId);
      if (dbOffers != null) {
        // SERVER RESPONDED! The server is the absolute source of truth!
        if (dbOffers.isEmpty) {
          final now = DateTime.now().millisecondsSinceEpoch;
          final recentOffers = localList.where((o) {
            final savedAt = (o['savedAt'] as num?)?.toInt() ?? 0;
            return (now - savedAt) < 45000;
          }).toList();
          if (recentOffers.isNotEmpty) {
            return recentOffers;
          }
          clearAllOffers(userId);
          return [];
        }

        final int configuredReward = (SplashService.superOfferConfig['reward'] as num?)?.toInt() ??
            (int.tryParse(SplashService.superOfferConfig['reward']?.toString() ?? '') ?? 0);

        if (configuredReward > 100) {
          for (final offer in dbOffers) {
            final int currentCoins = int.tryParse(offer['coins']?.toString() ?? '0') ?? 0;
            if (currentCoins <= 100) {
              offer['coins'] = configuredReward;
            }
            if (offer['configSnapshot'] is Map) {
              final snap = Map<String, dynamic>.from(offer['configSnapshot'] as Map);
              final int snapReward = int.tryParse(snap['reward']?.toString() ?? '0') ?? 0;
              if (snapReward <= 100) {
                snap['reward'] = configuredReward;
                offer['configSnapshot'] = snap;
              }
            }
          }
        }
        // Merge with local offers so original install timestamps are strictly preserved, and deduplicate
        final List<Map<String, dynamic>> uniqueOffers = [];
        for (final sOffer in dbOffers) {
          final pkg = sOffer['packageName']?.toString().trim() ?? '';
          final name = sOffer['appName']?.toString().trim() ?? '';
          if (pkg.isEmpty && name.isEmpty) continue;
          final status = sOffer['status']?.toString().toLowerCase().trim() ?? '';
          if (status == 'removed' || status == 'uninstalled') continue;
          if (_locallyUninstalledPackages.contains(pkg.toLowerCase()) ||
              _locallyUninstalledPackages.contains(name.toLowerCase())) {
            continue;
          }

          final localMatch = localList.firstWhere(
            (l) {
              final lp = l['packageName']?.toString().trim() ?? '';
              final ln = l['appName']?.toString().trim() ?? '';
              return (pkg.isNotEmpty && lp.isNotEmpty && pkg.toLowerCase() == lp.toLowerCase()) ||
                     (name.isNotEmpty && ln.isNotEmpty && name.toLowerCase() == ln.toLowerCase());
            },
            orElse: () => <String, dynamic>{},
          );
          if (localMatch.isNotEmpty) {
            final localSavedAt = (localMatch['savedAt'] as num?)?.toInt() ?? getSavedTimestampMs(localMatch['installedAt'] ?? localMatch['installTimeText']);
            final serverSavedAt = (sOffer['savedAt'] as num?)?.toInt() ?? getSavedTimestampMs(sOffer['installedAt'] ?? sOffer['createdAt']);
            if (localSavedAt > 0 && (serverSavedAt <= 0 || serverSavedAt > localSavedAt)) {
              sOffer['savedAt'] = localSavedAt;
            } else if (serverSavedAt > 0) {
              sOffer['savedAt'] = serverSavedAt;
            }
          }

          final existingIdx = uniqueOffers.indexWhere((existing) {
            final exPkg = existing['packageName']?.toString().trim() ?? '';
            final exName = existing['appName']?.toString().trim() ?? '';
            return (pkg.isNotEmpty && exPkg.isNotEmpty && pkg.toLowerCase() == exPkg.toLowerCase()) ||
                   (name.isNotEmpty && exName.isNotEmpty && name.toLowerCase() == exName.toLowerCase());
          });

          if (existingIdx == -1) {
            final finalSAt = (sOffer['savedAt'] as num?)?.toInt() ?? getSavedTimestampMs(sOffer['installedAt'] ?? sOffer['createdAt']);
            if (finalSAt > 0) {
              sOffer['savedAt'] = finalSAt;
              sOffer['installTimeText'] = formatInstallTime(finalSAt);
            }
            uniqueOffers.add(sOffer);
          } else {
            final existing = uniqueOffers[existingIdx];
            final int exSaved = (existing['savedAt'] as num?)?.toInt() ?? 0;
            final int curSaved = (sOffer['savedAt'] as num?)?.toInt() ?? 0;
            if (curSaved > 0 && (exSaved <= 0 || curSaved < exSaved)) {
              existing['savedAt'] = curSaved;
              existing['installTimeText'] = formatInstallTime(curSaved);
            }
          }
        }

        uniqueOffers.sort((a, b) {
          final timeA = (a['savedAt'] as num?)?.toInt() ?? 0;
          final timeB = (b['savedAt'] as num?)?.toInt() ?? 0;
          return timeB.compareTo(timeA);
        });

        // Clean up any local offers that were cleared / removed on the server
        final serverPkgs = uniqueOffers.map((o) => o['packageName']?.toString().trim().toLowerCase()).whereType<String>().toSet();
        final serverNames = uniqueOffers.map((o) => o['appName']?.toString().trim().toLowerCase()).whereType<String>().toSet();
        for (final loc in localList) {
          final pkg = loc['packageName']?.toString().trim();
          final name = loc['appName']?.toString().trim();
          final pkgLower = pkg?.toLowerCase() ?? '';
          final nameLower = name?.toLowerCase() ?? '';
          if (!serverPkgs.contains(pkgLower) && !serverNames.contains(nameLower)) {
            removeOffer(userId, pkg);
          }
        }

        final box = GetStorage();
        final int nowMsSync = DateTime.now().millisecondsSinceEpoch;
        for (final sOffer in uniqueOffers) {
          final pkg = sOffer['packageName']?.toString().trim() ?? '';
          if (pkg.isEmpty) continue;
          final serverSoId = sOffer['superOfferId']?.toString().trim() ?? '';
          if (serverSoId.isNotEmpty) {
            final locMatch = localList.firstWhere(
              (l) => (l['packageName']?.toString().trim().toLowerCase() ?? '') == pkg.toLowerCase(),
              orElse: () => <String, dynamic>{},
            );
            final locSoId = locMatch['superOfferId']?.toString().trim() ?? '';
            if (locSoId.isNotEmpty && locSoId != serverSoId) {
              box.remove('so_completed_usage_${userId}_$pkg');
              box.remove('so_skipped_usage_${userId}_$pkg');
              for (int i = 1; i <= 10; i++) {
                box.remove('so_step_cooldown_${userId}_${pkg}_$i');
                box.remove('so_step_start_${userId}_${pkg}_$i');
                box.remove('so_step_used_${userId}_${pkg}_$i');
                box.remove('so_skip_unlock_${userId}_${pkg}_$i');
              }
            }
          }

          final dynamic snapMap = sOffer['configSnapshot'];
          final dynamic stepsRaw = sOffer['allUsageSteps'] ??
              (snapMap is Map ? (snapMap['allUsageSteps'] ?? snapMap['usageSteps']) : null) ??
              sOffer['usageSteps'];
          if (stepsRaw is List) {
            for (int idx = 0; idx < stepsRaw.length; idx++) {
              final st = stepsRaw[idx];
              if (st is Map) {
                final int sNum = (st['stepNumber'] as num?)?.toInt() ??
                    int.tryParse(st['stepNumber']?.toString() ?? '') ??
                    (idx + 1);
                final String stStatus = st['status']?.toString().toLowerCase().trim() ?? '';
                final String stAdminStatus = st['adminStatus']?.toString().toLowerCase().trim() ?? '';
                final bool stDone = st['completed'] == true ||
                    st['isCompleted'] == true ||
                    stStatus == 'completed' ||
                    stStatus == 'approved';
                final bool stSkipped = stStatus == 'skipped';
                final bool stReadyToClaim = !stDone && !stSkipped && (
                    st['readyToClaim'] == true ||
                    stAdminStatus == 'in_progress' ||
                    stStatus == 'in_progress'
                );
                if (stDone) {
                  unmarkUsageStepSkipped(userId, pkg, sNum);
                  markUsageStepCompleted(userId, pkg, sNum);
                } else if (stSkipped) {
                  unmarkUsageStepCompleted(userId, pkg, sNum);
                  markUsageStepSkipped(userId, pkg, sNum);
                } else if (stReadyToClaim) {
                  unmarkUsageStepCompleted(userId, pkg, sNum);
                  unmarkUsageStepSkipped(userId, pkg, sNum);
                  setStepCooldownExpiry(userId, pkg, sNum, 0);
                  final int fullTargetSec = int.tryParse(st['targetUsageSeconds']?.toString() ?? '') ??
                      (int.tryParse(st['usageSeconds']?.toString() ?? '') != null && (int.tryParse(st['usageSeconds']?.toString() ?? '') ?? 0) > 0
                          ? int.parse(st['usageSeconds'].toString())
                          : ((int.tryParse(st['minutes']?.toString() ?? '5') ?? 5) * 60));
                  setStepUsedSeconds(userId, pkg, sNum, fullTargetSec);
                } else {
                  unmarkUsageStepCompleted(userId, pkg, sNum);
                  unmarkUsageStepSkipped(userId, pkg, sNum);
                  final int resetTs = (st['adminResetTs'] as num?)?.toInt() ??
                      int.tryParse(st['adminResetTs']?.toString() ?? '') ??
                      0;
                  if (resetTs > 0) {
                    final int lastAppliedReset = (box.read('so_step_reset_ts_${userId}_${pkg}_$sNum') as num?)?.toInt() ?? 0;
                    if (resetTs > lastAppliedReset) {
                      box.write('so_step_reset_ts_${userId}_${pkg}_$sNum', resetTs);
                      setStepUsedSeconds(userId, pkg, sNum, 0);
                      setStepStartTime(userId, pkg, sNum, 0);
                      setStepLeaveTime(userId, pkg, sNum, 0);
                      setStepSkipUnlockExpiry(userId, pkg, sNum, 0);
                    }
                  }
                  final bool stCdActive = st['isCooldownActive'] == true || st['cooldownActive'] == true;
                  final int stCdExp = (st['cooldownExpiry'] as num?)?.toInt() ??
                      int.tryParse(st['cooldownExpiry']?.toString() ?? '') ??
                      0;
                  if (stCdActive && stCdExp > nowMsSync) {
                    setStepCooldownExpiry(userId, pkg, sNum, stCdExp);
                  } else if (!stCdActive && stStatus == 'pending' && getStepCooldownExpiry(userId, pkg, sNum) > 0) {
                    setStepCooldownExpiry(userId, pkg, sNum, 0);
                  }
                }
              }
            }
          }
        }
        box.write('${_storageKey}_$userId', uniqueOffers);
        return uniqueOffers;
      }
    } catch (_) {}
    return localList;
  }

  static bool _isCheckingUninstalled = false;

  static Future<List<String>> checkAndDeductUninstalledOffers(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) async {
    final effectiveUid = userId.isNotEmpty ? userId : (FirebaseAuth.instance.currentUser?.uid ?? '');
    if (effectiveUid.isEmpty) return [];
    if (_isCheckingUninstalled) return [];
    _isCheckingUninstalled = true;

    final List<String> removedPackages = [];

    try {
      final savedOffers = getSavedOffers(effectiveUid);
      final List<String> removedAppNames = [];

      for (final offer in savedOffers) {
        final pkg = offer['packageName']?.toString().trim() ?? '';
        final appName = offer['appName']?.toString().trim() ?? 'Super Offer App';
        final soId = offer['superOfferId']?.toString().trim() ?? '';

        if (pkg.isNotEmpty) {
          if (_locallyUninstalledPackages.contains(pkg.toLowerCase())) {
            continue;
          }
          // Only check uninstallation for offers where Step 1 was actually claimed
          final bool isClaimed = offer['step1Claimed'] == true;
          if (!isClaimed) {
            continue;
          }

          // Safety delay: Offer must be at least 45 seconds old to prevent false deduction during fresh attempt setup
          final int savedAtMs = (offer['savedAt'] as num?)?.toInt() ?? 0;
          if (savedAtMs > 0 && (DateTime.now().millisecondsSinceEpoch - savedAtMs) < 45000) {
            continue;
          }

          final isInstalled = await SuperOfferNativeManager.isAppInstalled(pkg);
          if (!isInstalled) {
            _locallyUninstalledPackages.add(pkg.toLowerCase());
            if (appName.isNotEmpty) {
              _locallyUninstalledPackages.add(appName.toLowerCase());
            }

            try {
              await CloudFunctions.removeSuperOffer(
                packageName: pkg,
                appName: appName,
                userId: effectiveUid,
                superOfferId: soId,
                reason: 'uninstalled',
              );
            } catch (_) {}

            removeOffer(effectiveUid, pkg);
            removedPackages.add(pkg);
            if (!removedAppNames.contains(appName)) {
              removedAppNames.add(appName);
            }
          }
        }
      }

      // If Step 1 app was detected as installed earlier, but user uninstalled it before claiming:
      final step1 = SuperOfferStep1Screen.getSavedStep1(effectiveUid);
      if (step1 != null && step1['isInstalled'] == true) {
        final step1Pkg = step1['packageName']?.toString().trim() ?? '';
        if (step1Pkg.isNotEmpty) {
          final isInstalled = await SuperOfferNativeManager.isAppInstalled(step1Pkg);
          if (!isInstalled) {
            SuperOfferStep1Screen.saveStep1(effectiveUid, {
              ...step1,
              'isInstalled': false,
            });
          }
        }
      }

      if (removedAppNames.isNotEmpty) {
        ref.invalidate(DashboardService.userDataProvider(effectiveUid));
        ref.invalidate(superOfferVerifierProvider(effectiveUid));
        ref.invalidate(pendingOffersProvider(effectiveUid));

        if (context.mounted) {
          final namesStr = removedAppNames.join(', ');
          await CustomStatusPopup.show(
            context: context,
            type: StatusPopupType.failed,
            title: 'App Uninstalled',
            message: 'You have uninstalled $namesStr. Since the app was removed, the earned coins have been deducted from your wallet balance.',
            primaryButtonText: 'OK',
            onPrimaryTap: () {
              Navigator.pop(context);
            },
          );
        }
      }
    } catch (_) {
    } finally {
      _isCheckingUninstalled = false;
    }
    return removedPackages;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initialSaved = getSavedOffers(userId);
    final currentInitialPkg = (packageName?.trim().isNotEmpty == true)
        ? packageName!.trim()
        : (initialSaved.isNotEmpty ? (initialSaved.first['packageName']?.toString() ?? '') : '');

    final initialOffer = initialSaved.firstWhere(
      (e) => e['packageName'] == currentInitialPkg || (appName.isNotEmpty && e['appName'] == appName),
      orElse: () => initialSaved.isNotEmpty ? initialSaved.first : <String, dynamic>{},
    );

    final savedOffers = useState<List<Map<String, dynamic>>>(initialSaved);

    // Synchronize local storage if fresh initialProofStatus was passed
    if (initialProofStatus != null && initialProofStatus!.isNotEmpty && currentInitialPkg.isNotEmpty) {
      final curList = List<Map<String, dynamic>>.from(savedOffers.value);
      final itemIdx = curList.indexWhere((e) => e['packageName'] == currentInitialPkg);
      if (itemIdx != -1) {
        final updated = Map<String, dynamic>.from(curList[itemIdx]);
        if (updated['proofStatus'] != initialProofStatus) {
          updated['proofStatus'] = initialProofStatus;
          if (initialRejectionReason != null) updated['rejectionReason'] = initialRejectionReason;
          if (initialProofStatus == 'rejected') updated['proofSubmitted'] = false;
          curList[itemIdx] = updated;
          savedOffers.value = curList;
          saveOffer(userId, updated);
        }
      }
    }

    final selectedImage = useState<File?>(null);
    final isUploading = useState<bool>(false);
    final resolvedAppName = useState<String>(initialOffer['appName']?.toString() ?? appName);
    final initialInstallTimeStr = formatInstallTime(
      initialOffer['installTimeText'] ?? initialOffer['installedAt'] ?? initialOffer['savedAt'],
      savedAtMs: initialOffer['savedAt'] as int?,
    );
    final resolvedInstallTime = useState<String>(initialInstallTimeStr);

    // Track active package
    final activePkg = useState<String>(currentInitialPkg);

    // CRITICAL: Dynamically resolve the currently selected offer based on activePkg.value
    final currentPkg = activePkg.value.trim();
    final currentOffer = savedOffers.value.firstWhere(
      (e) => (currentPkg.isNotEmpty && e['packageName']?.toString().trim() == currentPkg) ||
             (resolvedAppName.value.isNotEmpty && e['appName']?.toString().trim() == resolvedAppName.value.trim()),
      orElse: () => initialOffer,
    );

    // CRITICAL: Always use the frozen configSnapshot of THIS currently selected offer!
    final dynamic offerSnapshot = currentOffer['configSnapshot'];
    final Map<String, dynamic> superOfferConfig = (offerSnapshot is Map && offerSnapshot.isNotEmpty)
        ? Map<String, dynamic>.from(offerSnapshot)
        : SplashService.superOfferConfig;

    final int activeMethod = (superOfferConfig['activeMethod'] as num?)?.toInt() ??
        (SplashService.superOfferConfig['activeMethod'] as num?)?.toInt() ??
        ((superOfferConfig['screenshotVerificationEnabled'] == false || SplashService.superOfferConfig['screenshotVerificationEnabled'] == false) ? 3 : 4);

    // Method 3 (Multi-step without screenshot) -> isScreenshotEnabled is ALWAYS FALSE!
    final bool isScreenshotEnabled = (activeMethod == 4) &&
        (superOfferConfig['screenshotVerificationEnabled'] != false) &&
        (currentOffer['isVerificationEnabled'] != false);

    final int configReward = (superOfferConfig['reward'] as num?)?.toInt() ??
        (int.tryParse(superOfferConfig['reward']?.toString() ?? '') ?? 0);
    final int splashReward = (SplashService.superOfferConfig['reward'] as num?)?.toInt() ??
        (int.tryParse(SplashService.superOfferConfig['reward']?.toString() ?? '') ?? 0);
    final int baseReward = configReward > 0 ? configReward : (splashReward > 0 ? splashReward : 5000);
    // Prioritize superOfferConfig['reward'] over stuck coins (e.g. <= 100)
    final int configuredReward = (configReward > 100)
        ? configReward
        : (splashReward > 0 ? splashReward : (configReward > 0 ? configReward : 5000));
    final int installCoins = (configuredReward > 0)
        ? configuredReward
        : ((coins > 0) ? coins : baseReward);
    final int screenshotCoins = superOfferConfig['screenshotCoins'] != null
        ? (int.tryParse(superOfferConfig['screenshotCoins'].toString()) ?? (installCoins * 0.75).round())
        : (installCoins * 0.75).round();

    final dynamic rawUsageSteps = superOfferConfig['allUsageSteps'] ??
        currentOffer['allUsageSteps'] ??
        superOfferConfig['usageSteps'];
    final List<Map<String, dynamic>> usageStepsList = [];
    if (rawUsageSteps is List && rawUsageSteps.isNotEmpty) {
      for (final st in rawUsageSteps) {
        if (st is Map) {
          final int cooldownSec = int.tryParse(st['cooldownSeconds']?.toString() ?? '') ??
              int.tryParse(st['hoursGap']?.toString() ?? '0') ??
              0;

          final String stStatus = st['status']?.toString().toLowerCase().trim() ?? '';
          final String stAdminStatus = st['adminStatus']?.toString().toLowerCase().trim() ?? '';
          final bool stDone = st['completed'] == true ||
              st['isCompleted'] == true ||
              stStatus == 'completed' ||
              stStatus == 'approved';
          final bool stSkipped = stStatus == 'skipped';
          final bool stReadyToClaim = !stDone && !stSkipped && (
              st['readyToClaim'] == true ||
              stAdminStatus == 'in_progress' ||
              stStatus == 'in_progress'
          );

          final int parsedTargetSec = int.tryParse(st['targetUsageSeconds']?.toString() ?? '') ?? 0;
          final int parsedUsageSec = int.tryParse(st['usageSeconds']?.toString() ?? '') ?? -1;
          final int fallbackMinSec = (int.tryParse(st['minutes']?.toString() ?? '5') ?? 5) * 60;
          final int usageSeconds = parsedTargetSec > 0
              ? parsedTargetSec
              : (parsedUsageSec > 0 ? parsedUsageSec : (stReadyToClaim ? fallbackMinSec : (parsedUsageSec == 0 ? 0 : fallbackMinSec)));

          usageStepsList.add({
            'stepNumber': st['stepNumber'] ?? (usageStepsList.length + 1),
            'name': st['stepName'] ?? st['name'] ?? 'Use App',
            'minutes': int.tryParse(st['minutes']?.toString() ?? '5') ?? (usageSeconds ~/ 60),
            'usageSeconds': usageSeconds,
            'coins': int.tryParse(st['coins']?.toString() ?? '0') ?? 0,
            'cooldownSeconds': stReadyToClaim ? 0 : cooldownSec,
            'hoursGap': stReadyToClaim ? 0 : cooldownSec,
            'completed': stDone,
            'skipped': stSkipped,
            'readyToClaim': stReadyToClaim,
            'isCooldownActive': stReadyToClaim ? false : (st['isCooldownActive'] == true || st['cooldownActive'] == true),
            'cooldownExpiry': stReadyToClaim
                ? 0
                : ((st['cooldownExpiry'] as num?)?.toInt() ??
                    int.tryParse(st['cooldownExpiry']?.toString() ?? '') ??
                    0),
          });
        }
      }
    }

    if (usageStepsList.isEmpty) {
      usageStepsList.addAll([
        {'stepNumber': 1, 'name': 'Use App', 'usageSeconds': 300, 'minutes': 5, 'coins': (installCoins * 0.875).round(), 'cooldownSeconds': 0, 'hoursGap': 0},
        {'stepNumber': 2, 'name': 'Use App', 'usageSeconds': 300, 'minutes': 5, 'coins': (installCoins * 0.875).round(), 'cooldownSeconds': 86400, 'hoursGap': 86400},
        {'stepNumber': 3, 'name': 'Use App', 'usageSeconds': 300, 'minutes': 5, 'coins': (installCoins * 1.5).round(), 'cooldownSeconds': 86400, 'hoursGap': 86400},
      ]);
    }

    int totalUsageCoins = 0;
    for (final st in usageStepsList) {
      totalUsageCoins += (st['coins'] as int? ?? 0);
    }

    final int totalPotentialEarnings = installCoins + (isScreenshotEnabled ? screenshotCoins : 0) + totalUsageCoins;

    final String? currentRawProof = (initialProofStatus != null && initialProofStatus!.isNotEmpty)
        ? initialProofStatus
        : currentOffer['proofStatus']?.toString();
    final bool isRawRejected = (currentRawProof == 'rejected');
    final bool isRawApproved = (currentRawProof == 'approved');
    final bool currentProofSub = currentOffer['proofSubmitted'] == true;
    final bool initialIsSubmitted = !isScreenshotEnabled ||
        (isRawApproved || (currentProofSub && !isRawRejected));

    final String initialProofStatusVal = !isScreenshotEnabled
        ? 'approved'
        : (currentRawProof != null && currentRawProof.isNotEmpty && currentRawProof != 'none' && currentRawProof != 'not_submitted'
            ? currentRawProof
            : (currentProofSub && !isRawRejected ? 'pending' : 'none'));

    final isSubmitted = useState<bool>(initialIsSubmitted);
    final proofStatus = useState<String>(initialProofStatusVal);
    final proofReason = useState<String>((initialRejectionReason != null && initialRejectionReason!.isNotEmpty)
        ? initialRejectionReason!
        : (currentOffer['rejectionReason']?.toString() ?? ''));

    final completedSteps = useState<List<int>>(getCompletedUsageSteps(userId, currentInitialPkg));
    final skippedSteps = useState<List<int>>(getSkippedUsageSteps(userId, currentInitialPkg));

    useEffect(() {
      final pkg = activePkg.value.trim();
      if (pkg.isEmpty || userId.isEmpty) return null;
      completedSteps.value = getCompletedUsageSteps(userId, pkg);
      skippedSteps.value = getSkippedUsageSteps(userId, pkg);
      return null;
    }, [userId, activePkg.value, savedOffers.value]);

    final Map<int, int> initialUsed = {};
    for (final st in usageStepsList) {
      final int sNum = (st['stepNumber'] as num?)?.toInt() ?? int.tryParse(st['stepNumber']?.toString() ?? '') ?? 0;
      initialUsed[sNum] = getStepUsedSeconds(userId, currentInitialPkg, sNum);
    }
    final stepUsedSeconds = useState<Map<int, int>>(initialUsed);

    final Map<int, int> initialCooldowns = {};
    for (int i = 0; i < usageStepsList.length; i++) {
      final stNum = usageStepsList[i]['stepNumber'] ?? (i + 1);
      final cooldownSec = (usageStepsList[i]['cooldownSeconds'] as int?) ?? (usageStepsList[i]['hoursGap'] as int? ?? 0);
      int expiry = getStepCooldownExpiry(userId, currentInitialPkg, stNum);
      final int serverExp = (usageStepsList[i]['cooldownExpiry'] as int?) ?? 0;
      if (usageStepsList[i]['isCooldownActive'] == true && serverExp > expiry) {
        expiry = serverExp;
        setStepCooldownExpiry(userId, currentInitialPkg, stNum, expiry);
      }
      if (i == 0 && expiry == 0 && cooldownSec > 0 && (!isScreenshotEnabled || initialProofStatus == 'approved') && usageStepsList[i]['completed'] != true && usageStepsList[i]['skipped'] != true && !completedSteps.value.contains(stNum) && !skippedSteps.value.contains(stNum)) {
        final savedAtMs = getSavedTimestampMs(currentOffer['proofReviewedAt'] ?? currentOffer['savedAt'] ?? currentOffer['installedAt']);
        final baseTimeMs = savedAtMs > 0 ? savedAtMs : DateTime.now().millisecondsSinceEpoch;
        expiry = baseTimeMs + (cooldownSec * 1000);
        setStepCooldownExpiry(userId, currentInitialPkg, stNum, expiry);
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      if (expiry > now) {
        initialCooldowns[stNum] = ((expiry - now) / 1000).ceil();
      }
    }
    final cooldownRemainingMap = useState<Map<int, int>>(initialCooldowns);
    final Map<int, int> initialSkipRemaining = {};
    for (int i = 0; i < usageStepsList.length; i++) {
      final int stNum = (usageStepsList[i]['stepNumber'] as num?)?.toInt() ??
          int.tryParse(usageStepsList[i]['stepNumber']?.toString() ?? '') ??
          (i + 1);
      final int skipExp = getStepSkipUnlockExpiry(userId, currentInitialPkg, stNum);
      final int now = DateTime.now().millisecondsSinceEpoch;
      if (skipExp > now) {
        initialSkipRemaining[stNum] = ((skipExp - now) / 1000).ceil();
      }
    }
    final skipRemainingMap = useState<Map<int, int>>(initialSkipRemaining);
    final isClaimingUsage = useState<bool>(false);
    final isNextOfferLoading = useState<bool>(false);
    final lastLaunchTime = useRef<int?>(null);

    // Check & update app usage duration
    final updateAppUsage = useCallback(() async {
      final pkg = activePkg.value.trim();
      final bool isProofApproved = !isScreenshotEnabled || (proofStatus.value == 'approved');
      if (pkg.isEmpty || userId.isEmpty || !isProofApproved) return;

      final activeIdx = usageStepsList.indexWhere((s) {
        final int sNum = (s['stepNumber'] as num?)?.toInt() ?? int.tryParse(s['stepNumber']?.toString() ?? '') ?? 0;
        return s['completed'] != true &&
            s['skipped'] != true &&
            !completedSteps.value.contains(sNum) &&
            !skippedSteps.value.contains(sNum);
      });
      if (activeIdx == -1) return;

      final int activeStepNum = (usageStepsList[activeIdx]['stepNumber'] as num?)?.toInt() ??
          int.tryParse(usageStepsList[activeIdx]['stepNumber']?.toString() ?? '') ??
          (activeIdx + 1);
      final targetSec = (usageStepsList[activeIdx]['usageSeconds'] as int?) ??
          ((usageStepsList[activeIdx]['minutes'] as int? ?? 5) * 60);

      if (usageStepsList[activeIdx]['readyToClaim'] == true) {
        final curMap = Map<int, int>.from(stepUsedSeconds.value);
        if ((curMap[activeStepNum] ?? 0) < targetSec) {
          curMap[activeStepNum] = targetSec;
          stepUsedSeconds.value = curMap;
          setStepUsedSeconds(userId, pkg, activeStepNum, targetSec);
        }
        return;
      }

      final bool isPermRequired = SuperOfferNativeManager.isPermissionRequired();
      if (isPermRequired) {
        // 🔒 PERMISSION ON (CURRENT METHOD 100% UNTOUCHED)
        final hasPerm = await SuperOfferNativeManager.checkUsagePermission();
        if (!hasPerm) return;

        int stepStartMs = getStepStartTime(userId, pkg, activeStepNum);
        if (stepStartMs <= 0) {
          stepStartMs = DateTime.now().millisecondsSinceEpoch;
          setStepStartTime(userId, pkg, activeStepNum, stepStartMs);
        }

        final durationSec = await SuperOfferNativeManager.getAppUsageDuration(pkg, stepStartMs);
        final curMap = Map<int, int>.from(stepUsedSeconds.value);
        final currentUsed = durationSec.clamp(0, targetSec);

        if (currentUsed != (curMap[activeStepNum] ?? 0)) {
          curMap[activeStepNum] = currentUsed;
          stepUsedSeconds.value = curMap;
          setStepUsedSeconds(userId, pkg, activeStepNum, currentUsed);
        }
      } else {
        // 🚀 PERMISSION OFF FLOW:
        // Counts elapsed time outside Game Dost across app restarts, even without Open App click!
        int? leaveTime = lastLaunchTime.value;
        if (leaveTime == null || leaveTime <= 0) {
          leaveTime = getStepLeaveTime(userId, pkg, activeStepNum);
        }
        if (leaveTime > 0) {
          final now = DateTime.now().millisecondsSinceEpoch;
          final elapsedSec = ((now - leaveTime) / 1000).floor();
          if (elapsedSec > 0) {
            final curMap = Map<int, int>.from(stepUsedSeconds.value);
            final prevUsed = curMap[activeStepNum] ?? getStepUsedSeconds(userId, pkg, activeStepNum);
            final newUsed = (prevUsed + elapsedSec).clamp(0, targetSec);
            curMap[activeStepNum] = newUsed;
            stepUsedSeconds.value = curMap;
            setStepUsedSeconds(userId, pkg, activeStepNum, newUsed);
          }
          lastLaunchTime.value = null; // Paused while inside Game Dost
          setStepLeaveTime(userId, pkg, activeStepNum, 0);
        }
      }
    }, [activePkg.value, userId, proofStatus.value, completedSteps.value, skippedSteps.value, usageStepsList, isScreenshotEnabled]);

    final checkProofStatus = useCallback(() async {
      if (!isScreenshotEnabled) {
        proofStatus.value = 'approved';
        return;
      }
      final pkg = activePkg.value.trim();
      if (pkg.isEmpty || userId.isEmpty) return;
      try {
        final res = await CloudFunctions.getSuperOfferProofStatus(
          packageName: pkg,
          userId: userId,
          superOfferId: currentOffer['superOfferId']?.toString() ?? '',
        );

        // 🔒 RACE CONDITION GUARD: If user switched tabs to another app while waiting for this network call,
        // NEVER update UI state (proofStatus, isSubmitted, proofReason) with this old package's response!
        if (activePkg.value.trim() != pkg) {
          if (res['success'] == true && res['status'] != null) {
            final s = res['status'].toString();
            if (s != 'none' && s != 'not_submitted') {
              final isSub = (s == 'approved' || s == 'pending');
              final curList = List<Map<String, dynamic>>.from(savedOffers.value);
              final itemIdx = curList.indexWhere((e) => e['packageName'] == pkg);
              if (itemIdx != -1) {
                final updated = Map<String, dynamic>.from(curList[itemIdx]);
                updated['proofStatus'] = s;
                updated['proofSubmitted'] = isSub;
                if (s == 'rejected') {
                  updated['rejectionReason'] = res['proof']?['rejectionReason']?.toString() ?? '';
                }
                curList[itemIdx] = updated;
                savedOffers.value = curList;
                saveOffer(userId, updated);
              }
            }
          }
          return;
        }

        if (res['success'] == true && res['status'] != null) {
          final s = res['status'].toString();

          // 🔒 LOCAL SUBMISSION GUARD: If user already submitted proof locally,
          // never downgrade to 'none' or 'not_submitted' due to backend index latency!
          final localSaved = getSavedOffers(userId);
          final localItem = localSaved.firstWhere(
            (e) => (e['packageName']?.toString().toLowerCase().trim() == pkg.toLowerCase()),
            orElse: () => <String, dynamic>{},
          );
          final bool isLocallySubmitted = localItem['proofSubmitted'] == true ||
              localItem['proofStatus'] == 'pending' ||
              localItem['proofStatus'] == 'approved';

          if (isLocallySubmitted && (s == 'none' || s == 'not_submitted')) {
            proofStatus.value = 'pending';
            isSubmitted.value = true;
            return;
          }

          proofStatus.value = s;
          final isSub = (s == 'approved' || s == 'pending');
          isSubmitted.value = isSub;
          if (s == 'rejected') {
            proofReason.value = res['proof']?['rejectionReason']?.toString() ?? '';
          }

          // Update saved offer in storage & memory for this specific package purely from backend response
          final curList = List<Map<String, dynamic>>.from(savedOffers.value);
          final itemIdx = curList.indexWhere((e) => e['packageName'] == pkg);
          if (itemIdx != -1) {
            final updated = Map<String, dynamic>.from(curList[itemIdx]);
            if (!isLocallySubmitted || (s != 'none' && s != 'not_submitted')) {
              updated['proofStatus'] = s;
              updated['proofSubmitted'] = isSub;
              if (s == 'rejected') {
                updated['rejectionReason'] = res['proof']?['rejectionReason']?.toString() ?? '';
              }
              curList[itemIdx] = updated;
              savedOffers.value = curList;
              saveOffer(userId, updated);
            }
          }

          if (proofStatus.value == 'approved') {
            final firstCooldown = usageStepsList.isNotEmpty ? (usageStepsList[0]['cooldownSeconds'] as int? ?? (usageStepsList[0]['hoursGap'] as int? ?? 0)) : 0;
            if (firstCooldown > 0 && !completedSteps.value.contains(1) && !skippedSteps.value.contains(1)) {
              final existingExp = getStepCooldownExpiry(userId, pkg, 1);
              if (existingExp == 0) {
                final revAtMs = getSavedTimestampMs(res['proof']?['reviewedAt'] ?? res['proof']?['updatedAt'] ?? res['proof']?['createdAt']);
                final baseTimeMs = revAtMs > 0 ? revAtMs : DateTime.now().millisecondsSinceEpoch;
                setStepCooldownExpiry(userId, pkg, 1, baseTimeMs + (firstCooldown * 1000));
              }
            }
            if (usageStepsList.isEmpty) {
              SuperOfferWidget.setOfferUnlocked(userId, false);
              SuperOfferWidget.recordClaimTs(userId);
            }
            ref.invalidate(DashboardService.userDataProvider(userId));
          }
        }
      } catch (_) {}
    }, [activePkg.value, userId, usageStepsList, isScreenshotEnabled, currentOffer]);

    // Resumed lifecycle listener: check uninstalled offers and query usage when returning to Game Dost!
    useOnAppLifecycleStateChange((previous, current) async {
      final bool isPermRequired = SuperOfferNativeManager.isPermissionRequired();
      if (current == AppLifecycleState.paused || current == AppLifecycleState.inactive || current == AppLifecycleState.hidden) {
        if (!isPermRequired && activePkg.value.trim().isNotEmpty) {
          final activeIdx = usageStepsList.indexWhere((s) {
            final int sNum = (s['stepNumber'] as num?)?.toInt() ?? int.tryParse(s['stepNumber']?.toString() ?? '') ?? 0;
            return s['completed'] != true &&
                s['skipped'] != true &&
                !completedSteps.value.contains(sNum) &&
                !skippedSteps.value.contains(sNum);
          });
          if (activeIdx != -1) {
            final int activeStepNum = (usageStepsList[activeIdx]['stepNumber'] as num?)?.toInt() ??
                int.tryParse(usageStepsList[activeIdx]['stepNumber']?.toString() ?? '') ??
                (activeIdx + 1);
            final existing = getStepLeaveTime(userId, activePkg.value.trim(), activeStepNum);
            if (existing <= 0) {
              final now = DateTime.now().millisecondsSinceEpoch;
              lastLaunchTime.value = now;
              setStepLeaveTime(userId, activePkg.value.trim(), activeStepNum, now);
            }
          }
        }
      } else if (current == AppLifecycleState.resumed) {
        final synced = await syncSavedOffers(userId);
        if (context.mounted && synced.isNotEmpty) {
          savedOffers.value = List<Map<String, dynamic>>.from(synced);
          final pkgNow = activePkg.value.trim();
          if (pkgNow.isNotEmpty) {
            final Map<int, int> refreshedUsed = {};
            for (final st in usageStepsList) {
              final int sNum = (st['stepNumber'] as num?)?.toInt() ?? int.tryParse(st['stepNumber']?.toString() ?? '') ?? 0;
              if (sNum > 0) {
                refreshedUsed[sNum] = getStepUsedSeconds(userId, pkgNow, sNum);
              }
            }
            stepUsedSeconds.value = refreshedUsed;
          }
        }
        await updateAppUsage();
        if (context.mounted) {
          final removed = await checkAndDeductUninstalledOffers(context, ref, userId);
          if (removed.isNotEmpty && context.mounted) {
            final updatedOffers = getSavedOffers(userId);
            savedOffers.value = updatedOffers;
            if (updatedOffers.isEmpty) {
              Navigator.pop(context);
              return;
            }
            if (removed.contains(activePkg.value)) {
              activePkg.value = updatedOffers.first['packageName']?.toString() ?? '';
              resolvedAppName.value = updatedOffers.first['appName']?.toString() ?? appName;
            }
          }
        }
      }
    });

    // Preload next offer interstitial ad in background
    useEffect(() {
      AdManager().preloadInterstitial();
      return null;
    }, const []);

    // 1. Dedicated 1-second smooth countdown ticker for all cooldowns
    useEffect(() {
      void updateCooldowns() {
        final pkg = activePkg.value.trim();
        if (pkg.isEmpty) return;

        final Map<int, int> newCooldowns = {};
        final Map<int, int> newSkipRemaining = {};
        final now = DateTime.now().millisecondsSinceEpoch;
        for (int i = 0; i < usageStepsList.length; i++) {
          final int stNum = (usageStepsList[i]['stepNumber'] as num?)?.toInt() ??
              int.tryParse(usageStepsList[i]['stepNumber']?.toString() ?? '') ??
              (i + 1);
          final int expiry = getStepCooldownExpiry(userId, pkg, stNum);
          if (expiry > now) {
            newCooldowns[stNum] = ((expiry - now) / 1000).ceil();
          }
          final int skipExp = getStepSkipUnlockExpiry(userId, pkg, stNum);
          if (skipExp > now) {
            newSkipRemaining[stNum] = ((skipExp - now) / 1000).ceil();
          }
        }
        cooldownRemainingMap.value = newCooldowns;
        skipRemainingMap.value = newSkipRemaining;

        final currentOffer = savedOffers.value.firstWhere(
          (e) => (e['packageName']?.toString().toLowerCase() == pkg.toLowerCase()),
          orElse: () => <String, dynamic>{},
        );
        if (currentOffer.isNotEmpty) {
          final sAt = (currentOffer['savedAt'] as num?)?.toInt() ?? 0;
          if (sAt > 0) {
            final updatedStr = formatInstallTime(sAt);
            if (resolvedInstallTime.value != updatedStr) {
              resolvedInstallTime.value = updatedStr;
            }
          }
        }
      }

      // Run immediately on activePkg switch with zero delay
      updateCooldowns();

      final timer = Timer.periodic(const Duration(seconds: 1), (_) => updateCooldowns());
      return () => timer.cancel();
    }, [activePkg.value, userId, usageStepsList]);

    // 2. Separate background poller for native app usage
    useEffect(() {
      updateAppUsage();
      final usageTimer = Timer.periodic(const Duration(seconds: 3), (_) {
        updateAppUsage();
        if (isScreenshotEnabled && proofStatus.value == 'pending') {
          checkProofStatus();
        }
      });
      return () => usageTimer.cancel();
    }, [activePkg.value, userId, proofStatus.value, completedSteps.value, skippedSteps.value, updateAppUsage, checkProofStatus, isScreenshotEnabled]);

    void refreshList() {
      savedOffers.value = getSavedOffers(userId);
    }

    useEffect(() {
      Future.microtask(() async {
        if (!context.mounted) return;
        final removed = await checkAndDeductUninstalledOffers(context, ref, userId);
        if (removed.isNotEmpty && context.mounted) {
          final updatedOffers = getSavedOffers(userId);
          savedOffers.value = updatedOffers;
          if (updatedOffers.isEmpty) {
            Navigator.pop(context);
            return;
          }
          if (removed.contains(activePkg.value)) {
            activePkg.value = updatedOffers.first['packageName']?.toString() ?? '';
            resolvedAppName.value = updatedOffers.first['appName']?.toString() ?? appName;
          }
        }
      });
      syncSavedOffers(userId).then((synced) {
        if (synced.isEmpty && context.mounted) {
          savedOffers.value = [];
          Navigator.pop(context);
          return;
        }
        final initialPkg = (packageName?.trim().isNotEmpty == true)
            ? packageName!.trim()
            : (activePkg.value.trim().isNotEmpty
                ? activePkg.value.trim()
                : (synced.isNotEmpty ? synced.first['packageName']?.toString() ?? '' : ''));

        final sortedList = List<Map<String, dynamic>>.from(synced);
        if (initialPkg.isNotEmpty) {
          final targetIdx = sortedList.indexWhere((e) => e['packageName'] == initialPkg);
          if (targetIdx > 0) {
            final item = sortedList.removeAt(targetIdx);
            sortedList.insert(0, item);
          }
        }

        savedOffers.value = sortedList;
        if (activePkg.value.isEmpty && initialPkg.isNotEmpty) {
          activePkg.value = initialPkg;
        }

        final currentPkg = activePkg.value.isNotEmpty ? activePkg.value : initialPkg;
        final currentOffer = sortedList.firstWhere(
          (e) => e['packageName'] == currentPkg,
          orElse: () => sortedList.isNotEmpty ? sortedList.first : <String, dynamic>{},
        );
        if (currentOffer.isNotEmpty) {
          resolvedAppName.value = currentOffer['appName']?.toString() ?? appName;
          final rawTime = currentOffer['installTimeText'] ?? currentOffer['installedAt'] ?? currentOffer['savedAt'];
          resolvedInstallTime.value = formatInstallTime(rawTime, savedAtMs: currentOffer['savedAt'] as int?);

          // Check if user already submitted proof locally for currentPkg
          final localSaved = getSavedOffers(userId);
          final currentOfferSoId = currentOffer['superOfferId']?.toString().trim() ?? '';
          final localItem = localSaved.firstWhere(
            (e) {
              final eSoId = e['superOfferId']?.toString().trim() ?? '';
              if (currentOfferSoId.isNotEmpty && eSoId.isNotEmpty) {
                return eSoId == currentOfferSoId;
              }
              return (e['packageName']?.toString().toLowerCase().trim() == currentPkg.toLowerCase());
            },
            orElse: () => <String, dynamic>{},
          );
          final bool isLocallySub = (localItem['proofSubmitted'] == true ||
                  localItem['proofStatus'] == 'pending' ||
                  localItem['proofStatus'] == 'approved') &&
              (currentOfferSoId.isEmpty || localItem['superOfferId'] == currentOfferSoId || localItem['superOfferId'] == null);

          final syncedStatus = currentOffer['proofStatus']?.toString();
          if (syncedStatus == 'rejected') {
            proofStatus.value = 'rejected';
            isSubmitted.value = false;
          } else if (syncedStatus == 'approved') {
            proofStatus.value = 'approved';
            isSubmitted.value = true;
          } else if (syncedStatus == 'pending' || currentOffer['proofSubmitted'] == true || isLocallySub) {
            proofStatus.value = 'pending';
            isSubmitted.value = true;
          } else if (syncedStatus != null && syncedStatus.isNotEmpty && syncedStatus != 'none' && syncedStatus != 'not_submitted') {
            proofStatus.value = syncedStatus;
            isSubmitted.value = (syncedStatus == 'approved' || syncedStatus == 'pending');
          } else if (!isScreenshotEnabled) {
            proofStatus.value = 'approved';
            isSubmitted.value = true;
          } else {
            proofStatus.value = 'not_submitted';
            isSubmitted.value = false;
          }
          final syncedReason = currentOffer['rejectionReason']?.toString();
          if (syncedReason != null && syncedReason.isNotEmpty) {
            proofReason.value = syncedReason;
          }

          final dynamic freshStepsRaw = currentOffer['allUsageSteps'] ??
              (currentOffer['configSnapshot'] is Map ? (currentOffer['configSnapshot']['allUsageSteps'] ?? currentOffer['configSnapshot']['usageSteps']) : null) ??
              currentOffer['usageSteps'];
          if (freshStepsRaw is List && freshStepsRaw.isNotEmpty) {
            final Map<int, int> refreshedUsed = Map<int, int>.from(stepUsedSeconds.value);
            for (int sIdx = 0; sIdx < freshStepsRaw.length; sIdx++) {
              final stMap = freshStepsRaw[sIdx];
              if (stMap is Map) {
                final int sNum = (stMap['stepNumber'] as num?)?.toInt() ??
                    int.tryParse(stMap['stepNumber']?.toString() ?? '') ??
                    (sIdx + 1);
                refreshedUsed[sNum] = getStepUsedSeconds(userId, currentPkg, sNum);
              }
            }
            stepUsedSeconds.value = refreshedUsed;

            final dynamic firstFresh = freshStepsRaw[0];
            final bool firstReady = firstFresh is Map && (firstFresh['readyToClaim'] == true || firstFresh['adminStatus'] == 'in_progress');
            final int firstCooldown = firstFresh is Map
                ? (firstReady ? 0 : (int.tryParse(firstFresh['cooldownSeconds']?.toString() ?? '') ?? int.tryParse(firstFresh['hoursGap']?.toString() ?? '0') ?? 0))
                : 0;
            if ((!isScreenshotEnabled || proofStatus.value == 'approved') && firstCooldown > 0 && !completedSteps.value.contains(1) && !skippedSteps.value.contains(1)) {
              final existingExp = getStepCooldownExpiry(userId, currentPkg, 1);
              if (existingExp == 0) {
                final revAtMs = getSavedTimestampMs(currentOffer['proofReviewedAt'] ?? currentOffer['savedAt'] ?? currentOffer['installedAt']);
                final baseTimeMs = revAtMs > 0 ? revAtMs : DateTime.now().millisecondsSinceEpoch;
                setStepCooldownExpiry(userId, currentPkg, 1, baseTimeMs + (firstCooldown * 1000));
              }
            }
          }
        }
        if (isScreenshotEnabled) {
          checkProofStatus();
        }
      });
      return null;
    }, [userId]);

    useEffect(() {
      final initialPkg = packageName?.trim() ?? '';
      if (initialPkg.isNotEmpty) {
        // Fetch actual install timestamp from device first!
        SuperOfferNativeManager.getInstallTime(initialPkg).then((timeMs) {
          final existingOffer = getSavedOffers(userId).firstWhere(
            (e) => (e['packageName']?.toString().toLowerCase() == initialPkg.toLowerCase()),
            orElse: () => <String, dynamic>{},
          );
          final existingSavedAt = (existingOffer['savedAt'] as num?)?.toInt() ?? 0;
          final int actualInstallMs = (timeMs > 0)
              ? timeMs
              : (existingSavedAt > 0 ? existingSavedAt : DateTime.now().millisecondsSinceEpoch);

          final timeStr = formatInstallTime(actualInstallMs);
          resolvedInstallTime.value = timeStr;
          saveOffer(userId, {
            'packageName': initialPkg,
            'appName': resolvedAppName.value,
            'coins': installCoins,
            'installTimeText': timeStr,
            'savedAt': actualInstallMs,
          });
          refreshList();
        });

        // Fetch actual installed app name from device
        SuperOfferNativeManager.getAppName(initialPkg).then((name) {
          if (name != null && name.isNotEmpty) {
            resolvedAppName.value = name;
            saveOffer(userId, {
              'packageName': initialPkg,
              'appName': name,
              'coins': installCoins,
            });
            refreshList();
          }
        });
      } else if (savedOffers.value.isNotEmpty) {
        final first = savedOffers.value.first;
        activePkg.value = first['packageName']?.toString() ?? '';
        resolvedAppName.value = first['appName']?.toString() ?? appName;
        final rawTime = first['installTimeText'] ?? first['installedAt'] ?? first['savedAt'];
        resolvedInstallTime.value = formatInstallTime(rawTime, savedAtMs: first['savedAt'] as int?);
      }
      return null;
    }, [packageName]);

    useEffect(() {
      for (final offer in savedOffers.value) {
        final p = offer['packageName']?.toString() ?? '';
        if (p.isNotEmpty) {
          SuperOfferNativeManager.getInstallTime(p).then((timeMs) {
            if (timeMs > 0) {
              final formatted = formatInstallTime(timeMs);
              offer['installTimeText'] = formatted;
              offer['savedAt'] = timeMs;
              if (activePkg.value == p) {
                resolvedInstallTime.value = formatted;
              }
            }
          });
          SuperOfferNativeManager.getAppName(p).then((name) {
            if (name != null && name.isNotEmpty) {
              offer['appName'] = name;
              if (activePkg.value == p) {
                resolvedAppName.value = name;
              }
            }
          });
        }
      }
      return null;
    }, [savedOffers.value.length]);

    Future<void> pickImage() async {
      try {
        final picker = ImagePicker();
        final pickedFile = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1080,
          maxHeight: 1920,
          imageQuality: 65,
        );

        if (pickedFile != null) {
          selectedImage.value = File(pickedFile.path);
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to select image from gallery.')),
          );
        }
      }
    }

    Future<void> submitProof() async {
      if (selectedImage.value == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select a screenshot proof first.')),
        );
        return;
      }
      isUploading.value = true;
      try {
        final imageBytes = await selectedImage.value!.readAsBytes();
        final base64Image = 'data:image/jpeg;base64,${base64Encode(imageBytes)}';

        final String effectiveSoId = (currentOffer['superOfferId']?.toString() ?? superOfferConfig['superOfferId']?.toString() ?? '').trim();
        final res = await CloudFunctions.submitSuperOfferScreenshot(
          userId: userId,
          packageName: activePkg.value,
          appName: resolvedAppName.value,
          imageUrl: base64Image,
          superOfferId: effectiveSoId,
          coins: screenshotCoins,
        );
        final bool success = res['success'] == true;

        await checkProofStatus();

        if (success || proofStatus.value == 'pending') {
          isSubmitted.value = true;
          proofStatus.value = 'pending';
          final int existingInstallMs = (currentOffer['savedAt'] as num?)?.toInt() ?? 0;
          saveOffer(userId, {
            'packageName': activePkg.value,
            'appName': resolvedAppName.value,
            'coins': installCoins,
            'superOfferId': effectiveSoId,
            if (existingInstallMs > 0) 'savedAt': existingInstallMs,
            'installTimeText': resolvedInstallTime.value,
            'step1Claimed': true,
            'proofSubmitted': true,
            'proofStatus': 'pending',
          });
          // Screenshot proof submitted: Reset isOfferUnlocked to false so user can unlock next offer
          SuperOfferWidget.setOfferUnlocked(userId, false);
          SuperOfferStep1Screen.clearStep1(userId);
          refreshList();
          ref.invalidate(DashboardService.userDataProvider(userId));
          ref.invalidate(superOfferVerifierProvider(userId));
          ref.invalidate(pendingOffersProvider(userId));
          SuperOfferStep2ListScreen.syncSavedOffers(userId);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                backgroundColor: Color(0xFF16A34A),
                content: Text('Screenshot proof submitted successfully! Under review.'),
              ),
            );
          }
        } else {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Failed to submit proof. Please try again.')),
            );
          }
        }
      } catch (e) {
        await checkProofStatus();
        if (proofStatus.value == 'pending') {
          isSubmitted.value = true;
          final int existingInstallMs = (currentOffer['savedAt'] as num?)?.toInt() ?? 0;
          saveOffer(userId, {
            'packageName': activePkg.value,
            'appName': resolvedAppName.value,
            'coins': installCoins,
            if (existingInstallMs > 0) 'savedAt': existingInstallMs,
            'installTimeText': resolvedInstallTime.value,
            'step1Claimed': true,
            'proofSubmitted': true,
            'proofStatus': 'pending',
          });
          TrackMyUserService.triggerDynamicEvent(
            screen: 'super_offer',
            action: 'step2_proof_submitted',
          );
          // Screenshot proof submitted: Reset isOfferUnlocked to false so user can unlock next offer
          SuperOfferWidget.setOfferUnlocked(userId, false);
          SuperOfferStep1Screen.clearStep1(userId);
          refreshList();
          ref.invalidate(DashboardService.userDataProvider(userId));
          ref.invalidate(superOfferVerifierProvider(userId));
          ref.invalidate(pendingOffersProvider(userId));
          SuperOfferStep2ListScreen.syncSavedOffers(userId);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                backgroundColor: Color(0xFF16A34A),
                content: Text('Screenshot proof submitted successfully! Under review.'),
              ),
            );
          }
        } else if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to submit proof. Please try again.')),
          );
        }
      } finally {
        isUploading.value = false;
      }
    }

    void showRemoveDialog(BuildContext context) {
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24.r),
            side: BorderSide(
              color: const Color(0xFFEF4444).withValues(alpha: 0.3),
              width: 1.2,
            ),
          ),
          backgroundColor: Colors.white,
          child: Padding(
            padding: EdgeInsets.all(22.w),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52.w,
                  height: 52.w,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFFCA5A5),
                      width: 1.2,
                    ),
                  ),
                  child: Icon(
                    Icons.delete_outline_rounded,
                    color: const Color(0xFFEF4444),
                    size: 26.sp,
                  ),
                ),
                SizedBox(height: 14.h),
                Text(
                  'Remove Offer?',
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF451010),
                    fontSize: 18.sp,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 8.h),
                Text(
                  'Are you sure you want to remove "${resolvedAppName.value}" from your offers list?',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF6B6A75),
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w400,
                    height: 1.4,
                  ),
                ),
                SizedBox(height: 22.h),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.pop(ctx),
                        child: Container(
                          height: 44.h,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAF6F0),
                            borderRadius: BorderRadius.circular(14.r),
                          ),
                          child: Text(
                            'CANCEL',
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF6B6A75),
                              fontSize: 13.5.sp,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: GestureDetector(
                        onTap: () async {
                          HapticFeedback.mediumImpact();
                          
                          // Show progress indicator
                          BuildContext? loadingCtx;
                          showDialog(
                            context: context,
                            barrierDismissible: false,
                            builder: (c) {
                              loadingCtx = c;
                              return const Center(
                                child: CircularProgressIndicator(
                                  color: Color(0xFF451010),
                                ),
                              );
                            },
                          );

                          try {
                            final currentOffer = savedOffers.value.firstWhere(
                              (o) => (o['packageName'] ?? '') == activePkg.value,
                              orElse: () => <String, dynamic>{},
                            );
                            final soId = currentOffer['superOfferId']?.toString() ?? '';
                            final offerActiveMethod = (currentOffer['configSnapshot']?['activeMethod'] as num?)?.toInt() ?? 4;
                            await CloudFunctions.logSuperOfferActivity(
                              packageName: activePkg.value,
                              appName: resolvedAppName.value,
                              stepType: 'removed',
                              status: 'removed',
                              superOfferId: soId,
                              activeMethod: offerActiveMethod,
                            );
                            SuperOfferWidget.setOfferUnlocked(userId, false);
                            SuperOfferStep1Screen.clearStep1(userId);
                            removeOffer(userId, activePkg.value);
                            ref.invalidate(DashboardService.userDataProvider(userId));
                            ref.invalidate(superOfferVerifierProvider(userId));
                            ref.invalidate(pendingOffersProvider(userId));
                          } catch (_) {}

                          if (loadingCtx != null && loadingCtx!.mounted) {
                            Navigator.pop(loadingCtx!);
                          }
                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                          }
                          if (context.mounted) {
                            Navigator.pop(context);
                          }
                          
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                backgroundColor: Color(0xFFEF4444),
                                content: Text('Offer removed from list.'),
                              ),
                            );
                          }
                        },
                        child: Container(
                          height: 44.h,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFFF87171),
                                Color(0xFFEF4444),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(14.r),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Text(
                            'REMOVE',
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white,
                              fontSize: 13.5.sp,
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
        ),
      );
    }

    final hasPendingOffer = (packageName != null && packageName!.isNotEmpty) || savedOffers.value.isNotEmpty;

    final tutorialUrl = SplashService.superOfferConfig['tutorialUrl']?.toString() ?? '';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
      ),
      child: PopScope(
        canPop: true,
        onPopInvokedWithResult: (didPop, result) {
          if (!isScreenshotEnabled || isSubmitted.value || proofStatus.value == 'pending') {
            SuperOfferWidget.setOfferUnlocked(userId, false);
          }
          ref.invalidate(pendingOffersProvider(userId));
          ref.invalidate(superOfferVerifierProvider(userId));
          ref.invalidate(DashboardService.userDataProvider(userId));
          SuperOfferStep2ListScreen.syncSavedOffers(userId);
        },
        child: Scaffold(
          backgroundColor: const Color(0xFFFAF6F0),
          body: SafeArea(
            child: Column(
              children: [
                // 1. TOP APP BAR
                Padding(
                  padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 12.h),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          if (!isScreenshotEnabled || isSubmitted.value || proofStatus.value == 'pending') {
                            SuperOfferWidget.setOfferUnlocked(userId, false);
                          }
                          ref.invalidate(pendingOffersProvider(userId));
                          ref.invalidate(superOfferVerifierProvider(userId));
                          ref.invalidate(DashboardService.userDataProvider(userId));
                          SuperOfferStep2ListScreen.syncSavedOffers(userId);
                          Navigator.pop(context);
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
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Pending Offers',
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF451010),
                              fontSize: 18.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                          SizedBox(height: 1.h),
                          Text(
                            'Total Pending: ${savedOffers.value.length}',
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF451010),
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      if (tutorialUrl.isNotEmpty) ...[
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            LaunchUrl.inApp(url: tutorialUrl, context: context);
                          },
                          child: Container(
                            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20.r),
                              border: Border.all(
                                color: const Color(0xFFFAF6F0),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.play_circle_fill_rounded,
                                  color: const Color(0xFFEF4444),
                                  size: 16.sp,
                                ),
                                SizedBox(width: 6.w),
                                Text(
                                  'Watch Tutorial',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF6B6A75),
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

              // 2. MAIN CONTENT
              if (!hasPendingOffer)
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 32.w),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 76.w,
                            height: 76.w,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFAF6F0),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFFFCC00).withValues(alpha: 0.6),
                                width: 1.5,
                              ),
                            ),
                            child: Icon(
                              Icons.checklist_rounded,
                              color: const Color(0xFF451010),
                              size: 38.sp,
                            ),
                          ),
                          SizedBox(height: 16.h),
                          Text(
                            'No Pending Offers',
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF451010),
                              fontSize: 18.sp,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 6.h),
                          Text(
                            'You do not have any pending offers right now. Complete super offers to see your active tasks here!',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF6B6A75),
                              fontSize: 13.sp,
                              fontWeight: FontWeight.w400,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 6.h),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // WARNING BANNER: DO NOT UNINSTALL APPS
                        Container(
                          width: double.infinity,
                          margin: EdgeInsets.only(bottom: 12.h),
                          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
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
                                size: 22.sp,
                              ),
                              SizedBox(width: 10.w),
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

                        // TOP APP HEADER CARD (WARM BUTTER-YELLOW)
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF8E1),
                            borderRadius: BorderRadius.circular(22.r),
                            border: Border.all(
                              color: const Color(0xFFFFCC00),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 48.w,
                                height: 48.w,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFAF6F0),
                                  borderRadius: BorderRadius.circular(14.r),
                                  border: Border.all(
                                    color: const Color(0xFFEDE6DA),
                                    width: 1,
                                  ),
                                ),
                                child: Center(
                                  child: Icon(
                                    Icons.card_giftcard_rounded,
                                    color: const Color(0xFF451010),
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
                                      resolvedAppName.value,
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF451010),
                                        fontSize: 16.5.sp,
                                        fontWeight: FontWeight.w800,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    SizedBox(height: 4.h),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.access_time_rounded,
                                          color: const Color(0xFF451010),
                                          size: 13.sp,
                                        ),
                                        SizedBox(width: 4.w),
                                        Text(
                                          resolvedInstallTime.value,
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFF6B6A75),
                                            fontSize: 12.sp,
                                            fontWeight: FontWeight.w600,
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

                        // REWARDS SECTION HEADER
                        Row(
                          children: [
                            Icon(
                              Icons.emoji_events_rounded,
                              color: const Color(0xFF451010),
                              size: 18.sp,
                            ),
                            SizedBox(width: 6.w),
                            Text(
                              'REWARDS',
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF451010),
                                fontSize: 13.5.sp,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),

                        SizedBox(height: 12.h),

                        // CARD 1: INSTALL APP (WHITE THEME - APPROVED)
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(20.r),
                            border: Border.all(
                              color: const Color(0xFF86EFAC),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF10B981).withValues(alpha: 0.04),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 42.w,
                                height: 42.w,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFDCFCE7),
                                  shape: BoxShape.circle,
                                ),
                                child: const Center(
                                  child: Icon(
                                    Icons.check_circle_rounded,
                                    color: Color(0xFF15803D),
                                    size: 24,
                                  ),
                                ),
                              ),
                              SizedBox(width: 12.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Install App',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF451010),
                                        fontSize: 15.5.sp,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(height: 2.h),
                                    Text(
                                      'Install app and use it for a couple of minutes.',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF6B6A75),
                                        fontSize: 11.5.sp,
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(width: 8.w),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Image.asset(
                                        'assets/icons/money.png',
                                        width: 13.w,
                                        height: 13.w,
                                        fit: BoxFit.contain,
                                      ),
                                      SizedBox(width: 4.w),
                                      Text(
                                        '$installCoins Coins',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF451010),
                                          fontSize: 13.5.sp,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: 4.h),
                                  Container(
                                    padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDCFCE7),
                                      borderRadius: BorderRadius.circular(8.r),
                                      border: Border.all(
                                        color: const Color(0xFFA7F3D0),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Text(
                                      'Done',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF15803D),
                                        fontSize: 10.5.sp,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        if (isScreenshotEnabled) ...[
                          SizedBox(height: 12.h),

                          // CARD 2: SCREENSHOT (GREEN THEME IF APPROVED, PURPLE ACCENT IF NOT)
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.all(16.w),
                            decoration: BoxDecoration(
                              color: proofStatus.value == 'approved'
                                  ? const Color(0xFFF0FDF4)
                                  : const Color(0xFFFAF6F0),
                              borderRadius: BorderRadius.circular(20.r),
                              border: Border.all(
                                color: proofStatus.value == 'approved'
                                    ? const Color(0xFF86EFAC)
                                    : const Color(0xFFEDE6DA),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: proofStatus.value == 'approved'
                                      ? const Color(0xFF10B981).withValues(alpha: 0.04)
                                      : const Color(0xFF0F172A).withValues(alpha: 0.04),
                                  blurRadius: 14,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 42.w,
                                      height: 42.w,
                                      decoration: BoxDecoration(
                                        color: proofStatus.value == 'approved'
                                            ? const Color(0xFFDCFCE7)
                                            : const Color(0xFFFAF6F0),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Center(
                                        child: Icon(
                                          proofStatus.value == 'approved'
                                              ? Icons.check_circle_rounded
                                              : Icons.camera_alt_rounded,
                                          color: proofStatus.value == 'approved'
                                              ? const Color(0xFF15803D)
                                              : const Color(0xFF451010),
                                          size: proofStatus.value == 'approved' ? 24 : 22,
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: 12.w),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Upload Screenshot',
                                            style: GoogleFonts.plusJakartaSans(
                                              color: const Color(0xFF451010),
                                              fontSize: 15.5.sp,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          SizedBox(height: 2.h),
                                          Text(
                                            'Sign up in the app & take a screenshot and upload it.',
                                            style: GoogleFonts.plusJakartaSans(
                                              color: const Color(0xFF6B6A75),
                                              fontSize: 11.5.sp,
                                              fontWeight: FontWeight.w400,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(width: 8.w),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Image.asset(
                                              'assets/icons/money.png',
                                              width: 13.w,
                                              height: 13.w,
                                              fit: BoxFit.contain,
                                            ),
                                            SizedBox(width: 4.w),
                                            Text(
                                              '$screenshotCoins Coins',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFF451010),
                                                fontSize: 13.5.sp,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (proofStatus.value == 'pending' || (isSubmitted.value && proofStatus.value != 'rejected' && proofStatus.value != 'approved')) ...[
                                          SizedBox(height: 4.h),
                                          Container(
                                            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFEF3C7),
                                              borderRadius: BorderRadius.circular(6.r),
                                              border: Border.all(color: const Color(0xFFFDE68A), width: 0.8),
                                            ),
                                            child: Text(
                                              'Pending',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFFB45309),
                                                fontSize: 11.sp,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ] else if (proofStatus.value == 'approved') ...[
                                          SizedBox(height: 4.h),
                                          Container(
                                            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFDCFCE7),
                                              borderRadius: BorderRadius.circular(6.r),
                                              border: Border.all(color: const Color(0xFFA7F3D0), width: 0.8),
                                            ),
                                            child: Text(
                                              'Done',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFF15803D),
                                                fontSize: 11.sp,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ] else if (proofStatus.value == 'rejected') ...[
                                          SizedBox(height: 4.h),
                                          Container(
                                            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFEE2E2),
                                              borderRadius: BorderRadius.circular(6.r),
                                              border: Border.all(color: const Color(0xFFFECACA), width: 0.8),
                                            ),
                                            child: Text(
                                              'Rejected',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFFB91C1C),
                                                fontSize: 11.sp,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),

                                if (proofStatus.value != 'approved') ...[
                                  Padding(
                                    padding: EdgeInsets.symmetric(vertical: 14.h),
                                    child: const Divider(color: Color(0xFFFAF6F0), height: 1),
                                  ),
                                  if (proofStatus.value == 'pending' || (isSubmitted.value && proofStatus.value != 'rejected' && proofStatus.value != 'approved')) ...[
                                    Container(
                                      width: double.infinity,
                                      padding: EdgeInsets.all(14.w),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF3C7),
                                        borderRadius: BorderRadius.circular(14.r),
                                        border: Border.all(color: const Color(0xFFFDE68A), width: 1.2),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(Icons.access_time_rounded, color: const Color(0xFFB45309), size: 18.sp),
                                              SizedBox(width: 8.w),
                                              Text(
                                                'Pending Review',
                                                style: GoogleFonts.plusJakartaSans(
                                                  color: const Color(0xFFB45309),
                                                  fontSize: 14.sp,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ),
                                          SizedBox(height: 6.h),
                                          Text(
                                            'Your Screenshot is under admin review, coins will be awarded after approval.',
                                            style: GoogleFonts.plusJakartaSans(
                                              color: const Color(0xFF78350F),
                                              fontSize: 12.sp,
                                              fontWeight: FontWeight.w500,
                                              height: 1.4,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ] else ...[
                                    if (proofStatus.value == 'rejected') ...[
                                      Container(
                                        width: double.infinity,
                                        margin: EdgeInsets.only(bottom: 14.h),
                                        padding: EdgeInsets.all(12.w),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFEE2E2),
                                          borderRadius: BorderRadius.circular(12.r),
                                          border: Border.all(color: const Color(0xFFFECACA), width: 1.2),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Icon(Icons.cancel_rounded, color: const Color(0xFFB91C1C), size: 16.sp),
                                                SizedBox(width: 6.w),
                                                Text(
                                                  'Proof Rejected',
                                                  style: GoogleFonts.plusJakartaSans(
                                                    color: const Color(0xFFB91C1C),
                                                    fontSize: 13.sp,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (proofReason.value.isNotEmpty) ...[
                                              SizedBox(height: 4.h),
                                              () {
                                                String displayReason = proofReason.value;
                                                final lower = displayReason.toLowerCase();
                                                if (lower.contains('launch') || lower.contains('not clear') || lower.contains('clear')) {
                                                  displayReason = 'Invalid screenshot. Please re-upload a valid screenshot.';
                                                }
                                                return Text(
                                                  'Reason: $displayReason',
                                                  style: GoogleFonts.plusJakartaSans(
                                                    color: const Color(0xFF991B1B),
                                                    fontSize: 11.5.sp,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                );
                                              }(),
                                            ],
                                            SizedBox(height: 4.h),
                                            Text(
                                              'Please upload a valid screenshot proof below to submit again.',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFF7F1D1D),
                                                fontSize: 11.sp,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    Text(
                                      '1: Sign up in the app or Register in the app.\n2: Or if it is a game, play the game until level 3.\n3: Take a screenshot of the installed app\'s profile section or level section and upload it.',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF6B6A75),
                                        fontSize: 12.sp,
                                        fontWeight: FontWeight.w500,
                                        height: 1.45,
                                      ),
                                    ),
                                    SizedBox(height: 14.h),
                                    // UPLOAD BOX
                                    GestureDetector(
                                      onTap: pickImage,
                                      child: Container(
                                        width: double.infinity,
                                        padding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 16.w),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFFDF9),
                                          borderRadius: BorderRadius.circular(16.r),
                                          border: Border.all(
                                            color: const Color(0xFFEDE6DA),
                                            width: 1.5,
                                          ),
                                        ),
                                        child: selectedImage.value != null
                                            ? Column(
                                                children: [
                                                  ClipRRect(
                                                    borderRadius: BorderRadius.circular(10.r),
                                                    child: Image.file(
                                                      selectedImage.value!,
                                                      height: 80.h,
                                                      width: double.infinity,
                                                      fit: BoxFit.cover,
                                                    ),
                                                  ),
                                                  SizedBox(height: 6.h),
                                                  Row(
                                                    mainAxisAlignment: MainAxisAlignment.center,
                                                    children: [
                                                      Icon(
                                                        Icons.change_circle_outlined,
                                                        color: const Color(0xFF451010),
                                                        size: 16.sp,
                                                      ),
                                                      SizedBox(width: 6.w),
                                                      Text(
                                                        'Tap to change screenshot',
                                                        style: GoogleFonts.plusJakartaSans(
                                                          color: const Color(0xFF451010),
                                                          fontSize: 12.sp,
                                                          fontWeight: FontWeight.w700,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              )
                                            : Column(
                                                children: [
                                                  Container(
                                                    width: 36.w,
                                                    height: 36.w,
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFFAF6F0),
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                        color: const Color(0xFFEDE6DA),
                                                        width: 1.2,
                                                      ),
                                                    ),
                                                    child: Center(
                                                      child: Icon(
                                                        Icons.add_photo_alternate_rounded,
                                                        color: const Color(0xFF451010),
                                                        size: 20.sp,
                                                      ),
                                                    ),
                                                  ),
                                                  SizedBox(height: 6.h),
                                                  Text(
                                                    'Select Screenshot',
                                                    style: GoogleFonts.plusJakartaSans(
                                                      color: const Color(0xFF451010),
                                                      fontSize: 13.5.sp,
                                                      fontWeight: FontWeight.w800,
                                                    ),
                                                  ),
                                                  SizedBox(height: 2.h),
                                                  Text(
                                                    'Upload proof that you installed & completed task',
                                                    textAlign: TextAlign.center,
                                                    style: GoogleFonts.plusJakartaSans(
                                                      color: const Color(0xFF6B6A75),
                                                      fontSize: 11.sp,
                                                      fontWeight: FontWeight.w500,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                      ),
                                    ),
                                    SizedBox(height: 14.h),
                                    // WARNING BANNER
                                    Container(
                                      padding: EdgeInsets.all(10.w),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF2F2),
                                        borderRadius: BorderRadius.circular(10.r),
                                        border: Border.all(
                                          color: const Color(0xFFFEE2E2),
                                          width: 1,
                                        ),
                                      ),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Icon(
                                            Icons.warning_amber_rounded,
                                            color: const Color(0xFFEF4444),
                                            size: 16.sp,
                                          ),
                                          SizedBox(width: 6.w),
                                          Expanded(
                                            child: Text(
                                              'Note: Admins verify all submissions manually. Submitting fake, edited, or incorrect screenshots will lead to permanent account suspension!',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFF991B1B),
                                                fontSize: 11.sp,
                                                fontWeight: FontWeight.w600,
                                                height: 1.3,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(height: 14.h),
                                    // SUBMIT PROOF BUTTON
                                    GestureDetector(
                                      onTap: isUploading.value ? null : submitProof,
                                      child: Container(
                                        height: 44.h,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF451010),
                                          borderRadius: BorderRadius.circular(14.r),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFF451010).withValues(alpha: 0.2),
                                              blurRadius: 10,
                                              offset: const Offset(0, 3),
                                            ),
                                          ],
                                        ),
                                        child: Center(
                                          child: isUploading.value
                                              ? SizedBox(
                                                  width: 20.w,
                                                  height: 20.w,
                                                  child: const CircularProgressIndicator(
                                                    strokeWidth: 2.5,
                                                    color: Colors.white,
                                                  ),
                                                )
                                              : Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons.file_upload_outlined,
                                                      color: Colors.white,
                                                      size: 18.sp,
                                                    ),
                                                    SizedBox(width: 6.w),
                                                    Text(
                                                      proofStatus.value == 'rejected' ? 'Re-upload Screenshot Proof' : 'Submit Proof',
                                                      style: GoogleFonts.plusJakartaSans(
                                                        color: Colors.white,
                                                        fontSize: 14.sp,
                                                        fontWeight: FontWeight.w800,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                        ],

                        SizedBox(height: 12.h),

                        // DYNAMIC APP USAGE MULTI-STEP CARDS
                        ...usageStepsList.asMap().entries.map((entry) {
                          final int idx = entry.key;
                          final step = entry.value;
                          final int stepNumber = (step['stepNumber'] as num?)?.toInt() ??
                              int.tryParse(step['stepNumber']?.toString() ?? '') ??
                              (idx + 1);
                          final int targetSec = (step['usageSeconds'] as int?) ??
                              ((step['minutes'] as int? ?? 5) * 60);
                          final int stepMins = (step['minutes'] as int?) ?? (targetSec ~/ 60);
                          final bool isReadyToClaimStep = step['readyToClaim'] == true;
                          final int rawUsedSec = stepUsedSeconds.value[stepNumber] ?? getStepUsedSeconds(userId, activePkg.value, stepNumber);
                          final int usedSec = isReadyToClaimStep ? targetSec : rawUsedSec;
                          final isCompleted = (step['completed'] == true) || completedSteps.value.contains(stepNumber);
                          final isSkipped = (step['skipped'] == true) || skippedSteps.value.contains(stepNumber);
                          final isDone = isCompleted || isSkipped;

                          int cooldownRem = isReadyToClaimStep ? 0 : (cooldownRemainingMap.value[stepNumber] ?? 0);
                          if (!isReadyToClaimStep && cooldownRem <= 0 && !isDone) {
                            final int localExp = getStepCooldownExpiry(userId, activePkg.value, stepNumber);
                            final int serverExp = (step['isCooldownActive'] == true)
                                ? ((step['cooldownExpiry'] as int?) ?? 0)
                                : 0;
                            final int exp = serverExp > localExp ? serverExp : localExp;
                            final n = DateTime.now().millisecondsSinceEpoch;
                            if (exp > n) {
                              cooldownRem = ((exp - n) / 1000).ceil();
                            }
                          }
                          final isCooldown = cooldownRem > 0 && !isDone && !isReadyToClaimStep;

                          // Check if all prior usage steps are completed or skipped
                          bool priorStepsDone = true;
                          for (int i = 0; i < idx; i++) {
                            final prevSt = usageStepsList[i];
                            final int pNum = (prevSt['stepNumber'] as num?)?.toInt() ??
                                int.tryParse(prevSt['stepNumber']?.toString() ?? '') ??
                                (i + 1);
                            final bool prevDone = (prevSt['completed'] == true) ||
                                (prevSt['skipped'] == true) ||
                                completedSteps.value.contains(pNum) ||
                                skippedSteps.value.contains(pNum);
                            if (!prevDone) {
                              priorStepsDone = false;
                              break;
                            }
                          }

                          final bool isProofApproved = !isScreenshotEnabled || (proofStatus.value == 'approved');
                          final bool isActive = isProofApproved && (priorStepsDone || isReadyToClaimStep) && !isDone && !isCooldown;

                          int skipRemainingSec = 0;
                          if (isActive && usedSec < targetSec) {
                            final String curPkg = activePkg.value.trim();
                            int skipExp = getStepSkipUnlockExpiry(userId, curPkg, stepNumber);
                            final int nowMs = DateTime.now().millisecondsSinceEpoch;
                            if (skipExp <= 0 && curPkg.isNotEmpty && userId.isNotEmpty) {
                              skipExp = nowMs + (_skipCountdownDurationSec * 1000);
                              setStepSkipUnlockExpiry(userId, curPkg, stepNumber, skipExp);
                            }
                            final int mappedRem = skipRemainingMap.value[stepNumber] ?? 0;
                            if (mappedRem > 0) {
                              skipRemainingSec = mappedRem;
                            } else if (skipExp > nowMs) {
                              skipRemainingSec = ((skipExp - nowMs) / 1000).ceil();
                            }
                          }

                          return Padding(
                            padding: EdgeInsets.only(bottom: 12.h),
                            child: _buildUsageStepCard(
                              context: context,
                              step: step,
                              stepIndex: idx,
                              isCompleted: isCompleted,
                              isSkipped: isSkipped,
                              isActive: isActive,
                              isCooldown: isCooldown,
                              cooldownRemainingSec: cooldownRem,
                              skipRemainingSec: skipRemainingSec,
                              usedSeconds: usedSec,
                              targetSeconds: targetSec,
                              isClaiming: isClaimingUsage.value,
                              onOpenApp: () async {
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
                                  final now = DateTime.now().millisecondsSinceEpoch;
                                  lastLaunchTime.value = now;
                                  setStepLeaveTime(userId, pkg, stepNumber, now);
                                  int stepStartMs = getStepStartTime(userId, pkg, stepNumber);
                                  if (stepStartMs <= 0) {
                                    stepStartMs = DateTime.now().millisecondsSinceEpoch;
                                    setStepStartTime(userId, pkg, stepNumber, stepStartMs);
                                  }
                                  final bool launched = await SuperOfferNativeManager.launchApp(pkg);
                                  if (!launched) {
                                    if (context.mounted) {
                                      await CustomStatusPopup.show(
                                        context: context,
                                        type: StatusPopupType.failed,
                                        title: 'App Uninstalled',
                                        message: 'Oops! It looks like you have uninstalled this app. Since the app is deleted, you cannot continue this task, and the remaining rewards will be missed.',
                                        primaryButtonText: 'OK',
                                        onPrimaryTap: () async {
                                          HapticFeedback.mediumImpact();
                                          Navigator.pop(context); // Close the popup
                                          
                                          // Show a progress indicator
                                          BuildContext? dialogContext;
                                          if (context.mounted) {
                                            showDialog(
                                              context: context,
                                              barrierDismissible: false,
                                              builder: (ctx) {
                                                dialogContext = ctx;
                                                return const Center(
                                                  child: CircularProgressIndicator(
                                                    color: Color(0xFF451010),
                                                  ),
                                                );
                                              },
                                            );
                                          }

                                          try {
                                            // 1. Mark status as 'uninstalled' on the backend
                                            final currentOffer = savedOffers.value.firstWhere(
                                              (o) => (o['packageName'] ?? '') == pkg,
                                              orElse: () => <String, dynamic>{},
                                            );
                                            final soId = currentOffer['superOfferId']?.toString() ?? '';
                                            final offerActiveMethod = (currentOffer['configSnapshot']?['activeMethod'] as num?)?.toInt() ?? 4;
                                            await CloudFunctions.logSuperOfferActivity(
                                              packageName: pkg,
                                              appName: resolvedAppName.value,
                                              stepType: 'uninstalled',
                                              status: 'uninstalled',
                                              superOfferId: soId,
                                              activeMethod: offerActiveMethod,
                                            );
                                            
                                            // 2. Remove the offer from local storage
                                            SuperOfferWidget.setOfferUnlocked(userId, false);
                                            SuperOfferStep1Screen.clearStep1(userId);
                                            removeOffer(userId, pkg);

                                            // 3. Invalidate providers to force main screen to reload
                                            ref.invalidate(DashboardService.userDataProvider(userId));
                                            ref.invalidate(superOfferVerifierProvider(userId));
                                            ref.invalidate(pendingOffersProvider(userId));
                                          } catch (_) {}
                                          
                                          // Close progress indicator and pop Task Progress screen safely
                                          if (dialogContext != null && dialogContext!.mounted) {
                                            Navigator.pop(dialogContext!); // Close loading dialog
                                          }
                                          if (context.mounted) {
                                            Navigator.pop(context); // Pop Task Progress Screen
                                          }
                                        },
                                      );
                                    }
                                  }
                                }
                              },
                              onSkip: () async {
                                if (skipRemainingSec > 0) return;
                                final stCoins = step['coins'] as int? ?? 0;
                                await CustomStatusPopup.show(
                                  context: context,
                                  type: StatusPopupType.warning,
                                  title: 'Skip This Step?',
                                  message: 'If you skip this step, you will miss the reward of 🪙 $stCoins Coins. Are you sure you want to skip and move directly to the next step?',
                                  primaryButtonText: 'CANCEL',
                                  primaryButtonColor: const Color(0xFF6B6A75),
                                  onPrimaryTap: () {
                                    Navigator.pop(context);
                                  },
                                  secondaryButtonText: 'SKIP',
                                  onSecondaryTap: () async {
                                    Navigator.pop(context);
                                    if (isClaimingUsage.value) return;
                                    isClaimingUsage.value = true;
                                    try {
                                      final pkg = activePkg.value.trim();
                                      final stName = step['name']?.toString() ?? 'Use App';
                                      final int effectiveStepNum = stepNumber;

                                      final String effectiveSoId = (currentOffer['superOfferId']?.toString() ?? superOfferConfig['superOfferId']?.toString() ?? '').trim();
                                      await CloudFunctions.skipSuperOfferUsageStep(
                                        packageName: pkg,
                                        appName: resolvedAppName.value,
                                        stepNumber: effectiveStepNum,
                                        stepName: stName,
                                        userId: userId,
                                        superOfferId: effectiveSoId,
                                      );

                                      markUsageStepSkipped(userId, pkg, stepNumber);
                                      skippedSteps.value = getSkippedUsageSteps(userId, pkg);

                                      // Cooldown for next step
                                      if (idx + 1 < usageStepsList.length) {
                                        final nextStep = usageStepsList[idx + 1];
                                        final nextStNum = nextStep['stepNumber'] ?? (idx + 2);
                                        setStepStartTime(userId, pkg, nextStNum, DateTime.now().millisecondsSinceEpoch);
                                        final nextCooldownSec = nextStep['cooldownSeconds'] as int? ?? (nextStep['hoursGap'] as int? ?? 0);
                                        if (nextCooldownSec > 0) {
                                          final expiryMs = DateTime.now().millisecondsSinceEpoch + (nextCooldownSec * 1000);
                                          setStepCooldownExpiry(userId, pkg, nextStNum, expiryMs);
                                          final newCooldowns = Map<int, int>.from(cooldownRemainingMap.value);
                                          newCooldowns[nextStNum] = nextCooldownSec;
                                          cooldownRemainingMap.value = newCooldowns;
                                        }
                                      } else {
                                        SuperOfferWidget.setOfferUnlocked(userId, false);
                                        SuperOfferWidget.recordClaimTs(userId);
                                      }

                                      ref.invalidate(DashboardService.userDataProvider(userId));
                                      ref.invalidate(pendingOffersProvider(userId));

                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                            backgroundColor: Color(0xFFE11D48),
                                            content: Text('Step skipped (0 Coins reward). Next step unlocked.'),
                                          ),
                                        );
                                      }
                                    } catch (_) {
                                    } finally {
                                      isClaimingUsage.value = false;
                                    }
                                  },
                                );
                              },
                              onClaim: () async {
                                if (isClaimingUsage.value) return;
                                isClaimingUsage.value = true;
                                try {
                                  final pkg = activePkg.value.trim();
                                  final stCoins = step['coins'] as int? ?? 0;
                                  final stName = step['name']?.toString() ?? 'Use App';
                                  final int effectiveStepNum = stepNumber;

                                  final String effectiveSoId = (currentOffer['superOfferId']?.toString() ?? superOfferConfig['superOfferId']?.toString() ?? '').trim();
                                  final res = await CloudFunctions.claimSuperOfferUsageStep(
                                    packageName: pkg,
                                    appName: resolvedAppName.value,
                                    stepNumber: effectiveStepNum,
                                    stepName: stName,
                                    coins: stCoins,
                                    usageMinutes: stepMins,
                                    userId: userId,
                                    superOfferId: effectiveSoId,
                                  );
                                  final bool success = res['success'] == true;

                                  if (success) {
                                    TrackMyUserService.triggerDynamicEvent(
                                      screen: 'super_offer',
                                      action: 'step2_task_completed',
                                    );
                                    markUsageStepCompleted(userId, pkg, stepNumber);
                                    completedSteps.value = getCompletedUsageSteps(userId, pkg);

                                    // Cooldown for next step
                                    if (idx + 1 < usageStepsList.length) {
                                      final nextStep = usageStepsList[idx + 1];
                                      final nextStNum = nextStep['stepNumber'] ?? (idx + 2);
                                      setStepStartTime(userId, pkg, nextStNum, DateTime.now().millisecondsSinceEpoch);
                                      final nextCooldownSec = nextStep['cooldownSeconds'] as int? ?? (nextStep['hoursGap'] as int? ?? 0);
                                      if (nextCooldownSec > 0) {
                                        final expiryMs = DateTime.now().millisecondsSinceEpoch + (nextCooldownSec * 1000);
                                        setStepCooldownExpiry(userId, pkg, nextStNum, expiryMs);
                                        final newCooldowns = Map<int, int>.from(cooldownRemainingMap.value);
                                        newCooldowns[nextStNum] = nextCooldownSec;
                                        cooldownRemainingMap.value = newCooldowns;
                                      }
                                    } else {
                                      TrackMyUserService.triggerDynamicEvent(
                                        screen: 'super_offer',
                                        action: 'step2_all_steps_completed',
                                      );
                                      SuperOfferWidget.setOfferUnlocked(userId, false);
                                      SuperOfferWidget.recordClaimTs(userId);
                                    }

                                    ref.invalidate(DashboardService.userDataProvider(userId));
                                    ref.invalidate(pendingOffersProvider(userId));

                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          backgroundColor: const Color(0xFF16A34A),
                                          content: Row(
                                            children: [
                                              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                                              SizedBox(width: 8.w),
                                              Expanded(
                                                child: Text(
                                                  'Awesome! +$stCoins Coins added to your wallet! 🎉',
                                                  style: GoogleFonts.plusJakartaSans(color: Colors.white, fontWeight: FontWeight.w700),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    }
                                  } else {
                                    final errorMsg = res['message']?.toString() ?? 'Unable to collect coins right now. Please try again.';
                                    if (errorMsg.toLowerCase().contains('already been claimed')) {
                                      markUsageStepCompleted(userId, pkg, stepNumber);
                                      completedSteps.value = getCompletedUsageSteps(userId, pkg);
                                      final refreshed = await syncSavedOffers(userId);
                                      if (refreshed.isNotEmpty) {
                                        savedOffers.value = refreshed;
                                      }
                                      ref.invalidate(DashboardService.userDataProvider(userId));
                                      ref.invalidate(pendingOffersProvider(userId));
                                    } else if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          backgroundColor: const Color(0xFFEF4444),
                                          content: Text(errorMsg),
                                        ),
                                      );
                                    }
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        backgroundColor: const Color(0xFFEF4444),
                                        content: Text('Failed to claim coins: $e'),
                                      ),
                                    );
                                  }
                                } finally {
                                  isClaimingUsage.value = false;
                                }
                              },
                            ),
                          );
                        }),

                        SizedBox(height: 20.h),

                        // TOTAL POTENTIAL EARNINGS CARD (WHITE THEME)
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF631818), Color(0xFF451010)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(20.r),
                            border: Border.all(
                              color: const Color(0xFFFFCC00),
                              width: 1.4,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF451010).withValues(alpha: 0.25),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              Text(
                                'Total Reward',
                                style: GoogleFonts.plusJakartaSans(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  fontSize: 13.sp,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              SizedBox(height: 6.h),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Image.asset(
                                    'assets/icons/money.png',
                                    width: 18.w,
                                    height: 18.w,
                                    fit: BoxFit.contain,
                                  ),
                                  SizedBox(width: 8.w),
                                  Text(
                                    '$totalPotentialEarnings Coins',
                                    style: GoogleFonts.plusJakartaSans(
                                      color: Colors.white,
                                      fontSize: 20.sp,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        SizedBox(height: 16.h),

                        if ((!isScreenshotEnabled || proofStatus.value == 'approved') &&
                            usageStepsList.isNotEmpty &&
                            usageStepsList.every((s) {
                              final sNum = s['stepNumber'] ?? 1;
                              return (s['completed'] == true) ||
                                  (s['skipped'] == true) ||
                                  completedSteps.value.contains(sNum) ||
                                  skippedSteps.value.contains(sNum);
                            })) ...[
                          // NEXT OFFER BUTTON (VIBRANT PREMIUM GREEN GRADIENT)
                          GestureDetector(
                            onTap: () async {
                              if (isNextOfferLoading.value) return;
                              HapticFeedback.mediumImpact();
                              isNextOfferLoading.value = true;
                              try {
                                final pkg = activePkg.value.trim();
                                await AdManager().showInterstitialAd(
                                  onClosed: () async {
                                    if (pkg.isNotEmpty) {
                                      removeOffer(userId, pkg);
                                    }
                                    SuperOfferWidget.setOfferUnlocked(userId, false);
                                    SuperOfferStep1Screen.clearStep1(userId);
                                    ref.invalidate(DashboardService.userDataProvider(userId));
                                    ref.invalidate(superOfferVerifierProvider(userId));
                                    ref.invalidate(pendingOffersProvider(userId));
                                    if (context.mounted) {
                                      Navigator.pop(context);
                                    }
                                  },
                                );
                              } catch (_) {
                                final pkg = activePkg.value.trim();
                                if (pkg.isNotEmpty) {
                                  removeOffer(userId, pkg);
                                }
                                SuperOfferWidget.setOfferUnlocked(userId, false);
                                SuperOfferStep1Screen.clearStep1(userId);
                                ref.invalidate(DashboardService.userDataProvider(userId));
                                ref.invalidate(superOfferVerifierProvider(userId));
                                ref.invalidate(pendingOffersProvider(userId));
                                if (context.mounted) {
                                  Navigator.pop(context);
                                }
                              } finally {
                                if (context.mounted) {
                                  isNextOfferLoading.value = false;
                                }
                              }
                            },
                            child: Container(
                              height: 48.h,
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
                                child: isNextOfferLoading.value
                                    ? SizedBox(
                                        width: 18.w,
                                        height: 18.w,
                                        child: const CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Next Offer',
                                            style: GoogleFonts.plusJakartaSans(
                                              color: Colors.white,
                                              fontSize: 15.sp,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.3,
                                            ),
                                          ),
                                          SizedBox(width: 6.w),
                                          Icon(
                                            Icons.arrow_forward_rounded,
                                            color: Colors.white,
                                            size: 16.sp,
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ] else ...[
                          // REMOVE OFFER BUTTON (WHITE WITH RED BORDER)
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              showRemoveDialog(context);
                            },
                            child: Container(
                              height: 48.h,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(16.r),
                                border: Border.all(
                                  color: const Color(0xFFFEE2E2),
                                  width: 1.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFEF4444).withValues(alpha: 0.04),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: Text(
                                  'Remove Offer',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFFE11D48),
                                    fontSize: 14.sp,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],

                        SizedBox(height: 24.h),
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

  Widget _buildUsageStepCard({
    required BuildContext context,
    required Map<String, dynamic> step,
    required int stepIndex,
    required bool isCompleted,
    required bool isSkipped,
    required bool isActive,
    required bool isCooldown,
    required int cooldownRemainingSec,
    int skipRemainingSec = 0,
    required int usedSeconds,
    required int targetSeconds,
    required bool isClaiming,
    required VoidCallback onOpenApp,
    required VoidCallback onSkip,
    required VoidCallback onClaim,
  }) {
    final stepCoins = step['coins'] as int? ?? 0;

    final String usageTargetText = targetSeconds >= 60 && targetSeconds % 60 == 0
        ? '${targetSeconds ~/ 60} mins'
        : (targetSeconds >= 60 ? '${(targetSeconds / 60).toStringAsFixed(1)} mins' : '${targetSeconds}s');

    final String usageTargetLongText = targetSeconds >= 60 && targetSeconds % 60 == 0
        ? '${targetSeconds ~/ 60} minutes'
        : (targetSeconds >= 60 ? '${(targetSeconds / 60).toStringAsFixed(1)} minutes' : '$targetSeconds seconds');

    final bool canClaim = usedSeconds >= targetSeconds;
    final String baseTitle = 'Use App';

    if (isSkipped) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(color: const Color(0xFFFEE2E2), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFEF4444).withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 42.w,
              height: 42.w,
              decoration: const BoxDecoration(
                color: Color(0xFFFEE2E2),
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Icon(Icons.skip_next_rounded, color: Color(0xFFB91C1C), size: 24),
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    baseTitle,
                    style: GoogleFonts.plusJakartaSans(
                      color: const Color(0xFF451010),
                      fontSize: 15.5.sp,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    'Usage Skipped',
                    style: GoogleFonts.plusJakartaSans(
                      color: const Color(0xFFB91C1C),
                      fontSize: 11.5.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(8.r),
                border: Border.all(color: const Color(0xFFFECACA), width: 0.8),
              ),
              child: Text(
                'SKIPPED (0 🪙)',
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFFB91C1C),
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (isCompleted) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(color: const Color(0xFF86EFAC), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF10B981).withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 42.w,
              height: 42.w,
              decoration: const BoxDecoration(
                color: Color(0xFFDCFCE7),
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Icon(Icons.check_circle_rounded, color: Color(0xFF15803D), size: 24),
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    baseTitle,
                    style: GoogleFonts.plusJakartaSans(
                      color: const Color(0xFF451010),
                      fontSize: 15.5.sp,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    'Use app for $usageTargetLongText',
                    style: GoogleFonts.plusJakartaSans(
                      color: const Color(0xFF6B6A75),
                      fontSize: 11.5.sp,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 8.w),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/icons/money.png',
                      width: 13.w,
                      height: 13.w,
                      fit: BoxFit.contain,
                    ),
                    SizedBox(width: 4.w),
                    Text(
                      '$stepCoins Coins',
                      style: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF451010),
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 4.h),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(6.r),
                    border: Border.all(color: const Color(0xFFA7F3D0), width: 0.8),
                  ),
                  child: Text(
                    'Done',
                    style: GoogleFonts.plusJakartaSans(
                      color: const Color(0xFF15803D),
                      fontSize: 10.5.sp,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (isCooldown) {
      String formatRemaining(int sec) {
        if (sec < 60) return '$sec sec';
        if (sec < 3600) return '${(sec / 60).ceil()} mins';
        return '${(sec / 3600).toStringAsFixed(1)} hrs';
      }

      return Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(color: const Color(0xFFFEF3C7), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 42.w,
              height: 42.w,
              decoration: const BoxDecoration(
                color: Color(0xFFFEF3C7),
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Icon(Icons.hourglass_top_rounded, color: Color(0xFFB45309), size: 20),
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    baseTitle,
                    style: GoogleFonts.plusJakartaSans(
                      color: const Color(0xFF451010),
                      fontSize: 15.5.sp,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    'Unlocks in ${formatRemaining(cooldownRemainingSec)}',
                    style: GoogleFonts.plusJakartaSans(
                      color: const Color(0xFFB45309),
                      fontSize: 11.5.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/icons/money.png',
                  width: 13.w,
                  height: 13.w,
                  fit: BoxFit.contain,
                ),
                SizedBox(width: 4.w),
                Text(
                  '$stepCoins Coins',
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF451010),
                    fontSize: 13.5.sp,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (!isActive) {
      return _buildLockedCard(baseTitle, 'Use app for $usageTargetText', stepCoins);
    }

    // ACTIVE STEP
    final double progress = targetSeconds > 0 ? (usedSeconds / targetSeconds).clamp(0.0, 1.0) : 0.0;

    String formatTime(int sec) {
      final m = (sec ~/ 60).toString().padLeft(2, '0');
      final s = (sec % 60).toString().padLeft(2, '0');
      return '$m:$s';
    }

    // Dynamic Step Themes (Rainbow palette)
    final List<_StepTheme> stepThemes = [
      _StepTheme(
        primaryColor: const Color(0xFF451010), // Warm Charcoal
        lightBgColor: const Color(0xFFFAF6F0),
        buttonGradient: const [Color(0xFF631818), Color(0xFF451010)],
        badgeBorder: const Color(0xFFEDE6DA),
      ),
      _StepTheme(
        primaryColor: const Color(0xFF2563EB), // Blue
        lightBgColor: const Color(0xFFEFF6FF),
        buttonGradient: const [Color(0xFF60A5FA), Color(0xFF2563EB)],
        badgeBorder: const Color(0xFF93C5FD),
      ),
      _StepTheme(
        primaryColor: const Color(0xFFEA580C), // Orange
        lightBgColor: const Color(0xFFFFF7ED),
        buttonGradient: const [Color(0xFFFDBA74), Color(0xFFEA580C)],
        badgeBorder: const Color(0xFFFFD9B3),
      ),
      _StepTheme(
        primaryColor: const Color(0xFFDB2777), // Pink
        lightBgColor: const Color(0xFFFFF1F2),
        buttonGradient: const [Color(0xFFF472B6), Color(0xFFDB2777)],
        badgeBorder: const Color(0xFFFBCFE8),
      ),
      _StepTheme(
        primaryColor: const Color(0xFF0F766E), // Teal
        lightBgColor: const Color(0xFFF0FDFA),
        buttonGradient: const [Color(0xFF2DD4BF), Color(0xFF0F766E)],
        badgeBorder: const Color(0xFF99F6E4),
      ),
    ];

    // Select the theme for this step (or Green if canClaim)
    final currentTheme = canClaim
        ? _StepTheme(
            primaryColor: const Color(0xFF10B981), // Green
            lightBgColor: const Color(0xFFDCFCE7),
            buttonGradient: const [Color(0xFF34D399), Color(0xFF10B981)],
            badgeBorder: const Color(0xFFA7F3D0),
          )
        : stepThemes[stepIndex % stepThemes.length];

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: currentTheme.lightBgColor,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(
          color: currentTheme.primaryColor,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: currentTheme.primaryColor.withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42.w,
                height: 42.w,
                decoration: BoxDecoration(
                  color: currentTheme.lightBgColor,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Icon(
                    Icons.timer_outlined,
                    color: currentTheme.primaryColor,
                    size: 22,
                  ),
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      baseTitle,
                      style: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF451010),
                        fontSize: 15.5.sp,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      'Use app for $usageTargetLongText',
                      style: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF6B6A75),
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        'assets/icons/money.png',
                        width: 13.w,
                        height: 13.w,
                        fit: BoxFit.contain,
                      ),
                      SizedBox(width: 4.w),
                      Text(
                        '$stepCoins Coins',
                        style: GoogleFonts.plusJakartaSans(
                          color: currentTheme.primaryColor,
                          fontSize: 13.5.sp,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 4.h),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                    decoration: BoxDecoration(
                      color: currentTheme.lightBgColor,
                      borderRadius: BorderRadius.circular(6.r),
                      border: Border.all(
                        color: currentTheme.badgeBorder,
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      canClaim ? 'READY' : 'ACTIVE',
                      style: GoogleFonts.plusJakartaSans(
                        color: currentTheme.primaryColor,
                        fontSize: 10.5.sp,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),

          SizedBox(height: 14.h),

          // PROGRESS BAR
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Usage Progress',
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF6B6A75),
                  fontSize: 11.5.sp,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                formatTime(usedSeconds),
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF451010),
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: 6.h),
          Container(
            height: 8.h,
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFFEDE6DA),
              borderRadius: BorderRadius.circular(10.r),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: constraints.maxWidth * progress,
                    height: 8.h,
                    decoration: BoxDecoration(
                      color: currentTheme.primaryColor,
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                  ),
                );
              },
            ),
          ),

          SizedBox(height: 16.h),

          // BUTTONS
          if (!canClaim) ...[
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: GestureDetector(
                    onTap: onOpenApp,
                    child: Container(
                      height: 44.h,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: currentTheme.buttonGradient,
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                        borderRadius: BorderRadius.circular(14.r),
                        boxShadow: [
                          BoxShadow(
                            color: currentTheme.primaryColor.withValues(alpha: 0.25),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.launch_rounded, size: 18, color: Colors.white),
                          SizedBox(width: 6.w),
                          Text(
                            'OPEN APP',
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white,
                              fontSize: 13.5.sp,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 44.h,
                    child: Builder(
                      builder: (context) {
                        final bool isSkipLocked = skipRemainingSec > 0;
                        String formatSkipCountdown(int sec) {
                          final int h = sec ~/ 3600;
                          final int m = (sec % 3600) ~/ 60;
                          final int s = sec % 60;
                          if (h > 0) {
                            return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
                          }
                          return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
                        }

                        return OutlinedButton(
                          onPressed: isSkipLocked ? null : onSkip,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFEF4444),
                            disabledForegroundColor: const Color(0xFF6B6A75),
                            side: BorderSide(
                              color: isSkipLocked ? const Color(0xFFCBD5E1) : const Color(0xFFFEE2E2),
                              width: 1.2,
                            ),
                            backgroundColor: isSkipLocked ? const Color(0xFFFAF6F0) : const Color(0xFFFEF2F2),
                            disabledBackgroundColor: const Color(0xFFFAF6F0),
                            padding: EdgeInsets.symmetric(horizontal: 8.w),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14.r),
                            ),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  isSkipLocked ? Icons.timer_outlined : Icons.play_circle_outline_rounded,
                                  size: 15,
                                  color: isSkipLocked ? const Color(0xFF6B6A75) : const Color(0xFFEF4444),
                                ),
                                SizedBox(width: 4.w),
                                Text(
                                  isSkipLocked ? 'SKIP (${formatSkipCountdown(skipRemainingSec)})' : 'SKIP',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12.5.sp,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: isSkipLocked ? 0.2 : 0.5,
                                    color: isSkipLocked ? const Color(0xFF6B6A75) : const Color(0xFFEF4444),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            GestureDetector(
              onTap: isClaiming ? null : onClaim,
              child: Container(
                width: double.infinity,
                height: 46.h,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: currentTheme.buttonGradient,
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  borderRadius: BorderRadius.circular(14.r),
                  boxShadow: [
                    BoxShadow(
                      color: currentTheme.primaryColor.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: isClaiming
                    ? SizedBox(
                        height: 20.w,
                        width: 20.w,
                        child: const CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.2,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.check_circle_rounded, size: 20, color: Colors.white),
                          SizedBox(width: 8.w),
                          Text(
                            'COLLECT $stepCoins COINS',
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white,
                              fontSize: 14.5.sp,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLockedCard(String title, String subtitle, int coins) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF9),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(
          color: const Color(0xFFEDE6DA),
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42.w,
            height: 42.w,
            decoration: const BoxDecoration(
              color: Color(0xFFFAF6F0),
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: Icon(
                Icons.lock_rounded,
                color: Color(0xFF94A3B8),
                size: 20,
              ),
            ),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF6B6A75),
                    fontSize: 15.5.sp,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF94A3B8),
                    fontSize: 11.5.sp,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                SizedBox(height: 3.h),
                Text(
                  'Locked',
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF94A3B8),
                    fontSize: 11.5.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 8.w),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Opacity(
                opacity: 0.5,
                child: Image.asset(
                  'assets/icons/money.png',
                  width: 13.w,
                  height: 13.w,
                  fit: BoxFit.contain,
                ),
              ),
              SizedBox(width: 4.w),
              Text(
                '$coins Coins',
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF94A3B8),
                  fontSize: 13.5.sp,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}



class _StepTheme {
  final Color primaryColor;
  final Color lightBgColor;
  final List<Color> buttonGradient;
  final Color badgeBorder;

  _StepTheme({
    required this.primaryColor,
    required this.lightBgColor,
    required this.buttonGradient,
    required this.badgeBorder,
  });
}

