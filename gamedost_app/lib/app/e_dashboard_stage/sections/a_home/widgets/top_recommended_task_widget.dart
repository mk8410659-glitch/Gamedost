import 'dart:ui';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../../services/ad_manager.dart';
import '../../../../../utils/constant/constant.dart';
import '../../../../../utils/routes/routes_import.gr.dart';
import '../../../../b_splash_stage/splash_service.dart';
import '../offerwall/model/offerwall_data_model.dart';
import '../offerwall/provider/offerwall_manager.dart';
import '../offerwall/provider/offerwall_provider.dart';
import 'package:lottie/lottie.dart';
import '../../../../../widgets/common/custom_status_popup.dart';

class TopRecommendedTaskWidget extends StatelessWidget {
  const TopRecommendedTaskWidget({
    super.key,
    required this.userId,
    required this.email,
    required this.country,
    this.dailyChallengeWidget,
    this.quickShortcutGridWidget,
  });

  final String userId;
  final String email;
  final String country;
  final Widget? dailyChallengeWidget;
  final Widget? quickShortcutGridWidget;

  @override
  Widget build(BuildContext context) {
    final bool hideDiamondCatch = SplashService.isScreenHidden('diamondCatch');
    final bool hidePlayGames = SplashService.isScreenHidden('playGames');
    final bool hideSuperOffer = SplashService.isScreenHidden('superOffer');
    final bool hideBattleArena = SplashService.isScreenHidden('battleArena');
    final bool hideWatchAndEarn = SplashService.isScreenHidden('watchAndEarn');

    if (hideDiamondCatch && hidePlayGames && hideSuperOffer && hideBattleArena && hideWatchAndEarn && SplashService.playtimeConfig['enabled'] != true) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        // Quick Shortcut Grid
        if (dailyChallengeWidget != null) ...[
          SizedBox(height: 14.h),
          dailyChallengeWidget!,
        ],
        if (quickShortcutGridWidget != null) ...[
          quickShortcutGridWidget!,
        ],

        // 3. Battle Arena Card
        if (!hideBattleArena) ...[
          SizedBox(height: 12.h),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.w),
            child: _buildBattleArenaCard(context),
          ),
        ],

        // 3. Admin PlayTime Banner Card (Positioned directly below Battle Arena)
        if (SplashService.playtimeConfig['enabled'] == true) ...[
          SizedBox(height: 16.h),
          _PlayTimeBannerWidget(userId: userId, email: email),
        ],

        // 4. Pastel Organic Horizontal Pair below PlayTime: Play Games (Left) & Watch Video (Right)
        if (!hidePlayGames || !hideWatchAndEarn) ...[
          SizedBox(height: 16.h),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 14.w),
            child: Row(
              children: [
                if (!hidePlayGames)
                  Expanded(
                    child: _buildPlayGamesSlantedCard(context),
                  ),
                if (!hidePlayGames && !hideWatchAndEarn)
                  SizedBox(width: 10.w),
                if (!hideWatchAndEarn)
                  Expanded(
                    child: _buildWatchVideoSlantedCard(context),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMegaOfferCard(BuildContext context) {
    return _PopScaleButton(
      scaleDown: 0.96,
      onTap: () {
        HapticFeedback.lightImpact();
        if (!SplashService.isScreenEnabled('superOffer')) {
          _showUpcomingBottomSheet(context, 'Super Offer');
          return;
        }
        AdManager().handleButtonClickAd(
          context: context,
          isButtonEnabled: AdKeys.isSuperOfferCardClickAdEnabled,
          onProceed: () {
            if (!context.mounted) return;
            AutoRouter.of(context).push(
              SuperOfferScreenRoute(userId: userId),
            );
          },
        );
      },
      child: _PastelOrganicFeatureCard(
        backgroundColor: const Color(0xFFFCE2E7),
        accentColor: const Color(0xFFD62F4B),
        pillColor: const Color(0xFFF7CED6),
        title: 'Super Offers',
        subtitle: 'Complete missions & hit milestones',
        pillIconAsset: 'assets/icons/money.png',
        pillText: 'Upto 100K+ Coins',
        artwork: Hero(
          tag: 'mega_offer_banner',
          child: Image.asset(
            'assets/icons/super.png',
            width: 126.w,
            height: 126.w,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Icon(
              Icons.star_rounded,
              color: const Color(0xFFD62F4B),
              size: 56.w,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGameDostCard(BuildContext context) {
    return _PopScaleButton(
      scaleDown: 0.96,
      onTap: () {
        HapticFeedback.lightImpact();
        if (!SplashService.isScreenEnabled('diamondCatch')) {
          _showUpcomingBottomSheet(context, 'Arrow Wave');
          return;
        }
        AdManager().handleButtonClickAd(
          context: context,
          isButtonEnabled: AdKeys.isArrowWaveCardClickAdEnabled,
          onProceed: () {
            if (!context.mounted) return;
            final config = SplashService.superOfferConfig;
            AutoRouter.of(context).push(
              ArrowWaveScreenRoute(
                userId: userId,
                installGems: (config['installGems'] as num?)?.toInt() ?? 2,
                gameGems: (config['gameGems'] as num?)?.toInt() ?? 1,
                dailyGemsForInstall: (config['dailyGemsForInstall'] as num?)?.toInt() ?? 10,
                gemsRequired: (config['gemsRequired'] is num)
                    ? (config['gemsRequired'] as num).toInt()
                    : (int.tryParse(config['gemsRequired']?.toString().split(',').first.trim() ?? '') ?? 0),
              ),
            );
          },
        );
      },
      child: _PastelOrganicFeatureCard(
        backgroundColor: const Color(0xFFE7E2FF),
        accentColor: const Color(0xFF7B6CF6),
        pillColor: const Color(0xFFD8D0FA),
        title: 'Arrow Wave',
        subtitle: 'Stack blocks & win gems',
        pillIconAsset: 'assets/icons/value.png',
        pillText: 'Get upto 100K+',
        artwork: const ArrowWaveMiniArtwork(),
      ),
    );
  }

  Widget _buildBattleArenaCard(BuildContext context) {
    return _PopScaleButton(
      scaleDown: 0.96,
      onTap: () {
        if (!SplashService.isScreenEnabled('battleArena')) {
          _showUpcomingBottomSheet(context, 'Battle Arena');
          return;
        }
        AdManager().handleButtonClickAd(
          context: context,
          isButtonEnabled: AdKeys.isBattlePandaCardClickAdEnabled,
          onProceed: () {
            if (!context.mounted) return;
            AutoRouter.of(context).push(
              BattleArenaSplashScreenRoute(
                userId: userId,
                email: email,
              ),
            );
          },
        );
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const _BattleGameShowcaseCard(),

          // Upcoming Badge
          if (!SplashService.isScreenEnabled('battleArena'))
            Positioned(
              top: 10.h,
              right: 12.w,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.5.h),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFCC00).withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(8.r),
                  border: Border.all(
                    color: const Color(0xFF451010).withValues(alpha: 0.35),
                    width: 1,
                  ),
                ),
                child: Text(
                  'UPCOMING',
                  style: GoogleFonts.outfit(
                    color: const Color(0xFF451010),
                    fontSize: 7.5.sp,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPlayGamesSlantedCard(BuildContext context) {
    return _PopScaleButton(
      scaleDown: 0.96,
      onTap: () {
        HapticFeedback.lightImpact();
        if (!SplashService.isScreenEnabled('playGames')) {
          _showUpcomingBottomSheet(context, 'Play Games');
          return;
        }
        AdManager().handleButtonClickAd(
          context: context,
          isButtonEnabled: AdKeys.isPlayGamesCardClickAdEnabled,
          onProceed: () {
            if (!context.mounted) return;
            AutoRouter.of(context).push(
              PlayGamesScreenRoute(userId: userId),
            );
          },
        );
      },
      child: _CompactPastelFeatureCard(
        backgroundColor: const Color(0xFFE2F6EC),
        accentColor: const Color(0xFF16A34A),
        pillColor: const Color(0xFFCAEDD9),
        title: 'Play Games',
        pillIconAsset: 'assets/icons/money.png',
        pillText: 'Upto 500 coins',
        artwork: Image.asset(
          'assets/icons/Glossy Crowned Arcade Joystick Sticker.png',
          width: 78.w,
          height: 78.w,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => Image.asset(
            'assets/icons/plygames.png',
            width: 78.w,
            height: 78.w,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }

  Widget _buildWatchVideoSlantedCard(BuildContext context) {
    return _PopScaleButton(
      scaleDown: 0.96,
      onTap: () {
        HapticFeedback.lightImpact();
        if (!SplashService.isScreenEnabled('watchAndEarn')) {
          _showUpcomingBottomSheet(context, 'Watch Video');
          return;
        }
        AdManager().handleButtonClickAd(
          context: context,
          isButtonEnabled: AdKeys.isWatchVideoCardClickAdEnabled,
          onProceed: () {
            if (!context.mounted) return;
            AutoRouter.of(context).push(
              WatchVideoScreenRoute(
                email: email,
                userId: userId,
                country: country,
              ),
            );
          },
        );
      },
      child: _CompactPastelFeatureCard(
        backgroundColor: const Color(0xFFE0F2FE),
        accentColor: const Color(0xFF0284C7),
        pillColor: const Color(0xFFC5E6FC),
        title: 'Watch Video',
        pillIconAsset: 'assets/icons/money.png',
        pillText: 'Get daily',
        artwork: Image.asset(
          'assets/icons/Glossy Clapperboard Play Reward Icon.png',
          width: 78.w,
          height: 78.w,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => Image.asset(
            'assets/icons/watchvideo.png',
            width: 78.w,
            height: 78.w,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Icon(
              Icons.play_circle_filled_rounded,
              color: const Color(0xFF0284C7),
              size: 40.w,
            ),
          ),
        ),
      ),
    );
  }

  void _showUpcomingBottomSheet(BuildContext context, [String featureName = 'This feature']) {
    CustomStatusPopup.showComingSoon(
      context: context,
      title: '$featureName Coming Soon!',
      message: '$featureName feature is currently under active development and will be available very soon.',
    );
  }
}

class _ShimmeringTitle extends StatefulWidget {
  final String text;
  final double fontSize;
  final List<Color> colors;

  const _ShimmeringTitle({
    required this.text,
    required this.fontSize,
    required this.colors,
  });

  @override
  State<_ShimmeringTitle> createState() => _ShimmeringTitleState();
}

class _ShimmeringTitleState extends State<_ShimmeringTitle>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final double value = _controller.value;
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (Rect bounds) {
            return LinearGradient(
              begin: Alignment(value * 3.6 - 1.8, 0),
              end: Alignment(value * 3.6 - 0.6, 0),
              colors: widget.colors,
            ).createShader(bounds);
          },
          child: Text(
            widget.text,
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: widget.fontSize.sp,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
        );
      },
    );
  }
}

class _ShimmerCardWrapper extends StatefulWidget {
  final Widget child;
  const _ShimmerCardWrapper({required this.child});

  @override
  State<_ShimmerCardWrapper> createState() => _ShimmerCardWrapperState();
}

class _ShimmerCardWrapperState extends State<_ShimmerCardWrapper>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return widget.child;
      },
    );
  }
}


class _GlossyActionButton extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final List<Color> gradientColors;
  final Color borderColor;
  final Color shadowColor;
  final IconData icon;

  const _GlossyActionButton({
    required this.label,
    required this.onTap,
    required this.gradientColors,
    required this.borderColor,
    required this.shadowColor,
    required this.icon,
  });

  @override
  State<_GlossyActionButton> createState() => _GlossyActionButtonState();
}

class _GlossyActionButtonState extends State<_GlossyActionButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) {
        setState(() => _isPressed = true);
        HapticFeedback.lightImpact();
      },
      onTapUp: (_) {
        setState(() => _isPressed = false);
        widget.onTap();
      },
      onTapCancel: () {
        setState(() => _isPressed = false);
      },
      child: AnimatedScale(
        scale: _isPressed ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeInOut,
        child: SizedBox(
          width: double.infinity,
          height: 36.h,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // 1. Skewed Glossy Glowing Button Base
              Positioned.fill(
                child: Transform(
                  transform: Matrix4.skewX(-0.16),
                  alignment: Alignment.center,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: widget.gradientColors,
                      ),
                      borderRadius: BorderRadius.circular(10.r),
                      border: Border.all(
                        color: widget.borderColor,
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: widget.shadowColor.withValues(
                            alpha: _isPressed ? 0.25 : 0.55,
                          ),
                          blurRadius: _isPressed ? 6 : 12,
                          spreadRadius: _isPressed ? 0 : 1,
                          offset: Offset(0, _isPressed ? 2 : 4),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: const CustomPaint(
                      painter: _GlossyButtonOverlayPainter(),
                    ),
                  ),
                ),
              ),

              // 2. Center Content (Icon + Text)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    widget.icon,
                    color: Colors.white,
                    size: 13.sp,
                  ),
                  SizedBox(width: 6.w),
                  Text(
                    widget.label,
                    style: GoogleFonts.outfit(
                      color: Colors.white,
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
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
}

class _GlossyButtonOverlayPainter extends CustomPainter {
  const _GlossyButtonOverlayPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Top sweeping curved glass reflection
    final wavePath = Path();
    wavePath.moveTo(0, 0);
    wavePath.lineTo(w, 0);
    wavePath.lineTo(w, h * 0.36);
    wavePath.cubicTo(
      w * 0.70, h * 0.46,
      w * 0.35, h * 0.68,
      0, h * 0.42,
    );
    wavePath.close();

    final wavePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.42),
          Colors.white.withValues(alpha: 0.08),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.7, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, w, h * 0.68));

    canvas.drawPath(wavePath, wavePaint);

    // 2. Top-left oval bright specular reflection dot / pill
    final dotRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(20.w, 4.5.h, 18.w, 5.h),
      Radius.circular(3.r),
    );
    final dotPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.90);
    canvas.drawRRect(dotRect, dotPaint);

    // 3. Bottom-right subtle reflection crescent
    final bottomPath = Path();
    bottomPath.moveTo(w * 0.65, h);
    bottomPath.cubicTo(
      w * 0.80, h * 0.85,
      w * 0.92, h * 0.80,
      w, h * 0.68,
    );
    bottomPath.lineTo(w, h);
    bottomPath.close();

    final bottomPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomRight,
        end: Alignment.topLeft,
        colors: [
          Colors.white.withValues(alpha: 0.25),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(w * 0.65, h * 0.68, w * 0.35, h * 0.32));

    canvas.drawPath(bottomPath, bottomPaint);
  }

  @override
  bool shouldRepaint(covariant _GlossyButtonOverlayPainter oldDelegate) => false;
}







class _PopScaleButton extends StatefulWidget {
  const _PopScaleButton({
    required this.onTap,
    required this.child,
    this.scaleDown = 0.92,
  });

  final VoidCallback onTap;
  final Widget child;
  final double scaleDown;

  @override
  State<_PopScaleButton> createState() => _PopScaleButtonState();
}

class _PopScaleButtonState extends State<_PopScaleButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        setState(() => _isPressed = true);
        HapticFeedback.lightImpact();
      },
      onTapUp: (_) {
        setState(() => _isPressed = false);
        widget.onTap();
      },
      onTapCancel: () {
        setState(() => _isPressed = false);
      },
      child: AnimatedScale(
        scale: _isPressed ? widget.scaleDown : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeInOutBack,
        child: widget.child,
      ),
    );
  }
}

class _PlayTimeBannerWidget extends HookWidget {
  const _PlayTimeBannerWidget({
    required this.userId,
    required this.email,
  });

  final String userId;
  final String email;

  @override
  Widget build(BuildContext context) {
    final config = SplashService.playtimeConfig;
    final bool isEnabled = config['enabled'] == true;
    final String targetName = (config['offerwallName'] ?? config['taskName'] ?? config['provider'] ?? 'playtimeAds').toString().trim();

    if (!isEnabled) {
      return const SizedBox.shrink();
    }

    final OfferwallProvider? targetProvider = useMemoized(() {
      if (targetName.isEmpty) return null;

      final allOffers = [
        ...OfferwallManager.getOffersByCategory(category: OfferwallCategory.task),
        ...OfferwallManager.getOffersByCategory(category: OfferwallCategory.survey),
      ];
      for (final provider in allOffers) {
        final cleanP = provider.name.toLowerCase().replaceAll(' ', '').replaceAll('-', '').replaceAll('_', '');
        final cleanT = targetName.toLowerCase().replaceAll(' ', '').replaceAll('-', '').replaceAll('_', '');
        if (cleanP == cleanT) {
          return provider;
        }
      }

      final fallbackProvider = OfferwallManager.getProviderByName(targetName);
      if (fallbackProvider != null) {
        final modelConfig = OffersDataModel.fromMap(config);
        fallbackProvider.attachConfig(modelConfig);
        fallbackProvider.enabled = modelConfig.enabled;
        return fallbackProvider;
      }

      return null;
    }, [targetName, config]);

    final String title = (config['title'] ?? 'PlayTime').toString();

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: _PopScaleButton(
        scaleDown: 0.96,
        onTap: () async {
          HapticFeedback.lightImpact();
          if (targetProvider != null) {
            await targetProvider.init(userId: userId);
            if (!context.mounted) return;
            await targetProvider.show(
              context: context,
              userId: userId,
              email: email,
            );
          } else {
            AutoRouter.of(context).push(
              SuperOfferScreenRoute(userId: userId),
            );
          }
        },
        child: _PastelOrganicFeatureCard(
          backgroundColor: const Color(0xFFE0F7F4),
          accentColor: const Color(0xFF0D9488),
          pillColor: const Color(0xFFC2ECE6),
          title: title,
          subtitle: 'Play games & get coins per min',
          pillIconAsset: 'assets/icons/money.png',
          pillText: 'Get coins per min',
          artwork: Hero(
            tag: 'playtime_banner_graphic',
            child: Image.asset(
              'assets/icons/PLATIME.png',
              width: 126.w,
              height: 126.w,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Image.asset(
                'assets/icons/playtimegame.png',
                width: 126.w,
                height: 126.w,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.sports_esports_rounded,
                  color: const Color(0xFF0D9488),
                  size: 56.w,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ArrowWaveMiniArtwork extends StatefulWidget {
  const ArrowWaveMiniArtwork({super.key});

  @override
  State<ArrowWaveMiniArtwork> createState() => ArrowWaveMiniArtworkState();
}

class ArrowWaveMiniArtworkState extends State<ArrowWaveMiniArtwork>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 112.w,
      height: 108.w,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) => CustomPaint(
          painter: _MiniArrowWavePainter(progress: _ctrl.value),
        ),
      ),
    );
  }
}

class _MiniArrowWavePainter extends CustomPainter {
  final double progress;
  _MiniArrowWavePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final double cx = size.width / 2;
    final double baseY = size.height - 10;

    // Ground shadow oval
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, baseY + 3),
          width: size.width * 0.78,
          height: 10,
        ),
        const Radius.circular(6),
      ),
      Paint()..color = const Color(0xFF262426).withValues(alpha: 0.14),
    );

    const List<Color> blockColors = [
      Color(0xFFFF7A8A), // Coral
      Color(0xFFFFB347), // Amber
      Color(0xFFFFD84D), // Gold
      Color(0xFF4AD295), // Mint
      Color(0xFF4FC3F7), // Sky
    ];

    const double bh = 16;
    const List<double> widths = [74, 64, 54, 46];
    for (int i = 0; i < widths.length; i++) {
      final double y = baseY - (i + 1) * (bh + 2);
      _drawMiniBlock(canvas, cx - widths[i] / 2, y, widths[i], bh, blockColors[i]);
    }

    // Animated sliding + dropping top block
    const double topW = 42;
    final double stackY = baseY - 5 * (bh + 2);
    double dx = 0;
    double dy = -12;
    double glow = 0;

    if (progress < 0.55) {
      final double t = progress / 0.55;
      dx = (t < 0.5 ? (t * 2) : (2 - t * 2)) * 28 - 14;
      dy = -14;
    } else if (progress < 0.72) {
      final double t = (progress - 0.55) / 0.17;
      dx = 0;
      dy = -14 * (1 - t);
    } else if (progress < 0.88) {
      final double t = (progress - 0.72) / 0.16;
      dx = 0;
      dy = 0;
      glow = 1.0 - t;
    } else {
      final double t = (progress - 0.88) / 0.12;
      dx = -14 * t;
      dy = -14 * t;
    }

    _drawMiniBlock(canvas, cx - topW / 2 + dx, stackY + dy, topW, bh, blockColors[4]);

    if (glow > 0) {
      final Paint sp = Paint()
        ..color = const Color(0xFFFFD84D).withValues(alpha: glow);
      canvas.drawCircle(Offset(cx - 26 - (1 - glow) * 10, stackY + 6), 3.2 * glow, sp);
      canvas.drawCircle(Offset(cx + 26 + (1 - glow) * 10, stackY + 6), 3.2 * glow, sp);
      canvas.drawCircle(Offset(cx, stackY - 8 - (1 - glow) * 8), 2.8 * glow, sp);
    }
  }

  void _drawMiniBlock(
    Canvas canvas,
    double x,
    double y,
    double w,
    double h,
    Color color,
  ) {
    final RRect outer = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, w, h),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      outer.shift(const Offset(0, 2)),
      Paint()..color = const Color(0xFF262426).withValues(alpha: 0.18),
    );
    canvas.drawRRect(outer, Paint()..color = color);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x + 2, y + 1.5, w - 4, h * 0.34),
        const Radius.circular(3),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.42),
    );
    canvas.drawRRect(
      outer,
      Paint()
        ..color = const Color(0xFF262426).withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniArrowWavePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _LeftToRightShimmerSheen extends HookWidget {
  const _LeftToRightShimmerSheen({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ctrl = useAnimationController(
      duration: const Duration(milliseconds: 2400),
    );

    useEffect(() {
      ctrl.repeat();
      return null;
    }, [ctrl]);

    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, child) {
        final value = ctrl.value;
        return ShaderMask(
          blendMode: BlendMode.srcOver,
          shaderCallback: (bounds) {
            final double startX = (value * 2.5 - 0.75) * bounds.width;
            final double endX = startX + bounds.width * 0.45;
            return LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                Colors.transparent,
                Colors.white.withValues(alpha: 0.05),
                Colors.white.withValues(alpha: 0.35),
                Colors.white.withValues(alpha: 0.05),
                Colors.transparent,
              ],
              stops: const [0.0, 0.25, 0.5, 0.75, 1.0],
            ).createShader(Rect.fromLTRB(startX, 0, endX, bounds.height));
          },
          child: child,
        );
      },
      child: child,
    );
  }
}






class _PastelOrganicFeatureCard extends StatelessWidget {
  const _PastelOrganicFeatureCard({
    required this.backgroundColor,
    required this.accentColor,
    required this.pillColor,
    required this.title,
    required this.subtitle,
    required this.pillIconAsset,
    required this.pillText,
    required this.artwork,
  });

  final Color backgroundColor;
  final Color accentColor;
  final Color pillColor;
  final String title;
  final String subtitle;
  final String pillIconAsset;
  final String pillText;
  final Widget artwork;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 158.h,
      width: double.infinity,
      child: CustomPaint(
        painter: _PastelOrganicCardPainter(
          backgroundColor: backgroundColor,
          accentColor: accentColor,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(22.w, 18.h, 14.w, 14.h),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Right-side large 3D artwork overlapping the curved accent swoosh
              Positioned(
                right: 4.w,
                bottom: 0.h,
                top: 0.h,
                child: IgnorePointer(
                  child: Center(child: artwork),
                ),
              ),

              // Left content column (wide, clean, zero overlap with artwork)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                right: 128.w,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            color: const Color(0xFF262426),
                            fontSize: 21.sp,
                            fontWeight: FontWeight.w700,
                            height: 1.1,
                            letterSpacing: -0.2,
                          ),
                        ),
                        SizedBox(height: 4.h),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            color: const Color(0xFF4B4A52),
                            fontSize: 12.sp,
                            fontWeight: FontWeight.w400,
                            height: 1.22,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                          decoration: BoxDecoration(
                            color: pillColor,
                            borderRadius: BorderRadius.circular(24.r),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Image.asset(
                                pillIconAsset,
                                width: 17.w,
                                height: 17.w,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                              ),
                              SizedBox(width: 6.w),
                              Flexible(
                                child: Text(
                                  pillText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.outfit(
                                    color: const Color(0xFF262426),
                                    fontSize: 11.sp,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: 10.h),
                        Container(
                          width: 30.w,
                          height: 30.w,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: accentColor,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            color: Colors.white,
                            size: 20.sp,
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
      ),
    );
  }
}

class _PastelOrganicCardPainter extends CustomPainter {
  const _PastelOrganicCardPainter({
    required this.backgroundColor,
    required this.accentColor,
  });

  final Color backgroundColor;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Wide organic pastel banner silhouette matching the uploaded reference
    final bgPath = Path()
      ..moveTo(w * 0.08, h * 0.03)
      ..quadraticBezierTo(w * 0.34, h * 0.09, w * 0.60, h * 0.03)
      ..quadraticBezierTo(w * 0.80, h * 0.00, w * 0.92, h * 0.04)
      ..quadraticBezierTo(w * 0.99, h * 0.06, w * 0.99, h * 0.28)
      ..quadraticBezierTo(w * 0.97, h * 0.52, w * 0.99, h * 0.78)
      ..quadraticBezierTo(w * 0.99, h * 0.97, w * 0.91, h * 0.97)
      ..quadraticBezierTo(w * 0.62, h * 0.92, w * 0.36, h * 0.97)
      ..quadraticBezierTo(w * 0.16, h * 1.00, w * 0.06, h * 0.96)
      ..quadraticBezierTo(w * 0.00, h * 0.93, w * 0.01, h * 0.72)
      ..quadraticBezierTo(w * 0.03, h * 0.48, w * 0.01, h * 0.24)
      ..quadraticBezierTo(w * 0.00, h * 0.02, w * 0.08, h * 0.03)
      ..close();

    final bgPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(bgPath, bgPaint);

    // Clip decorative right swoosh inside the card path
    canvas.save();
    canvas.clipPath(bgPath);

    final swooshPath = Path()
      ..moveTo(w * 0.56, h * 0.03)
      ..quadraticBezierTo(w * 0.96, h * 0.18, w * 0.99, h * 0.62)
      ..quadraticBezierTo(w * 0.96, h * 0.99, w * 0.54, h * 0.98)
      ..quadraticBezierTo(w * 0.76, h * 0.66, w * 0.56, h * 0.03)
      ..close();

    final swooshPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          accentColor.withValues(alpha: 0.06),
          accentColor.withValues(alpha: 0.85),
        ],
      ).createShader(Rect.fromLTWH(w * 0.5, 0, w * 0.5, h));
    canvas.drawPath(swooshPath, swooshPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PastelOrganicCardPainter oldDelegate) {
    return oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.accentColor != accentColor;
  }
}

class _CompactPastelFeatureCard extends StatelessWidget {
  const _CompactPastelFeatureCard({
    required this.backgroundColor,
    required this.accentColor,
    required this.pillColor,
    required this.title,
    required this.pillIconAsset,
    required this.pillText,
    required this.artwork,
  });

  final Color backgroundColor;
  final Color accentColor;
  final Color pillColor;
  final String title;
  final String pillIconAsset;
  final String pillText;
  final Widget artwork;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 146.h,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF631818), Color(0xFF451010)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24.r),
      ),
      child: Stack(
        children: [
          // Bottom-right yellow circle (Ellipse 92.png) behind artwork
          Positioned(
            right: -24.w,
            bottom: -26.h,
            child: Image.asset(
              'assets/icons/Ellipse 92.png',
              width: 122.w,
              height: 122.w,
              fit: BoxFit.fill,
            ),
          ),

          // Artwork positioned cleanly bottom-right
          Positioned(
            right: 4.w,
            bottom: 4.h,
            child: IgnorePointer(child: artwork),
          ),

          // Top-left title + bottom-left badge & arrow button
          Padding(
            padding: EdgeInsets.fromLTRB(14.w, 14.h, 12.w, 12.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        color: Colors.white,
                        fontSize: 15.5.sp,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20.r),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            pillIconAsset,
                            width: 13.w,
                            height: 13.w,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                          ),
                          SizedBox(width: 4.w),
                          Text(
                            pillText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.outfit(
                              color: const Color(0xFF262426),
                              fontSize: 9.sp,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                Container(
                  width: 28.w,
                  height: 28.w,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: const Color(0xFF451010),
                    size: 18.sp,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TicketDashLinePainter extends CustomPainter {
  final Color color;
  _TicketDashLinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = size.height
      ..strokeCap = StrokeCap.round;
    const double dashWidth = 6.0;
    const double dashGap = 5.0;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(x + dashWidth, size.height / 2),
        paint,
      );
      x += dashWidth + dashGap;
    }
  }

  @override
  bool shouldRepaint(covariant _TicketDashLinePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _BattleGameShowcaseCard extends StatelessWidget {
  const _BattleGameShowcaseCard();

  Widget _buildOutlinedWord(String text, Color fillColor, double fontSize) {
    final TextStyle baseStyle = GoogleFonts.outfit(
      fontSize: fontSize,
      fontWeight: FontWeight.w900,
      height: 0.94,
      letterSpacing: -0.4,
    );
    return Stack(
      children: [
        Text(
          text,
          style: baseStyle.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4.2
              ..color = const Color(0xFF451010),
          ),
        ),
        Text(
          text,
          style: baseStyle.copyWith(color: fillColor),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26.r),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF451010).withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26.r),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Container(
            color: const Color(0xFF451010),
            child: Stack(
              children: [
                // Right Side: 3D Gaming Characters, Trophy & VS Shield
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: 210.w,
                  child: Hero(
                    tag: 'battle_ninja_lottie',
                    child: Image.asset(
                      'assets/icons/battle_game_characters.jpg',
                      fit: BoxFit.cover,
                      alignment: Alignment.center,
                    ),
                  ),
                ),

                // Left Side: Smooth Curved Warm Cream Panel with Golden Trim
                Positioned.fill(
                  child: CustomPaint(
                    painter: const _BattleGameSplitCardPainter(),
                  ),
                ),

                // Left Content: Crown, 3D "Battle Game" Title, Subtitle & Golden CTA
                Positioned(
                  left: 12.w,
                  top: 8.h,
                  bottom: 10.h,
                  width: 158.w,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Crown + Stacked "Battle Game" Badge
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.workspace_premium_rounded,
                            color: const Color(0xFFFFCC00),
                            size: 24.sp,
                          ),
                          Transform.translate(
                            offset: Offset(0, -3.h),
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 12.w,
                                vertical: 5.h,
                              ),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF631818), Color(0xFF451010)],
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                ),
                                borderRadius: BorderRadius.circular(14.r),
                                border: Border.all(
                                  color: const Color(0xFFFFCC00),
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF451010)
                                        .withValues(alpha: 0.25),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildOutlinedWord(
                                    'Battle',
                                    Colors.white,
                                    21.sp,
                                  ),
                                  _buildOutlinedWord(
                                    'Game',
                                    const Color(0xFFFFCC00),
                                    21.sp,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),

                      // Subtitle
                      Text(
                        'Enter the arena & win epic battles',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF451010),
                          fontSize: 9.8.sp,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),

                      // Golden Pill CTA Button (shifted slightly left)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: EdgeInsets.fromLTRB(5.w, 4.h, 5.w, 4.h),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFFDD33), Color(0xFFF59E0B)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                            borderRadius: BorderRadius.circular(30.r),
                            border: Border.all(
                              color: const Color(0xFFB45309),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF451010)
                                    .withValues(alpha: 0.2),
                                blurRadius: 6,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Image.asset(
                                'assets/icons/money.png',
                                width: 17.w,
                                height: 17.w,
                                fit: BoxFit.contain,
                              ),
                              SizedBox(width: 4.w),
                              Flexible(
                                child: Text(
                                  'Play & Win coins',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.outfit(
                                    color: const Color(0xFF451010),
                                    fontSize: 10.sp,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              SizedBox(width: 4.w),
                              Container(
                                width: 18.w,
                                height: 18.w,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF451010),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.chevron_right_rounded,
                                  color: Colors.white,
                                  size: 14.sp,
                                ),
                              ),
                            ],
                          ),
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
    );
  }
}

class _BattleGameSplitCardPainter extends CustomPainter {
  const _BattleGameSplitCardPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    final Path leftPanelPath = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.48, 0)
      ..cubicTo(
        w * 0.56,
        h * 0.28,
        w * 0.56,
        h * 0.72,
        w * 0.46,
        h,
      )
      ..lineTo(0, h)
      ..close();

    // Golden accent curve border behind the cream panel
    final Path trimPath = Path()
      ..moveTo(w * 0.48, 0)
      ..cubicTo(
        w * 0.56,
        h * 0.28,
        w * 0.56,
        h * 0.72,
        w * 0.46,
        h,
      );

    canvas.drawPath(
      trimPath,
      Paint()
        ..color = const Color(0xFFFFCC00)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.0,
    );

    final Paint panelPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFFFFFFF),
          Color(0xFFFAF6F0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w * 0.56, h));

    canvas.drawPath(leftPanelPath, panelPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BottomRightYellowCornerPainter extends CustomPainter {
  const _BottomRightYellowCornerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    final Path path = Path()
      ..moveTo(w, h)
      ..lineTo(w - 90, h)
      ..quadraticBezierTo(w - 92, h - 84, w, h - 86)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFFCC00)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
