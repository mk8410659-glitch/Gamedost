import 'dart:io';
import 'package:android_id/android_id.dart';
import 'package:flutter/services.dart';
import 'package:safe_device/safe_device.dart';
import 'package:url_launcher/url_launcher.dart';

class DeviceIntegrityService {
  static const MethodChannel _channel = MethodChannel('com.gamedost.game/app_manager');

  /// Native check for banned cloners / parallel spaces
  static Future<Map<String, dynamic>> checkBannedApps() async {
    try {
      if (Platform.isAndroid) {
        final res = await _channel.invokeMethod<Map>('checkBannedApps');
        if (res != null) {
          return Map<String, dynamic>.from(res);
        }
      }
    } catch (_) {}
    return {'isBanned': false, 'packageName': null, 'appName': null};
  }

  /// Opens Google Play Store page for package to allow one-tap uninstall
  static Future<bool> openPlayStore(String packageName) async {
    try {
      if (Platform.isAndroid) {
        final res = await _channel.invokeMethod<bool>('openPlayStore', {'packageName': packageName});
        if (res == true) return true;
      }
    } catch (_) {}

    try {
      final marketUri = Uri.parse('market://details?id=$packageName');
      if (await canLaunchUrl(marketUri)) {
        return await launchUrl(marketUri, mode: LaunchMode.externalApplication);
      }
      final webUri = Uri.parse('https://play.google.com/store/apps/details?id=$packageName');
      return await launchUrl(webUri, mode: LaunchMode.externalApplication);
    } catch (_) {}

    return false;
  }

  /// Native uninstall prompt for a banned app package
  static Future<bool> uninstallApp(String packageName) async {
    try {
      if (Platform.isAndroid) {
        final res = await _channel.invokeMethod<bool>('uninstallApp', {'packageName': packageName});
        return res ?? false;
      }
    } catch (_) {}
    return false;
  }

  /// Fetches complete environment & device security bundle
  static Future<Map<String, dynamic>> getSecurityBundle() async {
    bool isRooted = false;
    bool isRealDevice = true;
    bool isDevOptions = false;
    bool isMockLocation = false;
    String androidIdStr = '';
    Map<String, dynamic> bannedAppResult = {'isBanned': false, 'packageName': null, 'appName': null};

    try {
      if (Platform.isAndroid || Platform.isIOS) {
        isRooted = await SafeDevice.isJailBroken;
        isRealDevice = await SafeDevice.isRealDevice;
        isDevOptions = await SafeDevice.isDevelopmentModeEnable;
        isMockLocation = await SafeDevice.isMockLocation;
      }
    } catch (e) {}

    try {
      if (Platform.isAndroid) {
        androidIdStr = await const AndroidId().getId() ?? '';
        bannedAppResult = await checkBannedApps();
      }
    } catch (e) {}

    return {
      'isRooted': isRooted,
      'isEmulator': !isRealDevice,
      'isDeveloperOptions': isDevOptions,
      'isMockLocation': isMockLocation,
      'physicalDeviceId': androidIdStr,
      'isBannedAppInstalled': bannedAppResult['isBanned'] == true,
      'bannedPackageName': bannedAppResult['packageName'],
      'bannedAppName': bannedAppResult['appName'],
      'os_platform': Platform.operatingSystem,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };
  }

  /// Checks if device is suspicious (Rooted, Emulator, Developer Options, or Banned App)
  static Future<bool> isSuspiciousEnvironment() async {
    try {
      final isRooted = await SafeDevice.isJailBroken;
      final isRealDevice = await SafeDevice.isRealDevice;
      final isDevOptions = await SafeDevice.isDevelopmentModeEnable;
      final banned = await checkBannedApps();
      return isRooted || !isRealDevice || isDevOptions || (banned['isBanned'] == true);
    } catch (e) {
      return false;
    }
  }
}
