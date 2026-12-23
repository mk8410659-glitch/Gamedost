import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/legacy.dart';

import '../../../../../services/security_service.dart';
import '../../../../../utils/constant/constant.dart';
import '../../../../../utils/helper/helper.dart';
import '../../../../b_splash_stage/splash_service.dart';
import 'super_offer_model.dart';
import 'super_offer_step2_list_screen.dart';

final superOfferVerifierProvider = FutureProvider.autoDispose.family<SuperOfferSet, String>((ref, String userId) async {
      final Dio dio = Dio();

      final appName = SplashService.appName;

      try {
        final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
        final rawInput = {'appName': appName.lows(), 'userId': userId};
        final encryptedPayload = SecurityService.encryptPayload(rawInput, userId: userId);

        final response = await dio.post(
          AppConst.superOfferVerify,
          options: Options(
            headers: {
              ...AppConst.apiHeader,
              if (userId.isNotEmpty) 'x-user-id': userId,
              if (idToken != null && idToken.isNotEmpty) 'Authorization': 'Bearer $idToken',
            },
            sendTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 5),
          ),
          data: {'payload': encryptedPayload},
        );

        if (response.statusCode == 200) {
          Map<String, dynamic> data = response.data is Map<String, dynamic>
              ? response.data
              : jsonDecode(response.data.toString());

          if (data['responsePayload'] != null) {
            final decryptedStr = SecurityService.decryptPayload(data['responsePayload'].toString(), userId: userId);
            if (decryptedStr.isNotEmpty) {
              try {
                data = Map<String, dynamic>.from(jsonDecode(decryptedStr));
              } catch (_) {}
            }
          }
          if (data['superOfferConfig'] is Map) {
            SplashService.superOfferConfig = Map<String, dynamic>.from(data['superOfferConfig'] as Map);
          }
          if (data['dailyLimit'] != null) {
            SplashService.superOfferConfig['dailyLimit'] = data['dailyLimit'];
          }
          if (data['claimsToday'] != null || data['superOfferClaimsToday'] != null) {
            SplashService.superOfferConfig['claimsToday'] = data['claimsToday'] ?? data['superOfferClaimsToday'];
          }
          if (data['allowPermission'] != null) {
            SplashService.superOfferConfig['allowPermission'] = data['allowPermission'];
          }
          if (data['usagePermissionEnabled'] != null) {
            SplashService.superOfferConfig['usagePermissionEnabled'] = data['usagePermissionEnabled'];
          }

          final config = SplashService.superOfferConfig;

          DateTime? lastClaimedAt;
          if (data['lastClaimedAt'] != null) {
            final rawClaim = data['lastClaimedAt'];
            if (rawClaim is num) {
              lastClaimedAt = DateTime.fromMillisecondsSinceEpoch(rawClaim.toInt());
            } else if (rawClaim is String) {
              final parsedInt = int.tryParse(rawClaim);
              if (parsedInt != null) {
                lastClaimedAt = DateTime.fromMillisecondsSinceEpoch(parsedInt);
              } else {
                lastClaimedAt = DateTime.tryParse(rawClaim);
              }
            }
          }
          final rawGap = data['gapMinutes'] ?? config['gapMinutes'] ?? data['hoursGap'] ?? config['hoursGap'] ?? 60;
          final int gapMinutes = (rawGap is num) ? rawGap.toInt() : (int.tryParse(rawGap.toString()) ?? 60);
          final int hoursGap = (gapMinutes / 60).round();

          final rewardVal = (data['reward'] as num?)?.toInt() ?? (int.tryParse(config['reward']?.toString() ?? '') ?? 0);
          final rawGems = data['gemsRequired'] ?? config['gemsRequired'];
          final int gemsReqVal = (rawGems is num)
              ? rawGems.toInt()
              : (int.tryParse(rawGems?.toString().split(',').first.trim() ?? '') ?? 0);
          final limitType = (data['limitType'] ?? config['limitType'] ?? 'hours').toString();

          final int activeMethod = (data['activeMethod'] as num?)?.toInt() ??
              (config['activeMethod'] as num?)?.toInt() ??
              ((data['installTask'] == false) ? 1 : 2);
          final bool effectiveInstallTask = (activeMethod == 1)
              ? false
              : (data['installTask'] ?? config['installTask'] ?? true);
          final bool effectiveVerification = (activeMethod == 3 || activeMethod == 4);

          final result = SuperOfferSet(
            coins: rewardVal,
            gemsRequired: gemsReqVal,
            adsRequired: data['adsRequired'] ?? config['adsRequired'] ?? true,
            installTask: effectiveInstallTask,
            superOfferVerificationEnabled: effectiveVerification,
            dailyGemsForInstall: (data['dailyGemsForInstall'] as num?)?.toInt() ??
                (config['dailyGemsForInstall'] as num?)?.toInt() ??
                0,
            installGems: (data['installGems'] as num?)?.toInt() ??
                (config['installGems'] as num?)?.toInt() ??
                0,
            eligible: data['eligible'] ?? false,
            lastClaimedAt: lastClaimedAt,
            hoursGap: hoursGap,
            gapMinutes: gapMinutes,
            isUnlocked: data['isUnlocked'] == true,
            completedSuperOffers: (data['completedSuperOffers'] as num?)?.toInt() ?? 0,
            limitType: limitType,
          );
          return result;
        }

        final config = SplashService.superOfferConfig;
        final rawConfigGems = config['gemsRequired'];
        final int fallbackGems = (rawConfigGems is num)
            ? rawConfigGems.toInt()
            : (int.tryParse(rawConfigGems?.toString().split(',').first.trim() ?? '') ?? 10);
        return SuperOfferSet(
          coins: (config['reward'] as num?)?.toInt() ?? 100,
          gemsRequired: fallbackGems,
          adsRequired: config['adsRequired'] ?? true,
          installTask: config['installTask'] ?? true,
          superOfferVerificationEnabled: config['superOfferVerificationEnabled'] ?? true,
          dailyGemsForInstall: (config['dailyGemsForInstall'] as num?)?.toInt() ?? 2,
          installGems: (config['installGems'] as num?)?.toInt() ?? 5,
          eligible: false,
          limitType: (config['limitType'] ?? 'hours').toString(),
          isUnlocked: false,
        );
      } catch (_) {
        final config = SplashService.superOfferConfig;
        final rawConfigGems = config['gemsRequired'];
        final int fallbackGems = (rawConfigGems is num)
            ? rawConfigGems.toInt()
            : (int.tryParse(rawConfigGems?.toString().split(',').first.trim() ?? '') ?? 10);
        return SuperOfferSet(
          coins: (config['reward'] as num?)?.toInt() ?? 100,
          gemsRequired: fallbackGems,
          adsRequired: config['adsRequired'] ?? true,
          installTask: config['installTask'] ?? true,
          superOfferVerificationEnabled: config['superOfferVerificationEnabled'] ?? true,
          dailyGemsForInstall: (config['dailyGemsForInstall'] as num?)?.toInt() ?? 2,
          installGems: (config['installGems'] as num?)?.toInt() ?? 5,
          eligible: false,
          limitType: (config['limitType'] ?? 'hours').toString(),
          isUnlocked: false,
        );
      }
    });

final pendingOffersProvider = FutureProvider.autoDispose.family<List<Map<String, dynamic>>, String>((ref, String userId) async {
  final uid = userId.isNotEmpty ? userId : (FirebaseAuth.instance.currentUser?.uid ?? '');
  return await SuperOfferStep2ListScreen.syncSavedOffers(uid);
});

final superOfferScreenLoadingProvider = StateProvider.autoDispose<bool>((ref) => false);

int _lastSuperOfferRefreshMs = 0;

void refreshSuperOfferProviders(WidgetRef ref, String userId, {bool force = false}) {
  final now = DateTime.now().millisecondsSinceEpoch;
  if (!force && now - _lastSuperOfferRefreshMs < 1500) return;
  _lastSuperOfferRefreshMs = now;

  ref.invalidate(superOfferVerifierProvider(userId));
  ref.invalidate(pendingOffersProvider(userId));
}


