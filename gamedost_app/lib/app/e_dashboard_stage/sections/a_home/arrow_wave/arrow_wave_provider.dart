import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../services/security_service.dart';
import '../../../../../utils/constant/constant.dart';
import '../../../../../utils/helper/helper.dart';
import '../../../../b_splash_stage/splash_service.dart';
import 'arrow_wave_model.dart';

final arrowWaveVerifierProvider = FutureProvider.autoDispose.family<ArrowWaveSet, String>((ref, String userId) async {
  final Dio dio = Dio();

  final appName = SplashService.appName;

  try {
    final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
    final rawInput = {'appName': appName.lows(), 'userId': userId};
    final encryptedPayload = SecurityService.encryptPayload(rawInput, userId: userId);

    final response = await dio.post(
      AppConst.arrowWaveVerify,
      options: Options(
        headers: {
          ...AppConst.apiHeader,
          if (userId.isNotEmpty) 'x-user-id': userId,
          if (idToken != null && idToken.isNotEmpty) 'Authorization': 'Bearer $idToken',
        },
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 60),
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

      final config = SplashService.superOfferConfig;

      final gameDailyLimit = (data['gameDailyLimit'] as num?)?.toInt() ?? (config['gameDailyLimit'] as num?)?.toInt() ?? 10;
      final gameClaimsToday = (data['gameClaimsToday'] as num?)?.toInt() ?? 0;
      final gameEligible = data['gameEligible'] ?? true;
      final gameInstallTask = data['gameInstallTask'] ?? false;
      final gameGems = (data['gameGems'] as num?)?.toInt() ??
          (config['gameGems'] as num?)?.toInt() ??
          int.tryParse(config['gameGems']?.toString() ?? '') ??
          10;
      final installGems = (config['installGems'] as num?)?.toInt() ??
          int.tryParse(config['installGems']?.toString() ?? '') ??
          5;
      final dailyGemsForInstall = (config['dailyGemsForInstall'] as num?)?.toInt() ??
          int.tryParse(config['dailyGemsForInstall']?.toString() ?? '') ??
          2;

      return ArrowWaveSet(
        gameInstallTask: gameInstallTask,
        dailyGemsForInstall: dailyGemsForInstall,
        gameGems: gameGems,
        installGems: installGems,
        gameEligible: gameEligible,
        gameDailyLimit: gameDailyLimit,
        gameClaimsToday: gameClaimsToday,
      );
    }

    final config = SplashService.superOfferConfig;
    final fallbackGems = (config['gameGems'] as num?)?.toInt() ??
        int.tryParse(config['gameGems']?.toString() ?? '') ??
        10;
    return ArrowWaveSet(
      gameInstallTask: false,
      dailyGemsForInstall: (config['dailyGemsForInstall'] as num?)?.toInt() ?? 2,
      gameGems: fallbackGems,
      installGems: (config['installGems'] as num?)?.toInt() ?? 5,
      gameEligible: true,
      gameDailyLimit: 10,
      gameClaimsToday: 0,
    );
  } catch (e) {
    final config = SplashService.superOfferConfig;
    final fallbackGems = (config['gameGems'] as num?)?.toInt() ??
        int.tryParse(config['gameGems']?.toString() ?? '') ??
        10;
    return ArrowWaveSet(
      gameInstallTask: false,
      dailyGemsForInstall: (config['dailyGemsForInstall'] as num?)?.toInt() ?? 2,
      gameGems: fallbackGems,
      installGems: (config['installGems'] as num?)?.toInt() ?? 5,
      gameEligible: true,
      gameDailyLimit: 10,
      gameClaimsToday: 0,
    );
  }
});
