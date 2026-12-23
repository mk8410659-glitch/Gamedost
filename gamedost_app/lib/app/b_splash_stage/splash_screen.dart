// ignore_for_file: depend_on_referenced_packages
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../services/ad_manager.dart';
import '../../services/local_storage.dart';
import '../../services/security_service.dart';
import '../../utils/constant/constant.dart';
import '../../utils/routes/routes_import.gr.dart';
import '../../widgets/screens/account_blocked_screen.dart';
import '../../widgets/screens/account_deleted_screen.dart';
import '../../widgets/screens/no_internet_screen.dart';
import '../../widgets/screens/unsecure_device_screen.dart';
import 'splash_service.dart';

@RoutePage()
class SplashScreen extends HookConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final securityStatus = useState<SecurityStatus?>(null);
    final hasHandledNavigation = useRef<bool>(false);

    useEffect(() {
      SecurityService.checkSecurity().then((status) {
        securityStatus.value = status;
      });
      return null;
    }, []);

    // 1. If security check is in progress, show loading splash screen
    if (securityStatus.value == null) {
      return const SplashView();
    }

    // 2. Hard security violations (rooted, emulator, or banned cloner app) block immediately
    if (securityStatus.value!.hasHardSecurityViolation) {
      return UnsecureDeviceScreen(
        status: securityStatus.value!,
        onSecurityPassed: () async {
          final updated = await SecurityService.checkSecurity();
          securityStatus.value = updated;
        },
      );
    }

    // 3. Fetch remote app configuration (includes developer check skip list)
    final appDataAsync = ref.watch(SplashService.appDataProvider);

    // If remote configuration data is loading or failed
    if (appDataAsync.isLoading && !appDataAsync.hasValue) {
      return const SplashView();
    }

    if (appDataAsync.hasError) {
      return NoInternetScreen(
        onRetry: () {
          ref.invalidate(SplashService.appDataProvider);
        },
      );
    }

    // 4. Block developer mode unless user is in admin Developer Check Skip list
    final bool isDevBlocked = securityStatus.value!.isDevModeEnabled &&
        !SecurityService.isUserSkippedForDevCheck(
          deviceId: SplashService.deviceId,
          gaid: SplashService.gaid,
        );
    if (isDevBlocked) {
      return UnsecureDeviceScreen(
        status: securityStatus.value!,
        onSecurityPassed: () async {
          final updated = await SecurityService.checkSecurity();
          securityStatus.value = updated;
        },
      );
    }

    // Check Authentication state
    final authAsync = ref.watch(SplashService.authProvider);

    if ((authAsync.isLoading && !authAsync.hasValue) || authAsync.hasError) {
      return const SplashView();
    }

    final UserCheckResult check = authAsync.value!;
    if (check.isDeleted) {
      return const AccountDeletedScreen();
    }
    if (check.isBlocked) {
      return AccountBlockedScreen(blockReason: check.blockReason);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!context.mounted || hasHandledNavigation.value) return;
      hasHandledNavigation.value = true;

      if (AdKeys.isAdsEnabled &&
          AdKeys.isSplashAdEnabled &&
          AdKeys.splashKey.trim().isNotEmpty) {
        await AdManager().showSplashAdAndWait();
      }

      if (!context.mounted) return;

      if (check.user != null && check.user!.uid.isNotEmpty) {
        LocalStorage.setOnboardingCompleted();
        AutoRouter.of(context).replace(DashboardScreenRoute(userId: check.user!.uid));
      } else if (!LocalStorage.isOnboardingCompleted()) {
        AutoRouter.of(context).replace(const OnboardingScreenRoute());
      } else {
        AutoRouter.of(context).replace(const AuthenticationScreenRoute());
      }
    });

    return const SplashView();
  }
}

class SplashView extends StatefulWidget {
  const SplashView({super.key});

  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView> with TickerProviderStateMixin {
  late AnimationController _entranceController;
  late AnimationController _floatController;
  late Animation<double> _scaleAnim;
  late Animation<double> _fadeAnim;
  late Animation<double> _textAnim;
  late Animation<double> _floatAnimation;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();

    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);

    _scaleAnim = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.0, 0.65, curve: Curves.easeOutBack),
    );
    _fadeAnim = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
    );
    _textAnim = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.25, 0.85, curve: Curves.easeOutCubic),
    );
    _floatAnimation = Tween<double>(begin: -5.0, end: 5.0).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOutSine),
    );
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Color(0xFF451010),
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF451010),
        body: Stack(
          children: [
            // 1. Home-Matched Dark Maroon Splash Gradient
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF631818),
                      Color(0xFF451010),
                      Color(0xFF2D0909),
                    ],
                    stops: [0.0, 0.55, 1.0],
                  ),
                ),
              ),
            ),

            // 2. Subtle Fading Geometric Rings Backdrop
            const Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _SplashBackdropPainter(),
                ),
              ),
            ),

            // 3. Main Center Splash Content
            Positioned.fill(
              child: SafeArea(
                child: Column(
                  children: [
                    const Spacer(flex: 4),

                    // Floating White-Framed App Logo with Entrance Pop
                    AnimatedBuilder(
                      animation: Listenable.merge([
                        _scaleAnim,
                        _fadeAnim,
                        _floatAnimation,
                      ]),
                      builder: (context, child) {
                        return Opacity(
                          opacity: _fadeAnim.value.clamp(0.0, 1.0),
                          child: Transform.translate(
                            offset: Offset(0, _floatAnimation.value),
                            child: Transform.scale(
                              scale: 0.72 + (_scaleAnim.value * 0.28),
                              child: child,
                            ),
                          ),
                        );
                      },
                      child: Container(
                        width: 132.w,
                        height: 132.w,
                        padding: EdgeInsets.all(10.w),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF631818), Color(0xFF451010)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(34.r),
                          border: Border.all(
                            color: const Color(0xFFFFCC00),
                            width: 2.4,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF451010).withValues(alpha: 0.25),
                              blurRadius: 28,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24.r),
                          child: Image.asset(
                            'assets/icons/Game_Dost_512.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ),

                    SizedBox(height: 24.h),

                    // App Title & Tagline Slide-Up + Fade
                    AnimatedBuilder(
                      animation: _textAnim,
                      builder: (context, child) {
                        return Opacity(
                          opacity: _textAnim.value.clamp(0.0, 1.0),
                          child: Transform.translate(
                            offset: Offset(0, (1.0 - _textAnim.value) * 18.h),
                            child: child,
                          ),
                        );
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Game Dost',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white,
                              fontSize: 28.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.6,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const Spacer(flex: 3),

                    // Warm Minimal Pill Loader
                    const _SplashWarmLoader(),

                    SizedBox(height: 32.h),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// SUBTLE WARM BACKDROP RINGS & DOTS
// -------------------------------------------------------------
class _SplashBackdropPainter extends CustomPainter {
  const _SplashBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height * 0.44;

    final ringPaint = Paint()
      ..color = const Color(0xFFFFCC00).withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    canvas.drawCircle(Offset(cx, cy), size.width * 0.34, ringPaint);
    canvas.drawCircle(
      Offset(cx, cy),
      size.width * 0.48,
      Paint()
        ..color = const Color(0xFFFFCC00).withValues(alpha: 0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    canvas.drawCircle(
      Offset(size.width * 0.16, size.height * 0.22),
      5,
      Paint()..color = const Color(0xFFFFCC00),
    );
    canvas.drawCircle(
      Offset(size.width * 0.84, size.height * 0.28),
      4,
      Paint()..color = const Color(0xFF631818).withValues(alpha: 0.28),
    );
    canvas.drawCircle(
      Offset(size.width * 0.80, size.height * 0.72),
      3.5,
      Paint()..color = const Color(0xFFFFCC00),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// -------------------------------------------------------------
// WARM MINIMAL PILL LOADER
// -------------------------------------------------------------
class _SplashWarmLoader extends StatefulWidget {
  const _SplashWarmLoader();

  @override
  State<_SplashWarmLoader> createState() => _SplashWarmLoaderState();
}

class _SplashWarmLoaderState extends State<_SplashWarmLoader>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trackWidth = 156.w;
    final pillWidth = 54.w;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: trackWidth,
          height: 6.h,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(10.r),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10.r),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final left = (_controller.value * (trackWidth + pillWidth)) - pillWidth;
                return Stack(
                  children: [
                    Positioned(
                      left: left,
                      top: 0,
                      bottom: 0,
                      width: pillWidth,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10.r),
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFFFFD54F),
                              Color(0xFFFFCC00),
                              Colors.white,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        SizedBox(height: 12.h),
        Text(
          'LOADING',
          style: GoogleFonts.plusJakartaSans(
            color: const Color(0xFFFFCC00),
            fontSize: 10.sp,
            fontWeight: FontWeight.w700,
            letterSpacing: 2.0,
          ),
        ),
      ],
    );
  }
}
