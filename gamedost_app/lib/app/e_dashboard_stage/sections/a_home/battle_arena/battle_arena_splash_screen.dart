import 'dart:async';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../../utils/routes/routes_import.gr.dart';

@RoutePage()
class BattleArenaSplashScreen extends StatefulWidget {
  const BattleArenaSplashScreen({
    super.key,
    required this.userId,
    required this.email,
  });

  final String userId;
  final String email;

  @override
  State<BattleArenaSplashScreen> createState() =>
      _BattleArenaSplashScreenState();
}

class _BattleArenaSplashScreenState extends State<BattleArenaSplashScreen>
    with TickerProviderStateMixin {
  double _progress = 0.0;
  Timer? _progressTimer;
  Timer? _navTimer;

  late AnimationController _floatController;
  late Animation<double> _floatAnimation;
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );

    // Floating animation for the battle card
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);

    _floatAnimation = Tween<double>(begin: -8.0, end: 8.0).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOutSine),
    );

    // Pulsing concentric rings animation
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    // Progress Bar Stepper
    const totalSteps = 40;
    const stepDuration = Duration(milliseconds: 55);
    _progressTimer = Timer.periodic(stepDuration, (timer) {
      if (!mounted) return;
      setState(() {
        _progress += (1.0 / totalSteps);
        if (_progress >= 1.0) _progress = 1.0;
      });
    });

    // Auto Navigation
    _navTimer = Timer(const Duration(milliseconds: 2400), () {
      if (!mounted) return;
      HapticFeedback.lightImpact();
      AutoRouter.of(context).replace(
        BattleArenaScreenRoute(
          userId: widget.userId,
          email: widget.email,
        ),
      );
    });
  }

  @override
  void dispose() {
    _progressTimer?.cancel();
    _navTimer?.cancel();
    _floatController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: const Color(0xFFFAF6F0),
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFFAF6F0),
        body: Stack(
          children: [
            // 1. Home-Matched Warm Cream Background
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFFAF6F0),
                      Color(0xFFFFF3D6),
                      Color(0xFFFAF6F0),
                    ],
                    stops: [0.0, 0.5, 1.0],
                  ),
                ),
              ),
            ),

            // 2. Main Center Content
            Positioned.fill(
              child: SafeArea(
                child: Column(
                  children: [
                    const Spacer(flex: 4),

                    // Floating HD Battle Icon with Home-Matched Maroon & Gold Pulse Rings
                    SizedBox(
                      width: 184.w,
                      height: 184.w,
                      child: AnimatedBuilder(
                        animation: _floatAnimation,
                        builder: (context, child) {
                          return Transform.translate(
                            offset: Offset(0, _floatAnimation.value),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                AnimatedBuilder(
                                  animation: _pulseController,
                                  builder: (context, _) {
                                    final val = _pulseController.value;
                                    return Container(
                                      width: 128.w + (val * 54.w),
                                      height: 128.w + (val * 54.w),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: const Color(0xFF631818)
                                              .withValues(alpha: (1.0 - val) * 0.35),
                                          width: 2,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                AnimatedBuilder(
                                  animation: _pulseController,
                                  builder: (context, _) {
                                    final val = (_pulseController.value + 0.5) % 1.0;
                                    return Container(
                                      width: 128.w + (val * 54.w),
                                      height: 128.w + (val * 54.w),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: const Color(0xFFFFCC00)
                                              .withValues(alpha: (1.0 - val) * 0.55),
                                          width: 2,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                // Dark Maroon & Golden Framed Battle Badge
                                Container(
                                  width: 128.w,
                                  height: 128.w,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF451010),
                                        Color(0xFF6E1A1A),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(32.r),
                                    border: Border.all(
                                      color: const Color(0xFFFFCC00),
                                      width: 2.8,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0xFF2B0707),
                                        offset: Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  padding: EdgeInsets.all(10.r),
                                  child: child,
                                ),
                              ],
                            ),
                          );
                        },
                        child: Image.asset(
                          'assets/icons/battleg.png',
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                          errorBuilder: (_, __, ___) => Icon(
                            Icons.sports_esports_rounded,
                            color: const Color(0xFFFFCC00),
                            size: 56.sp,
                          ),
                        ),
                      ),
                    ),

                    SizedBox(height: 24.h),

                    // Bold Title: Battle Game
                    Text(
                      'Battle Game',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.fredoka(
                        color: const Color(0xFF451010),
                        fontSize: 34.sp,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                      ),
                    ),

                    SizedBox(height: 8.h),

                    // Tagline Pill
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14.w,
                        vertical: 5.h,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF451010),
                        borderRadius: BorderRadius.circular(18.r),
                        border: Border.all(
                          color: const Color(0xFFFFCC00),
                          width: 1.2,
                        ),
                      ),
                      child: Text(
                        '1V1 REAL-TIME QUIZ CLASH',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          color: const Color(0xFFFFCC00),
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),

                    const Spacer(flex: 3),

                    // Dark Maroon & Golden Progress Capsule
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 196.w,
                          height: 11.h,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAF6F0),
                            borderRadius: BorderRadius.circular(12.r),
                            border: Border.all(
                              color: const Color(0xFF451010),
                              width: 1.8,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10.r),
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: _progress.clamp(0.03, 1.0),
                              child: Container(
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Color(0xFFFFCC00),
                                      Color(0xFF631818),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: 10.h),
                        Text(
                          'LOADING ARENA... ${(_progress * 100).toInt()}%',
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF451010),
                            fontSize: 10.5.sp,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.4,
                          ),
                        ),
                      ],
                    ),

                    SizedBox(height: 28.h),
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
