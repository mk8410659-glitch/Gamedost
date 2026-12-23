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
          padding: EdgeInsets.all(14.w),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22.r),
            border: Border.all(
              color: const Color(0xFFEDE6DA),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Top Row: Crisp White Squircle Logo + Action Arrow
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48.w,
                    height: 48.w,
                    padding: EdgeInsets.all(6.w),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14.r),
                      border: Border.all(
                        color: const Color(0xFFEDE6DA),
                        width: 1,
                      ),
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
                      fontSize: 14.sp,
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
                      color: const Color(0xFF6B6A75),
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
      ),
    );
  }
}
