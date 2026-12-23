import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:play_install_referrer/play_install_referrer.dart';

class ReferrerInfo {
  final String referralCode;
  final bool isGoogleAds;
  final String rawReferrer;

  const ReferrerInfo({
    this.referralCode = '',
    this.isGoogleAds = false,
    this.rawReferrer = '',
  });
}

class ReferCodeService {
  static final Random _random = Random();

  static const String _possibleChars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

  static Future<String> generateReferralCode() async {
    while (true) {
      final String referralCode = List.generate(
        6,
        (index) => _possibleChars[_random.nextInt(_possibleChars.length)],
      ).join();

      final QuerySnapshot<Map<String, dynamic>> querySnapshot =
          await FirebaseFirestore.instance
              .collection('users')
              .where('referralCode', isEqualTo: referralCode)
              .limit(1)
              .get();

      if (querySnapshot.docs.isEmpty) {
        return referralCode;
      }
    }
  }

  static Future<ReferrerInfo> extractReferrerInfo() async {
    try {
      final ReferrerDetails referrerDetails =
          await PlayInstallReferrer.installReferrer;
      final String raw = (referrerDetails.installReferrer ?? '').trim();
      if (raw.isEmpty) {
        return const ReferrerInfo();
      }

      final lower = raw.toLowerCase();
      final bool isGoogleAds = lower.contains('gclid') ||
          lower.contains('utm_medium=cpc') ||
          lower.contains('googleadwords') ||
          lower.contains('googleads') ||
          lower.contains('gads');

      String foundReferralCode = '';
      if (raw.contains('=')) {
        final params = Uri.splitQueryString(raw);
        foundReferralCode = params['referrer'] ??
            params['refercode'] ??
            params['refer_code'] ??
            params['referral'] ??
            params['ref'] ??
            params['utm_content'] ??
            '';
      }

      if (foundReferralCode.isEmpty && !raw.contains('&') && !raw.contains('=')) {
        foundReferralCode = raw;
      }

      return ReferrerInfo(
        referralCode: foundReferralCode.trim(),
        isGoogleAds: isGoogleAds,
        rawReferrer: raw,
      );
    } catch (_) {
      return const ReferrerInfo();
    }
  }

  static Future<String> extractReferralCode() async {
    final info = await extractReferrerInfo();
    return info.referralCode;
  }
}
