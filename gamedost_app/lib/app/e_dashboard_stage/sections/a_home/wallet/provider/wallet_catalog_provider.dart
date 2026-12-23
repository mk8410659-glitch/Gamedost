import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/legacy.dart';

import '../../../../../../services/security_service.dart';
import '../../../../../../utils/constant/constant.dart';
import '../../../../../../utils/helper/helper.dart';
import '../../../../../b_splash_stage/splash_service.dart';
import '../model/wallet_catalog_model.dart';

class WalletCountryInfo {
  final String code;
  final String name;

  const WalletCountryInfo({required this.code, required this.name});

  String get flag {
    final upper = code.trim().toUpperCase();
    if (upper == 'GLOBAL') return '🌍';
    if (upper.length == 2) {
      final c0 = upper.codeUnitAt(0);
      final c1 = upper.codeUnitAt(1);
      if (c0 >= 65 && c0 <= 90 && c1 >= 65 && c1 <= 90) {
        return String.fromCharCodes([0x1F1E6 + c0 - 65, 0x1F1E6 + c1 - 65]);
      }
    }
    return '🌐';
  }
}

class WalletCountryHelper {
  static const List<WalletCountryInfo> countries = [
    WalletCountryInfo(code: 'IN', name: 'India'),
    WalletCountryInfo(code: 'US', name: 'United States'),
    WalletCountryInfo(code: 'PK', name: 'Pakistan'),
    WalletCountryInfo(code: 'BD', name: 'Bangladesh'),
    WalletCountryInfo(code: 'NP', name: 'Nepal'),
    WalletCountryInfo(code: 'LK', name: 'Sri Lanka'),
    WalletCountryInfo(code: 'GB', name: 'United Kingdom'),
    WalletCountryInfo(code: 'CA', name: 'Canada'),
    WalletCountryInfo(code: 'AU', name: 'Australia'),
    WalletCountryInfo(code: 'AE', name: 'United Arab Emirates'),
    WalletCountryInfo(code: 'SA', name: 'Saudi Arabia'),
    WalletCountryInfo(code: 'ZA', name: 'South Africa'),
    WalletCountryInfo(code: 'MY', name: 'Malaysia'),
    WalletCountryInfo(code: 'SG', name: 'Singapore'),
    WalletCountryInfo(code: 'ID', name: 'Indonesia'),
    WalletCountryInfo(code: 'PH', name: 'Philippines'),
    WalletCountryInfo(code: 'VN', name: 'Vietnam'),
    WalletCountryInfo(code: 'TH', name: 'Thailand'),
    WalletCountryInfo(code: 'DE', name: 'Germany'),
    WalletCountryInfo(code: 'FR', name: 'France'),
    WalletCountryInfo(code: 'BR', name: 'Brazil'),
    WalletCountryInfo(code: 'MX', name: 'Mexico'),
    WalletCountryInfo(code: 'RU', name: 'Russia'),
    WalletCountryInfo(code: 'TR', name: 'Turkey'),
    WalletCountryInfo(code: 'EG', name: 'Egypt'),
    WalletCountryInfo(code: 'NG', name: 'Nigeria'),
    WalletCountryInfo(code: 'GH', name: 'Ghana'),
    WalletCountryInfo(code: 'KE', name: 'Kenya'),
    WalletCountryInfo(code: 'AF', name: 'Afghanistan'),
    WalletCountryInfo(code: 'DZ', name: 'Algeria'),
    WalletCountryInfo(code: 'AR', name: 'Argentina'),
    WalletCountryInfo(code: 'BE', name: 'Belgium'),
    WalletCountryInfo(code: 'CN', name: 'China'),
    WalletCountryInfo(code: 'CO', name: 'Colombia'),
    WalletCountryInfo(code: 'DK', name: 'Denmark'),
    WalletCountryInfo(code: 'IQ', name: 'Iraq'),
    WalletCountryInfo(code: 'IE', name: 'Ireland'),
    WalletCountryInfo(code: 'IL', name: 'Israel'),
    WalletCountryInfo(code: 'IT', name: 'Italy'),
    WalletCountryInfo(code: 'JP', name: 'Japan'),
    WalletCountryInfo(code: 'NZ', name: 'New Zealand'),
    WalletCountryInfo(code: 'NL', name: 'Netherlands'),
    WalletCountryInfo(code: 'NO', name: 'Norway'),
    WalletCountryInfo(code: 'PL', name: 'Poland'),
    WalletCountryInfo(code: 'PT', name: 'Portugal'),
    WalletCountryInfo(code: 'SE', name: 'Sweden'),
    WalletCountryInfo(code: 'CH', name: 'Switzerland'),
    WalletCountryInfo(code: 'UA', name: 'Ukraine'),
    WalletCountryInfo(code: 'ES', name: 'Spain'),
    WalletCountryInfo(code: 'QA', name: 'Qatar'),
    WalletCountryInfo(code: 'OM', name: 'Oman'),
    WalletCountryInfo(code: 'KW', name: 'Kuwait'),
    WalletCountryInfo(code: 'BH', name: 'Bahrain'),
    WalletCountryInfo(code: 'KR', name: 'South Korea'),
    WalletCountryInfo(code: 'HK', name: 'Hong Kong'),
    WalletCountryInfo(code: 'TW', name: 'Taiwan'),
    WalletCountryInfo(code: 'AT', name: 'Austria'),
    WalletCountryInfo(code: 'FI', name: 'Finland'),
    WalletCountryInfo(code: 'GR', name: 'Greece'),
    WalletCountryInfo(code: 'HU', name: 'Hungary'),
    WalletCountryInfo(code: 'RO', name: 'Romania'),
    WalletCountryInfo(code: 'MA', name: 'Morocco'),
  ];

  static const Map<String, String> _aliases = {
    'INDIA': 'IN',
    'IND': 'IN',
    'UNITED STATES': 'US',
    'USA': 'US',
    'UNITED KINGDOM': 'GB',
    'UK': 'GB',
    'GBR': 'GB',
    'PAKISTAN': 'PK',
    'BANGLADESH': 'BD',
    'NEPAL': 'NP',
    'SRI LANKA': 'LK',
    'UAE': 'AE',
    'UNITED ARAB EMIRATES': 'AE',
  };

  static String normalize(String? raw, {String fallback = 'IN'}) {
    final cleaned = (raw ?? '').trim().toUpperCase();
    if (cleaned.isEmpty ||
        cleaned == 'UNKNOWN' ||
        cleaned == 'NULL' ||
        cleaned == 'UNDEFINED' ||
        cleaned == 'N/A' ||
        cleaned == 'GLOBAL') {
      return fallback;
    }
    if (_aliases.containsKey(cleaned)) {
      return _aliases[cleaned]!;
    }
    for (final c in countries) {
      if (c.code == cleaned || c.name.toUpperCase() == cleaned) {
        return c.code;
      }
    }
    return cleaned.length == 2 ? cleaned : fallback;
  }

  static WalletCountryInfo infoFor(String? code) {
    final norm = normalize(code);
    for (final c in countries) {
      if (c.code == norm) return c;
    }
    return WalletCountryInfo(code: norm, name: norm);
  }
}

final hideDenominationConfigProvider = StateProvider<HideDenominationConfig>((ref) {
  return SplashService.hideDenominationConfig;
});

final walletAvailableCountriesProvider = StateProvider<List<String>>((ref) {
  return const [];
});

final walletCatalogProvider = FutureProvider.autoDispose.family<List<WalletMethod>, String>(
  (ref, countryResident) async {
    try {
      final normalizedCountry = WalletCountryHelper.normalize(countryResident);
      final rawInput = {
        'appName': SplashService.appName.lows(),
        'countryResident': normalizedCountry,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };
      final encryptedPayload = SecurityService.encryptPayload(rawInput);

      final response = await Dio().post(
        AppConst.getWalletMethods,
        data: {'payload': encryptedPayload},
        options: Options(
          headers: AppConst.apiHeader,
          sendTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 15),
        ),
      );

      Map<String, dynamic> resData = response.data is Map<String, dynamic>
          ? response.data
          : jsonDecode(response.data.toString());

      if (resData['responsePayload'] != null) {
        final decryptedStr = SecurityService.decryptPayload(resData['responsePayload'].toString());
        if (decryptedStr.isNotEmpty) {
          try {
            resData = Map<String, dynamic>.from(jsonDecode(decryptedStr));
          } catch (_) {}
        }
      }

      if (response.statusCode == 200 && resData['success'] == true) {
        if (resData['hideDenomination'] is Map) {
          final config = HideDenominationConfig.fromJson(
            Map<String, dynamic>.from(resData['hideDenomination']),
          );
          SplashService.hideDenominationConfig = config;
          Future.microtask(() {
            try {
              ref.read(hideDenominationConfigProvider.notifier).state = config;
            } catch (_) {}
          });
        }
        if (resData['availableCountries'] is List) {
          final avail = (resData['availableCountries'] as List)
              .map((e) => e.toString().trim().toUpperCase())
              .where((e) => e.isNotEmpty && e != 'GLOBAL')
              .toList();
          Future.microtask(() {
            try {
              ref.read(walletAvailableCountriesProvider.notifier).state = avail;
            } catch (_) {}
          });
        }
        final List rawMethods = resData['methods'] ?? [];
        return rawMethods
            .map((json) => WalletMethod.fromJson(Map<String, dynamic>.from(json)))
            .toList();
      }
      return const [];
    } catch (e) {
       // debugPrint('🔥 Error fetching wallet catalog methods: $e');
      return const [];
    }
  },
);

final methodDenominationsProvider = FutureProvider.autoDispose.family<WalletMethod?, ({String country, String methodId})>(
  (ref, params) async {
    try {
      final rawInput = {
        'appName': SplashService.appName.lows(),
        'countryResident': params.country,
        'methodId': params.methodId,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };
      final encryptedPayload = SecurityService.encryptPayload(rawInput);

      final response = await Dio().post(
        AppConst.getWalletMethods,
        data: {'payload': encryptedPayload},
        options: Options(
          headers: AppConst.apiHeader,
          sendTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 15),
        ),
      );

      Map<String, dynamic> resData = response.data is Map<String, dynamic>
          ? response.data
          : jsonDecode(response.data.toString());

      if (resData['responsePayload'] != null) {
        final decryptedStr = SecurityService.decryptPayload(resData['responsePayload'].toString());
        if (decryptedStr.isNotEmpty) {
          try {
            resData = Map<String, dynamic>.from(jsonDecode(decryptedStr));
          } catch (_) {}
        }
      }

      if (response.statusCode == 200 && resData['success'] == true) {
        if (resData['hideDenomination'] is Map) {
          final config = HideDenominationConfig.fromJson(
            Map<String, dynamic>.from(resData['hideDenomination']),
          );
          SplashService.hideDenominationConfig = config;
          Future.microtask(() {
            try {
              ref.read(hideDenominationConfigProvider.notifier).state = config;
            } catch (_) {}
          });
        }
        final List rawMethods = resData['methods'] ?? [];
        for (final json in rawMethods) {
          final method = WalletMethod.fromJson(Map<String, dynamic>.from(json));
          if (method.id == params.methodId) {
            return method;
          }
        }
        if (rawMethods.isNotEmpty) {
          return WalletMethod.fromJson(Map<String, dynamic>.from(rawMethods.first));
        }
      }
      return null;
    } catch (e) {
       // debugPrint('🔥 Error fetching method denominations: $e');
      return null;
    }
  },
);
