import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../services/launch_url.dart';
import '../../../../../widgets/common/custom_toast.dart';
import '../../../../../widgets/common/screen_banner_widget.dart';
import '../../../../../widgets/ads/topon_native_ad_card.dart';
import '../../../../../utils/constant/constant.dart';
import '../../../../b_splash_stage/splash_service.dart';
import 'model/offerwall_data_model.dart';
import 'provider/offerwall_manager.dart';
import 'provider/offerwall_provider.dart';
import '../../../../../services/trackmyuser_service.dart';

class OfferwallTheme {
  final Color primaryColor;
  final Color backgroundColor;
  final Color borderColor;
  final String bgAsset;
  final double bgAssetSize;

  const OfferwallTheme({
    required this.primaryColor,
    required this.backgroundColor,
    required this.borderColor,
    required this.bgAsset,
    this.bgAssetSize = 100,
  });
}

OfferwallTheme getOfferwallTheme(String name) {
  final cleanName = name.toLowerCase().replaceAll(' ', '').replaceAll('-', '').replaceAll('_', '');
  switch (cleanName) {
    case 'tapjoy':
      return const OfferwallTheme(
        primaryColor: Color(0xFFE22119),
        backgroundColor: Color(0xFFFDECE9),
        borderColor: Color(0xFFF88E6D),
        bgAsset: 'assets/icons/tapjoy-logo.png',
        bgAssetSize: 120,
      );
    case 'sushiads':
      return const OfferwallTheme(
        primaryColor: Color(0xFFFF3B30),
        backgroundColor: Color(0xFFFFF3E0),
        borderColor: Color(0xFFFF8A65),
        bgAsset: 'assets/icons/sushiads-logo.png',
        bgAssetSize: 130,
      );
    case 'notik':
    case 'notikme':
      return const OfferwallTheme(
        primaryColor: Color(0xFF009688),
        backgroundColor: Color(0xFFE0F2F1),
        borderColor: Color(0xFF4DB6AC),
        bgAsset: 'assets/icons/notik-logo.png',
        bgAssetSize: 120,
      );
    case 'cpidroid':
      return const OfferwallTheme(
        primaryColor: Color(0xFF689F38),
        backgroundColor: Color(0xFFF1F8E9),
        borderColor: Color(0xFF9CCC65),
        bgAsset: 'assets/icons/cpidroid-logo.png',
        bgAssetSize: 130,
      );
    case 'taskwall':
      return const OfferwallTheme(
        primaryColor: Color(0xFF007AFF),
        backgroundColor: Color(0xFFE1F5FE),
        borderColor: Color(0xFF64B5F6),
        bgAsset: 'assets/icons/taskwall-logo.png',
        bgAssetSize: 120,
      );
    case 'adjoe':
      return const OfferwallTheme(
        primaryColor: Color(0xFF5856D6),
        backgroundColor: Color(0xFFEDE7F6),
        borderColor: Color(0xFF9575CD),
        bgAsset: 'assets/icons/adjoe-logo.png',
        bgAssetSize: 160,
      );
    case 'pubscale':
      return const OfferwallTheme(
        primaryColor: Color(0xFF008080),
        backgroundColor: Color(0xFFE0F2F1),
        borderColor: Color(0xFF4DB6AC),
        bgAsset: 'assets/icons/pubscale-logo.png',
        bgAssetSize: 130,
      );
    case 'timewall':
      return const OfferwallTheme(
        primaryColor: Color(0xFF1565C0),
        backgroundColor: Color(0xFFE3F2FD),
        borderColor: Color(0xFF64B5F6),
        bgAsset: 'assets/icons/timewall-logo.png',
        bgAssetSize: 130,
      );
    case 'wannads':
      return const OfferwallTheme(
        primaryColor: Color(0xFFEF6C00),
        backgroundColor: Color(0xFFFFF3E0),
        borderColor: Color(0xFFFFB74D),
        bgAsset: 'assets/icons/wannads-logo.png',
        bgAssetSize: 130,
      );
    case 'bitlabs':
      return const OfferwallTheme(
        primaryColor: Color(0xFF0277BD),
        backgroundColor: Color(0xFFE1F5FE),
        borderColor: Color(0xFF4FC3F7),
        bgAsset: 'assets/icons/bitlabs-logo.png',
        bgAssetSize: 130,
      );
    case 'cpxresearch':
      return const OfferwallTheme(
        primaryColor: Color(0xFF0288D1),
        backgroundColor: Color(0xFFE1F5FE),
        borderColor: Color(0xFF4FC3F7),
        bgAsset: 'assets/icons/cpxresearch-logo.png',
        bgAssetSize: 130,
      );
    case 'lootably':
      return const OfferwallTheme(
        primaryColor: Color(0xFFC62828),
        backgroundColor: Color(0xFFFFEBEE),
        borderColor: Color(0xFFE57373),
        bgAsset: 'assets/icons/lootably-logo.png',
        bgAssetSize: 130,
      );
    case 'growdeck':
      return const OfferwallTheme(
        primaryColor: Color(0xFF37474F),
        backgroundColor: Color(0xFFECEFF1),
        borderColor: Color(0xFF90A4AE),
        bgAsset: 'assets/icons/growdeck-logo.png',
        bgAssetSize: 130,
      );
    case 'playtimeads':
      return const OfferwallTheme(
        primaryColor: Color(0xFF6A1B9A),
        backgroundColor: Color(0xFFF3E5F5),
        borderColor: Color(0xFFBA68C8),
        bgAsset: 'assets/icons/playtimeads-logo.png',
        bgAssetSize: 130,
      );
    case 'theoremreach':
      return const OfferwallTheme(
        primaryColor: Color(0xFF3F51B5),
        backgroundColor: Color(0xFFE8EAF6),
        borderColor: Color(0xFFC5CAE9),
        bgAsset: 'assets/icons/theoremreach-logo.png',
        bgAssetSize: 130,
      );
    default:
      return const OfferwallTheme(
        primaryColor: Color(0xFF38BDF8),
        backgroundColor: Color(0xFFFFF2EC),
        borderColor: Color(0xFF38BDF8),
        bgAsset: 'assets/icons/suprerofferdhn.png',
        bgAssetSize: 120,
      );
  }
}

String getOfferwallSubtitle(String name) {
  final clean = name.toLowerCase().replaceAll(' ', '').replaceAll('-', '').replaceAll('_', '');
  switch (clean) {
    case 'cpxresearch':
      return 'Answer surveys & earn instant rewards';
    case 'timewall':
      return 'Complete quick tasks & collect coins';
    case 'bitlabs':
      return 'Share your opinion & earn big coins';
    case 'pubscale':
      return 'Play new games and complete offers';
    case 'notik':
    case 'notikme':
      return 'Install apps & get instant rewards';
    case 'taskwall':
      return 'Complete easy tasks & earn daily coins';
    case 'sushiads':
      return 'Explore top games & earn rewards';
    case 'cpidroid':
      return 'Download apps & claim coin bonuses';
    case 'theoremreach':
      return 'High paying surveys with daily bonus';
    case 'wannads':
      return 'Browse exclusive apps & survey offers';
    case 'lootably':
      return 'Watch videos, surveys & exciting offers';
    case 'growdeck':
      return 'Complete quick quizzes & earn coins';
    case 'playtimeads':
    case 'playtime':
      return 'Play games every minute & earn coins';
    case 'tapjoy':
      return 'Unlock rewards with top game offers';
    default:
      return 'Complete offers & collect instant coins';
  }
}

@RoutePage()
class OfferwallScreen extends HookConsumerWidget {
  const OfferwallScreen({
    super.key,
    required this.userId,
    required this.offerwallList,
    required this.title,
    required this.email,
  });

  final String userId;
  final List<OfferwallProvider> offerwallList;
  final String title;
  final String email;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scrollController = useScrollController();
    final topPadding = MediaQuery.of(context).padding.top;

    useEffect(() {
      Future.microtask(() {
        ref.invalidate(SplashService.appDataProvider);
      });
      return null;
    }, const []);

    ref.watch(SplashService.appDataProvider);

    final currentList = title.toLowerCase().contains('task')
        ? OfferwallManager.getOffersByCategory(category: OfferwallCategory.task)
        : OfferwallManager.getOffersByCategory(category: OfferwallCategory.survey);

    final isTaskScreen = title.toLowerCase().contains('task');
    final screenTitle = title.tr() == title
        ? (isTaskScreen ? 'Task Partners' : 'Survey Partners')
        : title.tr();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFFAF6F0),
        body: Stack(
          children: [
            // 1. Solid Clean White Background
            Positioned.fill(
              child: Container(
                color: Colors.white,
              ),
            ),

            // 2. Main Feed
            Positioned.fill(
              child: Column(
                children: [
                  // Executive Top Header Bar
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      16.w,
                      topPadding + 8.h,
                      16.w,
                      14.h,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Left: Executive Back Arrow + Screen Title
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                AutoRouter.of(context).maybePop();
                              },
                              child: Container(
                                width: 42.w,
                                height: 42.w,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(14.r),
                                  border: Border.all(
                                    color: const Color(0xFFEDE6DA),
                                    width: 1,
                                  ),
                                ),
                                child: Icon(
                                  Icons.arrow_back_rounded,
                                  color: const Color(0xFF451010),
                                  size: 20.sp,
                                ),
                              ),
                            ),
                            SizedBox(width: 12.w),

                            Text(
                              screenTitle,
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF451010),
                                fontSize: 18.5.sp,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ],
                        ),

                        // Right: Butter-Yellow "How To?" Pill Button
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            LaunchUrl.inWeb(
                              url: isTaskScreen
                                  ? SplashService.getTutorialUrl('offerwall', SplashService.urlConfig.taskTutorial)
                                  : SplashService.getTutorialUrl('survey', SplashService.urlConfig.surveyTutorial),
                              context: context,
                            );
                          },
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 12.w,
                              vertical: 7.h,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF8E1),
                              borderRadius: BorderRadius.circular(14.r),
                              border: Border.all(
                                color: const Color(0xFFFFCC00),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.help_outline_rounded,
                                  color: const Color(0xFF451010),
                                  size: 14.sp,
                                ),
                                SizedBox(width: 5.w),
                                Text(
                                  'How To?',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF451010),
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Scrollable Area including Screen Banner, Topon Native Ad, and 2-Cards Grid
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () async {
                        ref.invalidate(SplashService.appDataProvider);
                        try {
                          await ref.read(SplashService.appDataProvider.future);
                        } catch (_) {}
                      },
                      color: const Color(0xFF451010),
                      backgroundColor: const Color(0xFFFAF6F0),
                      child: CustomScrollView(
                        controller: scrollController,
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        slivers: [
                          // Screen Banner (Admin Configurable 700x200 with AD badge)
                          const SliverToBoxAdapter(
                            child: ScreenBannerWidget(
                              screenKey: 'offerwallScreen',
                              margin: EdgeInsets.only(left: 14, right: 14, bottom: 8),
                            ),
                          ),

                          // TopOn Native Ad Card (Only load if offers are available!)
                          if (currentList.isNotEmpty)
                            SliverToBoxAdapter(
                              child: ToponNativeAdCard(
                                isEnabled: AdKeys.isOfferwallNativeEnabled && currentList.isNotEmpty,
                                margin: EdgeInsets.only(left: 14.w, right: 14.w, bottom: 8.h),
                              ),
                            ),

                          // 2 Cards Per Row Grid
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 40.h),
                            sliver: SliverGrid(
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: 12.h,
                                crossAxisSpacing: 12.w,
                                mainAxisExtent: 150.h,
                              ),
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  final OfferwallProvider offerwall = currentList[index];
                                  return OfferwallExecutiveCard(
                                    offerwall: offerwall,
                                    userId: userId,
                                    email: email,
                                    index: index,
                                    isSurvey: !isTaskScreen,
                                  );
                                },
                                childCount: currentList.length,
                              ),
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
    );
  }
}

// -----------------------------------------------------------------------------
// EXECUTIVE 2-CARD WIDE HORIZONTAL OFFERWALL CARD
// -----------------------------------------------------------------------------
class OfferwallExecutiveCard extends HookWidget {
  const OfferwallExecutiveCard({
    super.key,
    required this.offerwall,
    required this.userId,
    required this.email,
    required this.index,
    required this.isSurvey,
  });

  final OfferwallProvider offerwall;
  final String userId;
  final String email;
  final int index;
  final bool isSurvey;

  @override
  Widget build(BuildContext context) {
    final isPressed = useState(false);
    final theme = getOfferwallTheme(offerwall.name);
    final subtitle = getOfferwallSubtitle(offerwall.name);
    final isLocked = !offerwall.enabled;

    String displayName = offerwall.name;
    if (displayName.toLowerCase() == 'sushiads') {
      displayName = 'Sushi Ads';
    } else if (displayName.toLowerCase() == 'notik') {
      displayName = 'Notikme';
    } else if (displayName.toLowerCase() == 'cpidroid') {
      displayName = 'Cpi Droid';
    } else if (displayName.toLowerCase() == 'taskwall') {
      displayName = 'Task Wall';
    } else if (displayName.toLowerCase() == 'theoremreach') {
      displayName = 'Theorem Reach';
    } else if (displayName.toLowerCase() == 'cpxresearch') {
      displayName = 'CPX Research';
    } else if (displayName.toLowerCase() == 'timewall') {
      displayName = 'Timewall';
    } else if (displayName.toLowerCase() == 'bitlabs') {
      displayName = 'BitLabs';
    } else if (displayName.toLowerCase() == 'pubscale') {
      displayName = 'PubScale';
    }

    final _CardPalette palette = _cardPalettes[index % _cardPalettes.length];
    final Color cardAccent = isLocked ? const Color(0xFF94A3B8) : palette.accent;
    final List<Color> cardGradient = isLocked
        ? const [Color(0xFFFAF8F5), Color(0xFFF1EDE6)]
        : palette.gradient;
    final Color cardBorder = isLocked
        ? const Color(0xFFE2DDD3)
        : palette.accent.withValues(alpha: 0.28);

    return GestureDetector(
      onTapDown: (_) {
        if (offerwall.enabled) {
          isPressed.value = true;
          HapticFeedback.lightImpact();
        }
      },
      onTapUp: (_) async {
        if (offerwall.enabled) {
          isPressed.value = false;
          HapticFeedback.lightImpact();
          TrackMyUserService.triggerDynamicEvent(
            screen: 'offerwall',
            action: 'offerwall_open',
          );
          await offerwall.show(
            context: context,
            userId: userId,
            email: email,
          );
        } else {
          HapticFeedback.vibrate();
          CustomToast.showToast(context, msg: 'offerwall-locked'.tr());
        }
      },
      onTapCancel: () {
        isPressed.value = false;
      },
      child: AnimatedScale(
        scale: isPressed.value ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOutCubic,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22.r),
            border: Border.all(
              color: cardBorder,
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: cardAccent.withValues(alpha: isLocked ? 0.08 : 0.14),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(21.r),
            child: Stack(
              children: [
                // Base Gradient Background
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: cardGradient,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                  ),
                ),

                // Curved Decorative Gradient Shapes
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _PartnerCardCurvePainter(
                        accentColor: cardAccent,
                        isLocked: isLocked,
                      ),
                    ),
                  ),
                ),

                // Card Foreground Content
                Padding(
                  padding: EdgeInsets.all(14.w),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Top Row: Premium Squircle Logo + Action Arrow / Lock
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 48.w,
                            height: 48.w,
                            padding: EdgeInsets.all(7.w),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(15.r),
                              border: Border.all(
                                color: cardAccent.withValues(alpha: 0.25),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: cardAccent.withValues(alpha: 0.16),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: (offerwall.config?.iconUrl.isNotEmpty ?? false)
                                ? Image.network(
                                    offerwall.config!.iconUrl,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => Image.asset(
                                      offerwall.logoImage,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => Image.asset(
                                        theme.bgAsset,
                                        fit: BoxFit.contain,
                                        errorBuilder: (_, __, ___) => Icon(
                                          Icons.grid_view_rounded,
                                          color: const Color(0xFF451010),
                                          size: 22.w,
                                        ),
                                      ),
                                    ),
                                  )
                                : Image.asset(
                                    offerwall.logoImage,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => Image.asset(
                                      theme.bgAsset,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => Icon(
                                        Icons.grid_view_rounded,
                                        color: const Color(0xFF451010),
                                        size: 22.w,
                                      ),
                                    ),
                                  ),
                          ),
                          Container(
                            width: 28.w,
                            height: 28.w,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: offerwall.enabled
                                  ? const Color(0xFF451010)
                                  : const Color(0xFFEDE6DA),
                              boxShadow: offerwall.enabled
                                  ? [
                                      BoxShadow(
                                        color: const Color(0xFF451010).withValues(alpha: 0.22),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              offerwall.enabled
                                  ? Icons.arrow_forward_rounded
                                  : Icons.lock_rounded,
                              color: offerwall.enabled
                                  ? const Color(0xFFFFCC00)
                                  : const Color(0xFF8C8B96),
                              size: 14.sp,
                            ),
                          ),
                        ],
                      ),

                      // Bottom: Full Un-truncated Name & Subtitle
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              color: isLocked
                                  ? const Color(0xFF8C8B96)
                                  : const Color(0xFF451010),
                              fontSize: 14.5.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                          SizedBox(height: 3.h),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              color: isLocked
                                  ? const Color(0xFF8C8B96)
                                  : const Color(0xFF5A4A4A),
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w500,
                              height: 1.25,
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
      ),
    );
  }
}

class _CardPalette {
  final List<Color> gradient;
  final Color accent;
  const _CardPalette({required this.gradient, required this.accent});
}

const List<_CardPalette> _cardPalettes = [
  _CardPalette(
    gradient: [Color(0xFFFFF5EE), Color(0xFFFFE0CC)],
    accent: Color(0xFFEA580C),
  ),
  _CardPalette(
    gradient: [Color(0xFFEEF2FF), Color(0xFFDCE4FF)],
    accent: Color(0xFF4F46E5),
  ),
  _CardPalette(
    gradient: [Color(0xFFECFDF5), Color(0xFFCFFAEA)],
    accent: Color(0xFF059669),
  ),
  _CardPalette(
    gradient: [Color(0xFFFFFBEB), Color(0xFFFEF0B8)],
    accent: Color(0xFFD97706),
  ),
  _CardPalette(
    gradient: [Color(0xFFF0F9FF), Color(0xFFD6EEFF)],
    accent: Color(0xFF0284C7),
  ),
  _CardPalette(
    gradient: [Color(0xFFFAF5FF), Color(0xFFEEDBFF)],
    accent: Color(0xFF9333EA),
  ),
  _CardPalette(
    gradient: [Color(0xFFF0FDFA), Color(0xFFC8F7EE)],
    accent: Color(0xFF0D9488),
  ),
  _CardPalette(
    gradient: [Color(0xFFFFF1F2), Color(0xFFFFD9DF)],
    accent: Color(0xFFE11D48),
  ),
];

class _PartnerCardCurvePainter extends CustomPainter {
  const _PartnerCardCurvePainter({
    required this.accentColor,
    required this.isLocked,
  });

  final Color accentColor;
  final bool isLocked;

  @override
  void paint(Canvas canvas, Size size) {
    final double alphaTop = isLocked ? 0.05 : 0.11;
    final double alphaWave = isLocked ? 0.06 : 0.14;

    // Top-right soft curved arc
    final topArcPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          accentColor.withValues(alpha: alphaTop),
          accentColor.withValues(alpha: 0.0),
        ],
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final topPath = Path()
      ..moveTo(size.width * 0.42, 0)
      ..quadraticBezierTo(
        size.width * 0.55,
        size.height * 0.34,
        size.width,
        size.height * 0.36,
      )
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(topPath, topArcPaint);

    // Bottom-right flowing wave curve
    final wavePaint = Paint()
      ..shader = LinearGradient(
        colors: [
          accentColor.withValues(alpha: 0.03),
          accentColor.withValues(alpha: alphaWave),
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final wavePath = Path()
      ..moveTo(0, size.height * 0.80)
      ..cubicTo(
        size.width * 0.35,
        size.height * 0.65,
        size.width * 0.65,
        size.height * 0.96,
        size.width,
        size.height * 0.68,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(wavePath, wavePaint);
  }

  @override
  bool shouldRepaint(covariant _PartnerCardCurvePainter oldDelegate) =>
      oldDelegate.accentColor != accentColor || oldDelegate.isLocked != isLocked;
}
