// ignore_for_file: depend_on_referenced_packages
import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/launch_url.dart';
import '../../widgets/common/custom_loading.dart';
import '../../widgets/common/custom_status_popup.dart';
import '../b_splash_stage/splash_service.dart';
import '../../services/trackmyuser_service.dart';
import 'authentication_service.dart';

@RoutePage()
class AuthenticationScreen extends HookWidget {
  const AuthenticationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isGuestLoading = useState<bool>(false);
    final isGoogleLoading = useState<bool>(false);
    final isGooglePressed = useState<bool>(false);
    final isGuestPressed = useState<bool>(false);

    final termsRecognizer = useMemoized(() => TapGestureRecognizer()..onTap = () {
      LaunchUrl.inWeb(
        url: SplashService.urlConfig.termsOfService,
        context: context,
      );
    });
    final privacyRecognizer = useMemoized(() => TapGestureRecognizer()..onTap = () {
      LaunchUrl.inWeb(
        url: SplashService.urlConfig.privacyPolicy,
        context: context,
      );
    });

    useEffect(() {
      return () {
        termsRecognizer.dispose();
        privacyRecognizer.dispose();
      };
    }, [termsRecognizer, privacyRecognizer]);

    final entranceCtrl = useAnimationController(
      duration: const Duration(milliseconds: 950),
    );
    final floatCtrl = useAnimationController(
      duration: const Duration(milliseconds: 2600),
    );

    useEffect(() {
      entranceCtrl.forward();
      floatCtrl.repeat(reverse: true);
      return null;
    }, [entranceCtrl, floatCtrl]);

    final heroScale = CurvedAnimation(
      parent: entranceCtrl,
      curve: const Interval(0.0, 0.62, curve: Curves.easeOutBack),
    );
    final heroFade = CurvedAnimation(
      parent: entranceCtrl,
      curve: const Interval(0.0, 0.42, curve: Curves.easeOut),
    );
    final titleAnim = CurvedAnimation(
      parent: entranceCtrl,
      curve: const Interval(0.18, 0.68, curve: Curves.easeOutCubic),
    );
    final sheetAnim = CurvedAnimation(
      parent: entranceCtrl,
      curve: const Interval(0.22, 0.80, curve: Curves.easeOutCubic),
    );
    final floatAnim = CurvedAnimation(
      parent: floatCtrl,
      curve: Curves.easeInOutSine,
    );

    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          CustomStatusPopup.showAppExit(context: context);
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: Colors.white,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: Colors.white,
          resizeToAvoidBottomInset: true,
          body: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Full-Bleed Home-Matched Golden Yellow Hero Zone
                        Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0xFFFFCC00),
                                Color(0xFFFFDF6B),
                              ],
                            ),
                          ),
                          padding: EdgeInsets.fromLTRB(
                            24.w,
                            topPadding + 32.h,
                            24.w,
                            46.h,
                          ),
                          child: _AuthSingleHeroSection(
                            heroScale: heroScale,
                            heroFade: heroFade,
                            titleAnim: titleAnim,
                            floatAnim: floatAnim,
                          ),
                        ),

                        // 2. Overlapping White Content Sheet with Fading Bottom Grid Structure
                        Expanded(
                          child: AnimatedBuilder(
                            animation: sheetAnim,
                            builder: (context, child) {
                              return Opacity(
                                opacity: sheetAnim.value.clamp(0.0, 1.0),
                                child: Transform.translate(
                                  offset: Offset(0, -24.h + (1.0 - sheetAnim.value) * 38.h),
                                  child: child,
                                ),
                              );
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.only(
                                topLeft: Radius.circular(28.r),
                                topRight: Radius.circular(28.r),
                              ),
                              child: Container(
                                color: Colors.white,
                                child: Stack(
                                  children: [
                                    // Minimal Fading Architectural Grid Structure (No Box / No Shadow)
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      bottom: 0,
                                      height: 120.h,
                                      child: const IgnorePointer(
                                        child: CustomPaint(
                                          painter: _AuthBottomStructurePainter(),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        22.w,
                                        26.h,
                                        22.w,
                                        bottomPadding > 0 ? bottomPadding + 16.h : 24.h,
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                  // 3 Compact Feature Chips
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _buildFeatureChip(
                                          icon: Icons.sports_esports_rounded,
                                          label: 'Games',
                                        ),
                                      ),
                                      SizedBox(width: 8.w),
                                      Expanded(
                                        child: _buildFeatureChip(
                                          icon: Icons.task_alt_rounded,
                                          label: 'Tasks',
                                        ),
                                      ),
                                      SizedBox(width: 8.w),
                                      Expanded(
                                        child: _buildFeatureChip(
                                          icon: Icons.bolt_rounded,
                                          label: 'Rewards',
                                        ),
                                      ),
                                    ],
                                  ),

                                  SizedBox(height: 24.h),

                                  Text(
                                    'Sign in to continue',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 15.sp,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF451010),
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  SizedBox(height: 4.h),
                                  Text(
                                    'Save your progress & scores securely across devices',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.sp,
                                      fontWeight: FontWeight.w500,
                                      color: const Color(0xFF6B6A75),
                                    ),
                                  ),

                                  SizedBox(height: 20.h),

                                  // 1. Primary Google Sign-In Button (Dark Charcoal Pill)
                                  GestureDetector(
                                    onTapDown: (_) {
                                      isGooglePressed.value = true;
                                      HapticFeedback.lightImpact();
                                    },
                                    onTapUp: (_) async {
                                      isGooglePressed.value = false;
                                      if (isGoogleLoading.value || isGuestLoading.value) return;
                                      TrackMyUserService.triggerDynamicEvent(
                                        screen: 'login',
                                        action: 'login_button_click',
                                      );
                                      isGoogleLoading.value = true;
                                      try {
                                        await AuthenticationService.signInWithGoogle(context);
                                      } finally {
                                        isGoogleLoading.value = false;
                                      }
                                    },
                                    onTapCancel: () {
                                      isGooglePressed.value = false;
                                    },
                                    child: AnimatedScale(
                                      scale: isGooglePressed.value ? 0.97 : 1.0,
                                      duration: const Duration(milliseconds: 100),
                                      curve: Curves.easeInOut,
                                      child: Container(
                                        width: double.infinity,
                                        height: 56.h,
                                        padding: EdgeInsets.symmetric(horizontal: 10.w),
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            colors: [Color(0xFF631818), Color(0xFF451010)],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                          borderRadius: BorderRadius.circular(28.r),
                                          border: Border.all(
                                            color: const Color(0xFFFFCC00),
                                            width: 1.6,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFF451010).withValues(alpha: 0.25),
                                              blurRadius: 12,
                                              offset: const Offset(0, 4),
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 38.w,
                                              height: 38.w,
                                              decoration: const BoxDecoration(
                                                color: Colors.white,
                                                shape: BoxShape.circle,
                                              ),
                                              alignment: Alignment.center,
                                              child: isGoogleLoading.value
                                                  ? const GlowLightingSpinner(
                                                      size: 20,
                                                      colors: [
                                                        Color(0xFF451010),
                                                        Color(0xFFFFCC00),
                                                        Color(0xFF631818),
                                                        Color(0xFFFFD54F),
                                                      ],
                                                    )
                                                  : Image.asset(
                                                      'assets/icons/google.png',
                                                      height: 20.h,
                                                    ),
                                            ),
                                            Expanded(
                                              child: Text(
                                                'Continue with Google',
                                                textAlign: TextAlign.center,
                                                style: GoogleFonts.plusJakartaSans(
                                                  fontSize: 15.sp,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                            Container(
                                              width: 32.w,
                                              height: 32.w,
                                              decoration: const BoxDecoration(
                                                color: Color(0xFFFFCC00),
                                                shape: BoxShape.circle,
                                              ),
                                              alignment: Alignment.center,
                                              child: Icon(
                                                Icons.arrow_forward_rounded,
                                                size: 16.sp,
                                                color: const Color(0xFF451010),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                  SizedBox(height: 12.h),

                                  // 2. Secondary Guest Login Button (Warm Beige Pill)
                                  GestureDetector(
                                    onTapDown: (_) {
                                      isGuestPressed.value = true;
                                      HapticFeedback.lightImpact();
                                    },
                                    onTapUp: (_) async {
                                      isGuestPressed.value = false;
                                      if (isGuestLoading.value || isGoogleLoading.value) return;
                                      isGuestLoading.value = true;
                                      try {
                                        await AuthenticationService.signInAnonymously(context);
                                      } finally {
                                        isGuestLoading.value = false;
                                      }
                                    },
                                    onTapCancel: () {
                                      isGuestPressed.value = false;
                                    },
                                    child: AnimatedScale(
                                      scale: isGuestPressed.value ? 0.97 : 1.0,
                                      duration: const Duration(milliseconds: 100),
                                      curve: Curves.easeInOut,
                                      child: Container(
                                        width: double.infinity,
                                        height: 52.h,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFF8E1),
                                          borderRadius: BorderRadius.circular(26.r),
                                          border: Border.all(
                                            color: const Color(0xFFFFCC00),
                                            width: 1.2,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            if (isGuestLoading.value)
                                              const GlowLightingSpinner(
                                                size: 18,
                                                colors: [
                                                  Color(0xFF451010),
                                                  Color(0xFFFFCC00),
                                                  Color(0xFF631818),
                                                  Color(0xFF6B6A75),
                                                ],
                                              )
                                            else
                                              Icon(
                                                Icons.person_outline_rounded,
                                                color: const Color(0xFF451010),
                                                size: 20.sp,
                                              ),
                                            SizedBox(width: 8.w),
                                            Text(
                                              'Continue as Guest',
                                              style: GoogleFonts.plusJakartaSans(
                                                fontSize: 14.5.sp,
                                                fontWeight: FontWeight.w700,
                                                color: const Color(0xFF451010),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                  SizedBox(height: 20.h),

                                  // Contact Support Link
                                  GestureDetector(
                                    onTap: () => LaunchUrl.openSupportMail(
                                      context: context,
                                      subject: 'Login Problem - Game Dost',
                                    ),
                                    child: Padding(
                                      padding: EdgeInsets.only(bottom: 10.h),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            '${'problem-in-login'.tr()} ',
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 12.sp,
                                              color: const Color(0xFF6B6A75),
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          Text(
                                            'contact-us'.tr(),
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 12.sp,
                                              fontWeight: FontWeight.w800,
                                              color: const Color(0xFF451010),
                                              decoration: TextDecoration.underline,
                                              decorationColor: const Color(0xFF451010),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),

                                  // Terms / Privacy Disclosure
                                  Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 12.w),
                                    child: Text.rich(
                                      TextSpan(
                                        text: 'By continuing, you agree to our ',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 10.5.sp,
                                          color: const Color(0xFF6B6A75),
                                          fontWeight: FontWeight.w500,
                                        ),
                                        children: [
                                          TextSpan(
                                            text: 'Terms',
                                            recognizer: termsRecognizer,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontWeight: FontWeight.w700,
                                              color: const Color(0xFF451010),
                                              decoration: TextDecoration.underline,
                                              decorationColor: const Color(0xFF451010),
                                            ),
                                          ),
                                          const TextSpan(text: ' & '),
                                          TextSpan(
                                            text: 'Privacy Policy',
                                            recognizer: privacyRecognizer,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontWeight: FontWeight.w700,
                                              color: const Color(0xFF451010),
                                              decoration: TextDecoration.underline,
                                              decorationColor: const Color(0xFF451010),
                                            ),
                                          ),
                                        ],
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureChip({
    required IconData icon,
    required String label,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF6F0),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color: const Color(0xFFEADFD5),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            color: const Color(0xFF631818),
            size: 15.sp,
          ),
          SizedBox(width: 5.w),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11.5.sp,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF451010),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthSingleHeroSection extends StatelessWidget {
  const _AuthSingleHeroSection({
    required this.heroScale,
    required this.heroFade,
    required this.titleAnim,
    required this.floatAnim,
  });

  final Animation<double> heroScale;
  final Animation<double> heroFade;
  final Animation<double> titleAnim;
  final Animation<double> floatAnim;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Centered Hero Artwork with Entrance Pop + Gentle Floating Loop
        AnimatedBuilder(
          animation: Listenable.merge([heroScale, heroFade, floatAnim]),
          builder: (context, child) {
            final floatOffset = (floatAnim.value - 0.5) * 10.h;
            return Opacity(
              opacity: heroFade.value.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, floatOffset),
                child: Transform.scale(
                  scale: 0.72 + (heroScale.value * 0.28),
                  child: child,
                ),
              ),
            );
          },
          child: Container(
            width: 174.w,
            height: 174.w,
            padding: EdgeInsets.all(10.w),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF631818), Color(0xFF451010)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFFFFCC00),
                width: 2.6,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF451010).withValues(alpha: 0.22),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipOval(
              child: Image.asset(
                'assets/icons/Game_Dost_512.png',
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.sports_esports_rounded,
                  size: 72.sp,
                  color: const Color(0xFFFFCC00),
                ),
              ),
            ),
          ),
        ),

        SizedBox(height: 20.h),

        // Bold App Name & Subtitle Slide-Up + Fade
        AnimatedBuilder(
          animation: titleAnim,
          builder: (context, child) {
            return Opacity(
              opacity: titleAnim.value.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, (1.0 - titleAnim.value) * 20.h),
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
                  fontSize: 26.sp,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF451010),
                  letterSpacing: -0.5,
                ),
              ),
              SizedBox(height: 6.h),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 280.w),
                child: Text(
                  'Play exciting games, complete daily challenges, and climb the leaderboard!',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5.sp,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF4B4A52),
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// DECORATIVE FADING BOTTOM STRUCTURE (MINIMAL ARCHITECTURAL GRID & ACCENTS)
// ---------------------------------------------------------------------------
class _AuthBottomStructurePainter extends CustomPainter {
  const _AuthBottomStructurePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    const int cols = 8;
    final double stepX = w / cols;
    final lineShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        const Color(0xFFE5DAC4).withValues(alpha: 0.0),
        const Color(0xFFE5DAC4).withValues(alpha: 0.55),
      ],
    ).createShader(Rect.fromLTWH(0, 0, w, h));

    final gridPaint = Paint()
      ..shader = lineShader
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    for (int i = 1; i < cols; i++) {
      final x = i * stepX;
      canvas.drawLine(Offset(x, 0), Offset(x, h), gridPaint);
    }

    for (int r = 1; r <= 4; r++) {
      final y = (h / 4.2) * r;
      final t = (y / h).clamp(0.0, 1.0);
      canvas.drawLine(
        Offset(0, y),
        Offset(w, y),
        Paint()
          ..color = const Color(0xFFE5DAC4).withValues(alpha: t * 0.45)
          ..strokeWidth = 1.0,
      );
    }

    final dotPaint = Paint()..color = const Color(0xFF631818).withValues(alpha: 0.35);
    final yellowDotPaint = Paint()..color = const Color(0xFFFFCC00);
    for (int i = 1; i < cols; i++) {
      final x = i * stepX;
      final y = (h / 4.2) * 3;
      canvas.drawCircle(
        Offset(x, y),
        i.isEven ? 2.5 : 1.8,
        i == cols ~/ 2 ? yellowDotPaint : dotPaint,
      );
    }

    canvas.drawRect(
      Rect.fromLTWH(0, h - 6, w, 6),
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0xFFFFCC00).withValues(alpha: 0.0),
            const Color(0xFFFFCC00).withValues(alpha: 0.9),
            const Color(0xFFFFCC00).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, h - 6, w, 6)),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
