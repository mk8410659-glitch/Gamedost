import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../services/analytics_service.dart';
import '../../services/security_service.dart';
import '../../utils/routes/routes_import.dart';
import '../../utils/routes/routes_import.gr.dart';
import '../../utils/theme/theme.dart';
import '../../widgets/screens/error_screen.dart';
import '../../widgets/screens/no_internet_screen.dart';
import '../../widgets/screens/unsecure_device_screen.dart';
import '../../widgets/screens/vpn_active_screen.dart';

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  final AppRouter _appRouter = AppRouter();

  bool isVpnActive = false;
  bool isNoInternet = false;
  SecurityStatus? _securityViolation;
  bool _isCheckingSecurity = false;

  late StreamSubscription<List<ConnectivityResult>> _subscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => checkConnectivity());

    _subscription = Connectivity().onConnectivityChanged.listen(
      (results) => updateStatus(results),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkSecurityOnResume();
    }
  }

  Future<void> _checkSecurityOnResume() async {
    if (_isCheckingSecurity) return;
    if (_appRouter.current.name == SplashScreenRoute.name) return;

    _isCheckingSecurity = true;
    try {
      final status = await SecurityService.checkSecurity();
      if (!mounted) return;
      final nextViolation = status.isSecure ? null : status;
      if ((_securityViolation == null) != (nextViolation == null) ||
          (nextViolation != null &&
              (_securityViolation?.isDevModeEnabled != nextViolation.isDevModeEnabled ||
               _securityViolation?.isBannedAppInstalled != nextViolation.isBannedAppInstalled ||
               _securityViolation?.isRooted != nextViolation.isRooted ||
               _securityViolation?.isEmulator != nextViolation.isEmulator))) {
        setState(() {
          _securityViolation = nextViolation;
        });
      }
    } catch (_) {
    } finally {
      _isCheckingSecurity = false;
    }
  }

  Future<void> checkConnectivity() async {
    final results = await Connectivity().checkConnectivity();
    if (!mounted) return;
    updateStatus(results);
  }

  void updateStatus(List<ConnectivityResult> results) {
    if (!mounted) return;

    setState(() {
      isNoInternet = results.contains(ConnectivityResult.none);
      isVpnActive = results.contains(ConnectivityResult.vpn);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ErrorWidget.builder = (FlutterErrorDetails errorDetails) =>
        getErrorScreen(errorDetails);

    return ScreenUtilInit(
      designSize: const Size(360, 690),
      minTextAdapt: true,
      splitScreenMode: false,
      enableScaleText: () => false,
      builder: (context, _) {
        return MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.appTheme,
          themeMode: ThemeMode.dark,
          routerConfig: _appRouter.config(
            navigatorObservers: () => [AnalyticsService.observer],
          ),
          scrollBehavior: const MaterialScrollBehavior().copyWith(
            physics: const BouncingScrollPhysics(),
          ),
          localizationsDelegates: context.localizationDelegates,
          supportedLocales: context.supportedLocales,
          locale: context.locale,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.0)),
            child: Stack(
              children: [
                child!,
                if (isNoInternet)
                  const Positioned.fill(
                    child: NoInternetScreen(),
                  ),
                if (isVpnActive)
                  const Positioned.fill(
                    child: VpnActiveScreen(),
                  ),
                if (_securityViolation != null)
                  Positioned.fill(
                    child: UnsecureDeviceScreen(
                      status: _securityViolation!,
                      onSecurityPassed: () {
                        if (mounted) {
                          setState(() {
                            _securityViolation = null;
                          });
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
