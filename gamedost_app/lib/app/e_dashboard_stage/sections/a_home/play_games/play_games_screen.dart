import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/legacy.dart';

import '../../../../../services/launch_url.dart';
import '../../../../../services/security_service.dart';
import '../../../../../services/ad_manager.dart';
import '../../../../../services/trackmyuser_service.dart';
import '../../../../../utils/constant/constant.dart';
import '../../../../../widgets/common/internet_image.dart';
import '../../../../../widgets/common/screen_banner_widget.dart';
import '../../../../../widgets/ads/topon_native_ad_card.dart';
import '../../../../../widgets/common/shimmer_tag.dart';
import '../../../../b_splash_stage/splash_service.dart';
import '../../../provider/dashboard_provider.dart';
import '../watch_video/widgets/no_daily_task.dart';
import 'play_games_model.dart';
import 'play_games_provider.dart';

final selectedCategoryProvider = StateProvider<String?>((ref) => null);

@RoutePage()
class PlayGamesScreen extends HookConsumerWidget {
  const PlayGamesScreen({super.key, this.userId = ''});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scrollController = useScrollController();
    final topPadding = MediaQuery.of(context).padding.top;

    useEffect(() {
      Future.microtask(() {
        ref.invalidate(playGamesProvider(userId));
      });
      return () {
        if (userId.trim().isNotEmpty) {
          ref.invalidate(DashboardService.userDataProvider(userId));
        }
      };
    }, [userId]);

    final isTracking = useState(false);
    final clickTime = useState<DateTime?>(null);
    final selectedTask = useState<PlayGamesModel?>(null);
    final lifecycleState = useAppLifecycleState();

    useValueChanged<AppLifecycleState?, void>(lifecycleState, (_, __) {
      if (isTracking.value &&
          lifecycleState == AppLifecycleState.resumed &&
          clickTime.value != null &&
          selectedTask.value != null) {
        final task = selectedTask.value!;
        final secondsSpent = DateTime.now()
            .difference(clickTime.value!)
            .inSeconds;
        final success = secondsSpent >= task.trackingTime;

        isTracking.value = false;
        clickTime.value = null;
        selectedTask.value = null;

        // Fire-and-forget record game play in background without delaying UI popup
        if (success) {
          final effectiveUserId = userId.trim();
          if (effectiveUserId.isNotEmpty) {
            final dio = Dio();
            final rawInput = {
              'offerId': task.offerId,
              'userId': effectiveUserId,
              'timestamp': DateTime.now().millisecondsSinceEpoch,
            };

            final encryptedPayload = SecurityService.encryptPayload(
              rawInput,
              userId: effectiveUserId,
            );

            dio.post(
              AppConst.fetchGames.replaceAll('/get-games', '/record-game-play'),
              data: {
                'payload': encryptedPayload,
              },
              options: Options(
                headers: {
                  ...AppConst.apiHeader,
                  'x-user-id': effectiveUserId,
                },
                sendTimeout: const Duration(seconds: 5),
                receiveTimeout: const Duration(seconds: 5),
              ),
            ).catchError((_) => Response(requestOptions: RequestOptions(path: '')));
          }
        }

        // Show popup instantly on next frame without waiting for network request
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;

          if (success) {
            TrackMyUserService.triggerDynamicEvent(
              screen: 'play_games',
              action: 'coin_claim_success',
            );
            _showPlayGamesSuccessPopup(
              context: context,
              coins: task.coins,
              offerName: task.offerName,
              onPrimaryTap: () async {
                await AdManager().showActionPlacementAd(
                  context: context,
                  placement: AdKeys.playGamesAdPlacement,
                  onComplete: () {
                    if (userId.trim().isNotEmpty) {
                      ref.invalidate(DashboardService.userDataProvider(userId));
                    }
                  },
                  loadingTitle: 'Loading ad...',
                );
              },
            );
          } else {
            _showPlayLongerPopup(
              context: context,
              requiredSeconds: task.trackingTime,
              playedSeconds: secondsSpent,
            );
          }
        });
      }
    });

    final asyncGames = ref.watch(playGamesProvider(userId));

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
            // 1. Solid Clean White Base Background
            Positioned.fill(
              child: Container(color: Colors.white),
            ),

            // 2. Main Content
            Positioned.fill(
              child: asyncGames.when(
                data: (offers) {
                  final categories = offers
                      .map((e) => e.category)
                      .where((c) => c.trim().isNotEmpty)
                      .toSet()
                      .toList();

                  final selectedCategory = ref.watch(selectedCategoryProvider);

                  final filteredGames = selectedCategory == null
                      ? offers
                      : offers
                          .where((g) => g.category == selectedCategory)
                          .toList();

                  return RefreshIndicator(
                    color: const Color(0xFF451010),
                    backgroundColor: const Color(0xFFFAF6F0),
                    edgeOffset: topPadding + 60.h,
                    onRefresh: () async {
                      ref.invalidate(playGamesProvider(userId));
                      await ref.read(playGamesProvider(userId).future).catchError((_) => <PlayGamesModel>[]);
                    },
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return SingleChildScrollView(
                          controller: scrollController,
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight,
                            ),
                            child: Container(
                              color: Colors.transparent,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Top Header Bar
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
                                        // Left: Back Button + Title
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
                                                  color: const Color(0xFFFFFDF9),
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
                                              'Play Games',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFF451010),
                                                fontSize: 19.sp,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: -0.3,
                                              ),
                                            ),
                                          ],
                                        ),

                                        // Right: "How To?" Button
                                        GestureDetector(
                                          onTap: () {
                                            HapticFeedback.lightImpact();
                                            LaunchUrl.inWeb(
                                              url: SplashService.getTutorialUrl(
                                                'playGames',
                                                SplashService.urlConfig.playGamesTutorial,
                                              ),
                                              context: context,
                                            );
                                          },
                                          child: Container(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: 12.w,
                                              vertical: 8.h,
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
                                                  size: 15.sp,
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

                                  SizedBox(height: 4.h),

                                  // Screen Banner (Admin Configurable 700x200 with AD badge)
                                  const ScreenBannerWidget(
                                    screenKey: 'playGamesScreen',
                                    margin: EdgeInsets.only(left: 16, right: 16, bottom: 12),
                                  ),

                                  // Sub-Category Filter Chips Row
                                  if (categories.isNotEmpty)
                                    Padding(
                                      padding: EdgeInsets.only(bottom: 16.h),
                                      child: SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        padding: EdgeInsets.symmetric(horizontal: 16.w),
                                        physics: const BouncingScrollPhysics(),
                                        child: Row(
                                          children: [
                                            _FilterChip(
                                              label: 'All',
                                              isSelected: selectedCategory == null,
                                              onTap: () {
                                                HapticFeedback.lightImpact();
                                                ref.read(selectedCategoryProvider.notifier).state = null;
                                              },
                                            ),
                                            for (final category in categories) ...[
                                              SizedBox(width: 8.w),
                                              _FilterChip(
                                                label: category,
                                                isSelected: selectedCategory == category,
                                                onTap: () {
                                                  HapticFeedback.lightImpact();
                                                  ref.read(selectedCategoryProvider.notifier).state = category;
                                                },
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),

                                  // Game Cards List Matching Uploaded Screenshot 1-to-1
                                  Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 16.w),
                                    child: offers.isEmpty
                                        ? Padding(
                                            padding: EdgeInsets.symmetric(vertical: 40.h),
                                            child: const NoDailyTask(),
                                          )
                                        : ListView.separated(
                                            shrinkWrap: true,
                                            physics: const NeverScrollableScrollPhysics(),
                                            padding: EdgeInsets.only(bottom: 32.h),
                                            itemCount: filteredGames.length,
                                            separatorBuilder: (_, __) => SizedBox(height: 12.h),
                                            itemBuilder: (context, index) {
                                              final item = filteredGames[index];
                                              final card = _ExecutiveGameCard(
                                                key: ValueKey(item.offerId),
                                                game: item,
                                                onPlay: () async {
                                                  isTracking.value = true;
                                                  clickTime.value = DateTime.now();
                                                  selectedTask.value = item;

                                                  if (context.mounted) {
                                                    LaunchUrl.inWeb(
                                                      url: item.redirectionUrl,
                                                      context: context,
                                                    );
                                                  }
                                                },
                                              );

                                              if (index == 1) {
                                                return Column(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    card,
                                                    ToponNativeAdCard(
                                                      isEnabled: AdKeys.isPlayGamesNativeEnabled && filteredGames.isNotEmpty,
                                                      margin: EdgeInsets.only(top: 12.h),
                                                    ),
                                                  ],
                                                );
                                              }

                                              return card;
                                            },
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
                error: (_, __) => const NoDailyTask(),
                loading: () => const _PlayGamesGridShimmer(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// SUB-CATEGORY FILTER CHIP
// ---------------------------------------------------------------------------
class _FilterChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeInOut,
        height: 36.h,
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF451010) : const Color(0xFFFFFDF9),
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF451010)
                : const Color(0xFFEDE6DA),
            width: 1,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            color: isSelected ? Colors.white : const Color(0xFF6B6A75),
            fontSize: 12.5.sp,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// EXECUTIVE GAME CARD (MATCHING USER'S UPLOADED SCREENSHOT 1-TO-1)
// ---------------------------------------------------------------------------
class _ExecutiveGameCard extends StatefulWidget {
  final PlayGamesModel game;
  final VoidCallback onPlay;

  const _ExecutiveGameCard({
    super.key,
    required this.game,
    required this.onPlay,
  });

  @override
  State<_ExecutiveGameCard> createState() => _ExecutiveGameCardState();
}

class _ExecutiveGameCardState extends State<_ExecutiveGameCard> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final game = widget.game;

    String formatTime(int seconds) {
      if (seconds <= 0) return '30 Sec';
      if (seconds < 60) return '$seconds Sec';
      final mins = seconds ~/ 60;
      final rem = seconds % 60;
      if (rem == 0) return '$mins Minutes';
      return '$mins m $rem s';
    }

    final durationText = formatTime(game.trackingTime);

    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        HapticFeedback.lightImpact();
        widget.onPlay();
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedScale(
        scale: _isPressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeInOut,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFFFFFDF9),
            borderRadius: BorderRadius.circular(22.r),
            border: Border.all(
              color: const Color(0xFFEDE6DA),
              width: 1,
            ),
          ),
          padding: EdgeInsets.all(12.w),
          child: Row(
            children: [
              // White-framed Game Icon
              Container(
                width: 60.w,
                height: 60.w,
                padding: EdgeInsets.all(3.w),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16.r),
                  border: Border.all(
                    color: const Color(0xFFEDE6DA),
                    width: 1,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13.r),
                  child: InternetImage(
                    url: game.imagePath,
                    fit: BoxFit.cover,
                  ),
                ),
              ),

              SizedBox(width: 12.w),

              // Title + Category & Duration Pills
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      game.offerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF451010),
                        fontSize: 15.5.sp,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Wrap(
                      spacing: 6.w,
                      runSpacing: 4.h,
                      children: [
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(9.r),
                            border: Border.all(
                              color: const Color(0xFFEDE6DA),
                              width: 1,
                            ),
                          ),
                          child: Text(
                            game.category.isNotEmpty ? game.category : 'Easy',
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF4B4A52),
                              fontSize: 10.5.sp,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF8E1),
                            borderRadius: BorderRadius.circular(9.r),
                            border: Border.all(
                              color: const Color(0xFFFFCC00),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.timer_outlined,
                                color: const Color(0xFF451010),
                                size: 12.sp,
                              ),
                              SizedBox(width: 3.w),
                              Text(
                                durationText,
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF451010),
                                  fontSize: 10.5.sp,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              SizedBox(width: 10.w),

              // Dark Charcoal Play Button
              Container(
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
                decoration: BoxDecoration(
                  color: const Color(0xFF451010),
                  borderRadius: BorderRadius.circular(14.r),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.play_arrow_rounded,
                      color: const Color(0xFFFFCC00),
                      size: 16.sp,
                    ),
                    SizedBox(width: 3.w),
                    Text(
                      'Play',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontSize: 12.5.sp,
                        fontWeight: FontWeight.w700,
                      ),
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

// ---------------------------------------------------------------------------
// SHIMMER SKELETON FOR GAME CARDS LIST
// ---------------------------------------------------------------------------
class _PlayGamesGridShimmer extends StatelessWidget {
  const _PlayGamesGridShimmer();

  static const Color _shimmerBase = Color(0xFFFFFDF9);
  static const Color _shimmerHighlight = Color(0xFFEDE6DA);

  Widget _buildSkeletonBox({
    required double width,
    required double height,
    double borderRadius = 12.0,
  }) {
    return ShimmerTag(
      type: ShimmerType.pulse,
      baseColor: _shimmerBase,
      highlightColor: _shimmerHighlight,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: _shimmerBase,
          borderRadius: BorderRadius.circular(borderRadius.r),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16.w, topPadding + 8.h, 16.w, 32.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Header Bar Shimmer
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  _buildSkeletonBox(width: 40.w, height: 40.w, borderRadius: 15.r),
                  SizedBox(width: 12.w),
                  _buildSkeletonBox(width: 120.w, height: 22.h, borderRadius: 6.r),
                ],
              ),
              _buildSkeletonBox(width: 80.w, height: 36.h, borderRadius: 14.r),
            ],
          ),

          SizedBox(height: 16.h),

          // 2. Filter Chips Shimmer
          Row(
            children: [
              _buildSkeletonBox(width: 50.w, height: 36.h, borderRadius: 12.r),
              SizedBox(width: 8.w),
              _buildSkeletonBox(width: 75.w, height: 36.h, borderRadius: 12.r),
              SizedBox(width: 8.w),
              _buildSkeletonBox(width: 80.w, height: 36.h, borderRadius: 12.r),
            ],
          ),

          SizedBox(height: 18.h),

          // 3. List Shimmer
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            itemCount: 4,
            separatorBuilder: (_, __) => SizedBox(height: 12.h),
            itemBuilder: (context, index) {
              return Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFDF9),
                  borderRadius: BorderRadius.circular(22.r),
                  border: Border.all(
                    color: const Color(0xFFEDE6DA),
                    width: 1,
                  ),
                ),
                padding: EdgeInsets.all(12.w),
                child: Row(
                  children: [
                    _buildSkeletonBox(width: 60.w, height: 60.w, borderRadius: 16.r),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildSkeletonBox(width: 130.w, height: 16.h, borderRadius: 6.r),
                          SizedBox(height: 8.h),
                          Row(
                            children: [
                              _buildSkeletonBox(width: 54.w, height: 22.h, borderRadius: 9.r),
                              SizedBox(width: 6.w),
                              _buildSkeletonBox(width: 70.w, height: 22.h, borderRadius: 9.r),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 10.w),
                    _buildSkeletonBox(width: 72.w, height: 36.h, borderRadius: 14.r),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// WARM PASTEL POPUPS (COINS EARNED & PLAY LONGER)
// ---------------------------------------------------------------------------
Future<void> _showPlayGamesSuccessPopup({
  required BuildContext context,
  required int coins,
  required String offerName,
  required Future<void> Function() onPrimaryTap,
}) async {
  if (!context.mounted) return;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, __) {
      return Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(maxWidth: 336.w),
            margin: EdgeInsets.symmetric(horizontal: 24.w),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28.r),
              border: Border.all(color: const Color(0xFFEDE6DA), width: 1),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF451010).withValues(alpha: 0.14),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28.r),
              child: Stack(
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Soft Mint Top Band
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.fromLTRB(20.w, 28.h, 20.w, 22.h),
                        color: const Color(0xFFE2F6EC),
                        child: Center(
                          child: Container(
                            width: 76.w,
                            height: 76.w,
                            padding: EdgeInsets.all(14.w),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFBDE8D1),
                                width: 2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF16A34A)
                                      .withValues(alpha: 0.14),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Image.asset(
                              'assets/icons/money.png',
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),

                      // Content & Button
                      Padding(
                        padding: EdgeInsets.fromLTRB(22.w, 18.h, 22.w, 22.h),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Coins Earned!',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF451010),
                                fontSize: 21.sp,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                            SizedBox(height: 8.h),
                            Text(
                              'You have earned $coins coins from playing $offerName.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF6B6A75),
                                fontSize: 13.sp,
                                fontWeight: FontWeight.w500,
                                height: 1.45,
                              ),
                            ),
                            SizedBox(height: 14.h),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 14.w,
                                vertical: 8.h,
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
                                  Image.asset(
                                    'assets/icons/money.png',
                                    width: 18.w,
                                    height: 18.w,
                                  ),
                                  SizedBox(width: 6.w),
                                  Text(
                                    '+$coins Coins',
                                    style: GoogleFonts.plusJakartaSans(
                                      color: const Color(0xFF451010),
                                      fontSize: 14.sp,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: 20.h),
                            GestureDetector(
                              onTap: () async {
                                HapticFeedback.lightImpact();
                                Navigator.of(ctx).pop();
                                await onPrimaryTap();
                              },
                              child: Container(
                                height: 50.h,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF451010),
                                  borderRadius: BorderRadius.circular(16.r),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      'Great!',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: Colors.white,
                                        fontSize: 14.5.sp,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    SizedBox(width: 8.w),
                                    Container(
                                      width: 22.w,
                                      height: 22.w,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFFFCC00),
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.arrow_forward_rounded,
                                        color: const Color(0xFF451010),
                                        size: 13.sp,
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
                  Positioned(
                    top: 12.h,
                    right: 12.w,
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(ctx).pop();
                      },
                      child: Container(
                        width: 30.w,
                        height: 30.w,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFEDE6DA),
                            width: 1,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.close_rounded,
                          color: const Color(0xFF451010),
                          size: 16.sp,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, anim, __, child) {
      return ScaleTransition(
        scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
        child: FadeTransition(opacity: anim, child: child),
      );
    },
  );
}

Future<void> _showPlayLongerPopup({
  required BuildContext context,
  required int requiredSeconds,
  required int playedSeconds,
}) async {
  if (!context.mounted) return;
  final clampedPlayed = playedSeconds < 0 ? 0 : playedSeconds;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, __) {
      return Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(maxWidth: 336.w),
            margin: EdgeInsets.symmetric(horizontal: 24.w),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28.r),
              border: Border.all(color: const Color(0xFFEDE6DA), width: 1),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF451010).withValues(alpha: 0.14),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28.r),
              child: Stack(
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Soft Butter-Yellow Top Band
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.fromLTRB(20.w, 28.h, 20.w, 22.h),
                        color: const Color(0xFFFFF8E1),
                        child: Center(
                          child: Container(
                            width: 76.w,
                            height: 76.w,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFFFCC00),
                                width: 2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFD97706)
                                      .withValues(alpha: 0.15),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.timer_rounded,
                              color: const Color(0xFFD97706),
                              size: 34.sp,
                            ),
                          ),
                        ),
                      ),

                      // Content & Button
                      Padding(
                        padding: EdgeInsets.fromLTRB(22.w, 18.h, 22.w, 22.h),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Play Longer!',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF451010),
                                fontSize: 21.sp,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                            SizedBox(height: 8.h),
                            Text(
                              'Please play the game for at least $requiredSeconds seconds to receive your coins.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF6B6A75),
                                fontSize: 13.sp,
                                fontWeight: FontWeight.w500,
                                height: 1.45,
                              ),
                            ),
                            SizedBox(height: 14.h),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 14.w,
                                vertical: 9.h,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFDF9),
                                borderRadius: BorderRadius.circular(14.r),
                                border: Border.all(
                                  color: const Color(0xFFEDE6DA),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Required: ${requiredSeconds}s',
                                    style: GoogleFonts.plusJakartaSans(
                                      color: const Color(0xFF451010),
                                      fontSize: 12.sp,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 10.w),
                                    child: Container(
                                      width: 4.w,
                                      height: 4.w,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFD0C7B9),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'Played: ${clampedPlayed}s',
                                    style: GoogleFonts.plusJakartaSans(
                                      color: const Color(0xFFD97706),
                                      fontSize: 12.sp,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: 20.h),
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                Navigator.of(ctx).pop();
                              },
                              child: Container(
                                height: 50.h,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF451010),
                                  borderRadius: BorderRadius.circular(16.r),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      'Try Again',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: Colors.white,
                                        fontSize: 14.5.sp,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    SizedBox(width: 8.w),
                                    Container(
                                      width: 22.w,
                                      height: 22.w,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFFFCC00),
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.arrow_forward_rounded,
                                        color: const Color(0xFF451010),
                                        size: 13.sp,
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
                  Positioned(
                    top: 12.h,
                    right: 12.w,
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(ctx).pop();
                      },
                      child: Container(
                        width: 30.w,
                        height: 30.w,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFEDE6DA),
                            width: 1,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.close_rounded,
                          color: const Color(0xFF451010),
                          size: 16.sp,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, anim, __, child) {
      return ScaleTransition(
        scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
        child: FadeTransition(opacity: anim, child: child),
      );
    },
  );
}
