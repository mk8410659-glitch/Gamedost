import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:get_storage/get_storage.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../../../../services/launch_url.dart';
import '../../../../../services/analytics_service.dart';
import '../../../../../services/trackmyuser_service.dart';
import '../../../../../utils/constant/constant.dart';
import '../../../../../utils/helper/helper.dart';
import '../../../../../widgets/common/internet_image.dart';
import '../../../../b_splash_stage/splash_service.dart';
import '../../../provider/dashboard_provider.dart';
import 'daily_task_model.dart';
import 'daily_task_popup.dart';
import 'daily_task_provider.dart';

@RoutePage()
class DailyTaskDetailsScreen extends HookConsumerWidget {
  const DailyTaskDetailsScreen({
    super.key,
    required this.item,
    required this.cardColor,
    required this.userId,
    required this.email,
    required this.country,
    this.heroTag,
  });

  final DailyTaskModel item;
  final Color cardColor;
  final String userId;
  final String email;
  final String country;
  final String? heroTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scrollController = useScrollController();
    final topPadding = MediaQuery.of(context).padding.top;

    final animController = useAnimationController(
      duration: const Duration(milliseconds: 500),
    );

    final parsedOfferType = item.offerType.toLowerCase().contains('watch')
        ? DailyTaskType.watchEarn
        : DailyTaskType.dailyTask;

    final taskParam = (
      userId: userId,
      email: email,
      countryCode: country,
      offerType: parsedOfferType,
    );

    useEffect(() {
      animController.forward();
      Future.microtask(() async {
        ref.invalidate(dailyTaskProvider(taskParam));
        await ref.read(dailyTaskProvider(taskParam).future).catchError((_) => <DailyTaskModel>[]);
      });
      return null;
    }, [item.offerId, userId]);

    final contentFadeAnim = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: animController,
      curve: Curves.easeOut,
    ));

    final taskListAsync = ref.watch(dailyTaskProvider(taskParam));
    final liveItem = taskListAsync.maybeWhen(
      data: (offers) {
        return offers.firstWhere(
          (o) => o.offerId == item.offerId,
          orElse: () => item,
        );
      },
      orElse: () => item,
    );

    // Calculate total coins
    final totalEventCoins = (liveItem.hasEvents && liveItem.events.isNotEmpty)
        ? liveItem.events.fold<int>(0, (sum, e) => sum + e.coins)
        : 0;
    final displayCoins = totalEventCoins > 0 ? totalEventCoins : liveItem.coins;

    final userAsync = ref.watch(DashboardService.userDataProvider(userId));
    final String rawName = userAsync.value?.name ?? '';
    final String userName = rawName.trim().isNotEmpty ? rawName.trim() : 'User';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(
          children: [
            // 1. Solid Clean White Base Background
            Positioned.fill(
              child: Container(
                color: Colors.white,
              ),
            ),

            // 2. Main Scrollable Content
            Positioned.fill(
              child: FadeTransition(
                opacity: contentFadeAnim,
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
                              // Full-bleed soft butter-yellow hero header
                              _TopHeroHeaderSection(
                                item: liveItem,
                                topPadding: topPadding,
                                displayCoins: displayCoins,
                                userName: userName,
                              ),

                              // Overlapping rounded white sheet
                              Transform.translate(
                                offset: Offset(0, -22.h),
                                child: Container(
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.vertical(
                                      top: Radius.circular(28.r),
                                    ),
                                  ),
                                  padding: EdgeInsets.fromLTRB(16.w, 20.h, 16.w, 0),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // 3-Column Quick Stats Bento Strip
                                      _TaskStatsBentoStrip(
                                        displayCoins: displayCoins,
                                        stepCount: (liveItem.hasEvents && liveItem.events.isNotEmpty)
                                            ? liveItem.events.length
                                            : (liveItem.offerDescription.isNotEmpty ? liveItem.offerDescription.length : 1),
                                        dailyReset: liveItem.dailyReset,
                                      ),

                                      SizedBox(height: 22.h),

                                      // Section Title
                                      Text(
                                        'Instructions',
                                        style: GoogleFonts.outfit(
                                          color: const Color(0xFF451010),
                                          fontSize: 17.sp,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                      if (liveItem.cleanSubtitle.isNotEmpty) ...[
                                        SizedBox(height: 4.h),
                                        Text(
                                          liveItem.cleanSubtitle,
                                          style: GoogleFonts.outfit(
                                            color: const Color(0xFF6B6A75),
                                            fontSize: 12.5.sp,
                                            fontWeight: FontWeight.w500,
                                            height: 1.3,
                                          ),
                                        ),
                                      ],

                                      SizedBox(height: 12.h),

                                      // Pastel Horizontal Step Tiles
                                      _TaskStepperRoadmapCard(item: liveItem),

                                      // Disclaimer Section
                                      if (liveItem.offerDisclaimer.isNotEmpty ||
                                          SplashService.defaultDisclaimer.isNotEmpty) ...[
                                        SizedBox(height: 16.h),
                                        _DisclaimerCard(
                                          disclaimers: liveItem.offerDisclaimer,
                                        ),
                                      ],

                                      // Bottom spacing for floating pill CTA
                                      SizedBox(
                                        height: MediaQuery.of(context).padding.bottom + 100.h,
                                      ),
                                    ],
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

            // 3. Bottom Sticky Floating Action Bar
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: _BottomTaskActionBar(
                item: liveItem,
                userId: userId,
                email: email,
                displayCoins: displayCoins,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// TOP HERO HEADER SECTION (EXACT MOCKUP CARD WITH DAILY TASK BLUR ICON)
// ---------------------------------------------------------------------------
class _TopHeroHeaderSection extends StatelessWidget {
  const _TopHeroHeaderSection({
    required this.item,
    required this.topPadding,
    required this.displayCoins,
    required this.userName,
  });

  final DailyTaskModel item;
  final double topPadding;
  final int displayCoins;
  final String userName;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFFFCC00), Color(0xFFFFE58F)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Stack(
        children: [
          // Soft geometric warm circles for depth
          Positioned(
            top: -36.h,
            right: -28.w,
            child: Container(
              width: 160.w,
              height: 160.w,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.28),
              ),
            ),
          ),
          Positioned(
            bottom: 8.h,
            left: -30.w,
            child: Container(
              width: 96.w,
              height: 96.w,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF451010).withValues(alpha: 0.08),
              ),
            ),
          ),

          Padding(
            padding: EdgeInsets.fromLTRB(16.w, topPadding + 10.h, 16.w, 42.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Floating White Circular Back + Optional Right Badge
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        AutoRouter.of(context).maybePop();
                      },
                      child: Container(
                        width: 40.w,
                        height: 40.w,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF262426).withValues(alpha: 0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.arrow_back_rounded,
                          color: const Color(0xFF451010),
                          size: 20.sp,
                        ),
                      ),
                    ),
                    if (item.dailyReset)
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 6.h),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20.r),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF262426).withValues(alpha: 0.06),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.autorenew_rounded,
                              color: const Color(0xFFD97706),
                              size: 13.sp,
                            ),
                            SizedBox(width: 4.w),
                            Text(
                              'Daily Refresh',
                              style: GoogleFonts.outfit(
                                color: const Color(0xFF262426),
                                fontSize: 10.5.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (item.offerCategory.trim().isNotEmpty)
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 6.h),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20.r),
                        ),
                        child: Text(
                          item.offerCategory.trim(),
                          style: GoogleFonts.outfit(
                            color: const Color(0xFF262426),
                            fontSize: 10.5.sp,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),

                SizedBox(height: 18.h),

                // Left-Aligned Editorial App Showcase Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 68.w,
                      height: 68.w,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20.r),
                        border: Border.all(color: Colors.white, width: 2.5),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF262426).withValues(alpha: 0.1),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18.r),
                        child: InternetImage(
                          url: item.imagePath,
                          width: 68.w,
                          height: 68.w,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    SizedBox(width: 14.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.offerName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.outfit(
                              color: const Color(0xFF451010),
                              fontSize: 19.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                              height: 1.15,
                            ),
                          ),
                          SizedBox(height: 6.h),
                          Wrap(
                            spacing: 10.w,
                            runSpacing: 4.h,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (item.rating.trim().isNotEmpty)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.star_rounded, color: const Color(0xFFD97706), size: 14.sp),
                                    SizedBox(width: 2.w),
                                    Text(
                                      item.rating.trim(),
                                      style: GoogleFonts.outfit(
                                        color: const Color(0xFF4B4A52),
                                        fontSize: 12.sp,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              if (item.downloads.trim().isNotEmpty)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.file_download_outlined, color: const Color(0xFF6B6A75), size: 14.sp),
                                    SizedBox(width: 2.w),
                                    Text(
                                      item.downloads.trim(),
                                      style: GoogleFonts.outfit(
                                        color: const Color(0xFF4B4A52),
                                        fontSize: 12.sp,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              if (item.watchTutorial.trim().isNotEmpty)
                                GestureDetector(
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    LaunchUrl.inWeb(
                                      url: item.watchTutorial.trim(),
                                      context: context,
                                    );
                                  },
                                  child: Container(
                                    padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFCE2E7),
                                      borderRadius: BorderRadius.circular(12.r),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.play_circle_fill_rounded, color: const Color(0xFFE11D48), size: 12.sp),
                                        SizedBox(width: 3.w),
                                        Text(
                                          'Tutorial',
                                          style: GoogleFonts.outfit(
                                            color: const Color(0xFFE11D48),
                                            fontSize: 10.5.sp,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskStatsBentoStrip extends StatelessWidget {
  const _TaskStatsBentoStrip({
    required this.displayCoins,
    required this.stepCount,
    required this.dailyReset,
  });

  final int displayCoins;
  final int stepCount;
  final bool dailyReset;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 5,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 12.h),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF631818), Color(0xFF451010)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18.r),
              border: Border.all(color: const Color(0xFFFFCC00), width: 1.2),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  'assets/icons/money.png',
                  width: 24.w,
                  height: 24.w,
                  fit: BoxFit.contain,
                ),
                SizedBox(width: 7.w),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        displayCoins.formatCoins(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          color: Colors.white,
                          fontSize: 15.sp,
                          fontWeight: FontWeight.w800,
                          height: 1.05,
                        ),
                      ),
                      Text(
                        'Total Coins',
                        style: GoogleFonts.outfit(
                          color: const Color(0xFFFFE58F),
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(width: 8.w),
        Expanded(
          flex: 4,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 12.h),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8E1),
              borderRadius: BorderRadius.circular(18.r),
              border: Border.all(color: const Color(0xFFFFCC00), width: 1.0),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$stepCount',
                  style: GoogleFonts.outfit(
                    color: const Color(0xFF451010),
                    fontSize: 15.sp,
                    fontWeight: FontWeight.w800,
                    height: 1.05,
                  ),
                ),
                SizedBox(height: 1.h),
                Text(
                  stepCount == 1 ? 'Step' : 'Steps',
                  style: GoogleFonts.outfit(
                    color: const Color(0xFF631818),
                    fontSize: 10.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(width: 8.w),
        Expanded(
          flex: 4,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 12.h),
            decoration: BoxDecoration(
              color: const Color(0xFFFAF6F0),
              borderRadius: BorderRadius.circular(18.r),
              border: Border.all(color: const Color(0xFFEADFD5), width: 1.0),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  dailyReset ? 'Daily' : 'Task',
                  style: GoogleFonts.outfit(
                    color: const Color(0xFF451010),
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w800,
                    height: 1.05,
                  ),
                ),
                SizedBox(height: 1.h),
                Text(
                  dailyReset ? 'Resets' : 'Reward',
                  style: GoogleFonts.outfit(
                    color: const Color(0xFF6B6A75),
                    fontSize: 10.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// CONNECTED STEPPER ROADMAP CARD (TIMELINE LAYOUT)
// ---------------------------------------------------------------------------
class _TaskStepperRoadmapCard extends StatelessWidget {
  const _TaskStepperRoadmapCard({required this.item});

  final DailyTaskModel item;

  IconData _getStepIcon(int index, String title) {
    final t = title.toLowerCase();
    if (t.contains('download') || t.contains('install') || index == 1) {
      return Icons.install_mobile_rounded;
    } else if (t.contains('crown') || index == 2) {
      return Icons.workspace_premium_rounded;
    } else if (t.contains('play') || t.contains('game') || index == 3) {
      return Icons.sports_esports_rounded;
    } else if (t.contains('level') || t.contains('upgrade') || index == 4) {
      return Icons.military_tech_rounded;
    }
    return Icons.emoji_events_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final bool isMultiEvent = item.hasEvents && item.events.isNotEmpty;
    final List<_StepItemData> steps = [];

    if (isMultiEvent) {
      for (int i = 0; i < item.events.length; i++) {
        final event = item.events[i];
        final index = i + 1;
        final displayLabel = event.label.trim().isNotEmpty
            ? event.label.trim()
            : (item.dailyRewardEnabled ? 'Day $index' : 'Reach Level $index');

        final duration = event.timerDuration > 0
            ? event.timerDuration
            : item.timerDuration;

        final List<String> eventSubtitles = event.name
            .split(':::')
            .map((seg) => seg
                .replaceAll(
                  RegExp(r'^Day\s*\d+\s*[\-\:\(]*\s*', caseSensitive: false),
                  '',
                )
                .replaceAll(RegExp(r'\s*\)$'), '')
                .trim())
            .where((seg) => seg.isNotEmpty && seg.toLowerCase() != 'task')
            .toList();

        if (eventSubtitles.isEmpty) {
          String fallbackDescription;
          if (duration > 0) {
            if (duration >= 60) {
              final mins = duration ~/ 60;
              final secs = duration % 60;
              fallbackDescription = secs == 0
                  ? 'Use app for $mins min${mins > 1 ? 's' : ''}'
                  : 'Use app for $mins min $secs sec';
            } else {
              fallbackDescription = 'Use app for $duration seconds';
            }
          } else {
            fallbackDescription = 'Complete this task in app';
          }
          eventSubtitles.add(fallbackDescription);
        }

        final bool isStepCompleted = event.completed ||
            event.status.toLowerCase() == 'completed' ||
            event.status.toLowerCase() == 'success' ||
            event.status.toLowerCase() == 'claimed';

        steps.add(_StepItemData(
          stepNumber: index,
          title: displayLabel,
          subtitles: eventSubtitles,
          coins: event.coins,
          isCompleted: isStepCompleted,
          icon: _getStepIcon(index, displayLabel),
        ));
      }
    } else if (item.offerDescription.isNotEmpty) {
      for (int i = 0; i < item.offerDescription.length; i++) {
        final index = i + 1;
        final raw = item.offerDescription[i].trim();
        String title = '';
        List<String> subtitles = [];

        if (raw.contains(':::')) {
          final parts = raw.split(':::');
          title = parts[0].trim();
          subtitles = parts
              .skip(1)
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
        } else {
          title = raw;
          subtitles = [];
        }

        if (title.isEmpty) {
          title = index == 1
              ? 'Download & Install App'
              : (index == 2 ? 'Open & Play Game' : 'Step $index');
        }

        steps.add(_StepItemData(
          stepNumber: index,
          title: title,
          subtitles: subtitles,
          coins: 0,
          isCompleted: false,
          icon: _getStepIcon(index, title),
        ));
      }
    } else {
      steps.add(_StepItemData(
        stepNumber: 1,
        title: 'Download & install the Game',
        subtitles: const ['Install and open the game for the first time'],
        coins: 0,
        isCompleted: false,
        icon: Icons.install_mobile_rounded,
      ));
    }

    const pastelBgs = [
      Color(0xFFFFF8E1),
      Color(0xFFFAF6F0),
      Color(0xFFFFF8E1),
      Color(0xFFFAF6F0),
    ];
    const pastelBadges = [
      Color(0xFFFFCC00),
      Color(0xFFFFE58F),
      Color(0xFFFFCC00),
      Color(0xFFFFE58F),
    ];

    return Column(
      children: List.generate(steps.length, (index) {
        final step = steps[index];
        final bool isCompleted = step.isCompleted;
        final bool isLast = index == steps.length - 1;
        final bool showCoinPill = isMultiEvent ? (step.coins > 0) : isLast;
        final bg = isCompleted
            ? const Color(0xFFEBF9F1)
            : pastelBgs[index % pastelBgs.length];
        final badgeColor = isCompleted
            ? const Color(0xFFD1FAE5)
            : pastelBadges[index % pastelBadges.length];

        return Container(
          margin: EdgeInsets.only(bottom: isLast ? 0 : 10.h),
          padding: EdgeInsets.symmetric(horizontal: 13.w, vertical: 12.h),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20.r),
            border: isCompleted
                ? Border.all(color: const Color(0xFF86EFAC), width: 1)
                : null,
          ),
          child: Row(
            crossAxisAlignment: step.subtitles.length > 1
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              // Large Rounded Pastel Step Number / Check Badge
              Container(
                width: 42.w,
                height: 42.w,
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(14.r),
                ),
                alignment: Alignment.center,
                child: isCompleted
                    ? Icon(
                        Icons.check_rounded,
                        color: const Color(0xFF15803D),
                        size: 22.sp,
                      )
                    : Text(
                        '0${step.stepNumber}',
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF262426),
                          fontSize: 15.sp,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
              SizedBox(width: 12.w),

              // Title & Subtitles
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      step.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF262426),
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    if (step.subtitles.length == 1) ...[
                      SizedBox(height: 3.h),
                      Text(
                        step.subtitles.first,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF6B6A75),
                          fontSize: 11.5.sp,
                          fontWeight: FontWeight.w500,
                          height: 1.25,
                        ),
                      ),
                    ] else if (step.subtitles.length > 1) ...[
                      SizedBox(height: 5.h),
                      ...step.subtitles.map(
                        (sub) => Padding(
                          padding: EdgeInsets.only(bottom: 2.5.h),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 4.5.w,
                                height: 4.5.w,
                                margin: EdgeInsets.only(top: 5.h, right: 6.w),
                                decoration: const BoxDecoration(
                                  color: Color(0xFF262426),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  sub,
                                  style: GoogleFonts.outfit(
                                    color: const Color(0xFF6B6A75),
                                    fontSize: 11.5.sp,
                                    fontWeight: FontWeight.w500,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              if (showCoinPill || isCompleted) ...[
                SizedBox(width: 8.w),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showCoinPill)
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 5.h),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/icons/money.png',
                              width: 13.sp,
                              height: 13.sp,
                              fit: BoxFit.contain,
                            ),
                            SizedBox(width: 3.w),
                            Text(
                              '+${(isMultiEvent ? step.coins : item.coins).formatCoins()}',
                              style: GoogleFonts.outfit(
                                color: const Color(0xFF262426),
                                fontSize: 11.sp,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (isCompleted) ...[
                      SizedBox(height: 4.h),
                      Text(
                        'Done ✓',
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF15803D),
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        );
      }),
    );
  }
}

class _StepItemData {
  final int stepNumber;
  final String title;
  final List<String> subtitles;
  final int coins;
  final bool isCompleted;
  final IconData icon;

  _StepItemData({
    required this.stepNumber,
    required this.title,
    required this.subtitles,
    required this.coins,
    required this.isCompleted,
    required this.icon,
  });
}

// ---------------------------------------------------------------------------
// DISCLAIMER CARD
// ---------------------------------------------------------------------------
class _DisclaimerCard extends StatelessWidget {
  const _DisclaimerCard({this.disclaimers = const []});

  final List<String> disclaimers;

  @override
  Widget build(BuildContext context) {
    final textList = disclaimers.where((d) => d.trim().isNotEmpty).toList();
    final displayList = textList.isNotEmpty
        ? textList
        : SplashService.defaultDisclaimer
            .where((d) => d.trim().isNotEmpty)
            .toList();

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF6F0),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: const Color(0xFFEDE6DA),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: const Color(0xFF262426),
                size: 15.sp,
              ),
              SizedBox(width: 6.w),
              Text(
                'Notice & Disclaimer',
                style: GoogleFonts.outfit(
                  color: const Color(0xFF262426),
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5.sp,
                ),
              ),
            ],
          ),
          SizedBox(height: 6.h),
          if (displayList.isNotEmpty)
            ...displayList.map(
              (d) => Padding(
                padding: EdgeInsets.only(bottom: 4.h),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '• ',
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF262426),
                        fontSize: 11.sp,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        d,
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF6B6A75),
                          fontSize: 11.sp,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Text(
              'Complete all instructions to earn rewards. Rewards are credited following advertiser verification.',
              style: GoogleFonts.outfit(
                color: const Color(0xFF6B6A75),
                fontSize: 11.sp,
                height: 1.3,
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// BOTTOM TASK ACTION BAR (MATCHING DUAL-ACTION PILL DESIGN FROM MOCKUP)
// ---------------------------------------------------------------------------
class _BottomTaskActionBar extends HookConsumerWidget {
  const _BottomTaskActionBar({
    required this.item,
    required this.userId,
    required this.email,
    required this.displayCoins,
  });

  final DailyTaskModel item;
  final String userId;
  final String email;
  final int displayCoins;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storage = useMemoized(() => GetStorage());
    final isInstalled = useState<bool>(false);
    final isSubmitting = useState<bool>(false);
    final isPostbackDone = useState<bool>(false);
    final isDialogShowing = useState<bool>(false);

    final wasTaskRedirected = useState<bool>(storage.read<bool>('redirected_${item.offerId}') ?? false);
    final pendingRedirection = useState<bool>(false);
    final proofStatus = useState<String>('none');
    final proofReason = useState<String>('');
    final isUploadingScreenshot = useState<bool>(false);

    useEffect(() {
      if (item.screenshotVerificationEnabled && userId.isNotEmpty) {
        Future.microtask(() async {
          try {
            final response = await http.post(
              Uri.parse('${AppConst.serverBaseUrl}/app/get-task-screenshot-status'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'userId': userId,
                'offerId': item.offerId,
              }),
            );
            if (response.statusCode == 200) {
              final json = jsonDecode(response.body);
              if (json['success'] == true && json['status'] != null) {
                proofStatus.value = json['status'];
                if (json['proof'] != null) {
                  proofReason.value = json['proof']['rejectionReason'] ?? '';
                }
              }
            }
          } catch (_) {}
        });
      }
      return null;
    }, [item.offerId, userId]);

    final lifecycleState = useAppLifecycleState();

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);

    bool completedAnyMilestoneToday = false;
    if (item.dailyRewardEnabled) {
      for (final e in item.events) {
        if (e.completed || e.status == 'completed' || e.status == 'claimed' || e.status == 'success') {
          if (e.completedAt == null || e.completedAt!.isAfter(todayStart)) {
            completedAnyMilestoneToday = true;
            break;
          }
        }
      }
    }

    DailyTaskEvent? activeEvent;
    if (item.dailyRewardEnabled) {
      if (!completedAnyMilestoneToday) {
        for (final e in item.events) {
          if (e.status == 'active' && !e.completed) {
            activeEvent = e;
            break;
          }
        }
        if (activeEvent == null) {
          for (final e in item.events) {
            if (!e.completed && e.status != 'completed' && e.status != 'claimed' && e.status != 'success') {
              activeEvent = e;
              break;
            }
          }
        }
      }
    }
    final incompleteEvents = item.dailyRewardEnabled
        ? <DailyTaskEvent>[]
        : item.events.where((e) => !e.completed).toList();
    final currentEvent =
        incompleteEvents.isNotEmpty ? incompleteEvents.first : null;

    final requiredDuration = (activeEvent != null && activeEvent.timerDuration > 0)
        ? activeEvent.timerDuration
        : ((currentEvent != null && currentEvent.timerDuration > 0)
            ? currentEvent.timerDuration
            : item.timerDuration);

    final allEventsCompletedToday = item.events.isNotEmpty &&
        item.events.every((e) => e.completed || e.status == 'completed');

    final isFullyCompleted = !item.dailyReset &&
        ((!item.dailyRewardEnabled &&
                currentEvent == null &&
                allEventsCompletedToday) ||
            (item.dailyRewardEnabled && allEventsCompletedToday));

    final isEligibleNextDay = (item.dailyRewardEnabled &&
            !isFullyCompleted &&
            (activeEvent == null || completedAnyMilestoneToday)) ||
        (item.dailyReset && allEventsCompletedToday);

    final isCompleted = isFullyCompleted || isEligibleNextDay;

    final isSinglePackageMethod = item.taskMethod == 'SinglePackage' ||
        (item.packageEnabled &&
            !item.timerEnabled &&
            !item.dailyRewardEnabled &&
            !item.screenshotVerificationEnabled &&
            item.events.isEmpty &&
            item.taskMethod != 'Package' &&
            (item.s2sOnly || item.redirectionUrl.trim().isNotEmpty));

    Future<void> triggerPostback() async {
      if (isSubmitting.value || isPostbackDone.value) return;
      isSubmitting.value = true;

      final currentEventId = activeEvent?.eventId ?? currentEvent?.eventId;
      final errorMessage = await DailyTaskService.dailyTaskPostback(
        userId: userId,
        email: email,
        offerId: item.offerId,
        appName: SplashService.appName.lows(),
        packageName: item.packageEnabled ? item.packageName : null,
        elapsedSeconds: item.timerEnabled ? requiredDuration : null,
        eventId: currentEventId,
      );

      if (errorMessage == null) {
        final earnedCoins = activeEvent?.coins ?? item.coins;
        AnalyticsService.logCustomEvent(
          'complete_daily_task',
          parameters: {
            'userId': userId,
            'offerId': item.offerId,
            'coins': earnedCoins,
          },
        );
        TrackMyUserService.triggerDynamicEvent(
          screen: 'daily_task',
          action: 'daily_task_milestone_claim',
        );
        isPostbackDone.value = true;
        isSubmitting.value = false;
        storage.remove('timer_${item.offerId}_elapsed');
        storage.remove('timer_${item.offerId}_start_time');
        if (currentEventId != null && currentEventId.isNotEmpty) {
          storage.remove('timer_${item.offerId}_${currentEventId}_start_time');
        }
        storage.remove('timer_${item.offerId}_running');
        storage.remove('redirected_${item.offerId}');

        final remainingDays = item.events.where((e) => e.eventId != currentEventId && e.status != 'completed' && !e.completed).toList();
        if (isFullyCompleted || !item.dailyRewardEnabled || remainingDays.isEmpty) {
          storage.remove('started_${item.offerId}');
        } else {
          storage.write('started_${item.offerId}', true);
        }

        ref.invalidate(dailyTaskProvider);

        if (context.mounted) {
          await DailyTaskPopup.showSuccess(
            context: context,
            title: 'Task Completed!',
            message: (item.dailyRewardEnabled && remainingDays.isNotEmpty)
                ? 'Congratulations! +${earnedCoins.formatCoins()} Coins added to your account. Next day milestone will unlock tomorrow at 12:00 AM IST!'
                : 'Congratulations! +${earnedCoins.formatCoins()} Coins added to your account.',
          );
          if (context.mounted) {
            AutoRouter.of(context).maybePop();
          }
        }
      } else {
        isSubmitting.value = false;
        if (context.mounted) {
          DailyTaskPopup.showTaskNotCompleted(
            context: context,
            message: errorMessage,
          );
        }
      }
    }

    Future<void> checkTaskStatus(bool isResume) async {
      if (isSubmitting.value || isPostbackDone.value) return;

      final wasRedirected =
          storage.read<bool>('redirected_${item.offerId}') ?? false;
      final wasRunning =
          storage.read<bool>('timer_${item.offerId}_running') ?? false;

      if (!wasRedirected && !wasRunning) return;

      final eventId = activeEvent?.eventId ?? currentEvent?.eventId ?? '';

      if (item.packageEnabled) {
        final pkg = item.packageName.trim();
        final installed = await AppManager.isAppInstalled(pkg);
        isInstalled.value = installed;

        if (isSinglePackageMethod) {
          storage.write('redirected_${item.offerId}', false);
          if (!installed && isResume && pkg.isNotEmpty) {
            for (final delayMs in [1000, 2500, 5000]) {
              Future.delayed(Duration(milliseconds: delayMs), () async {
                if (!context.mounted) return;
                final nowInstalled = await AppManager.isAppInstalled(pkg);
                if (nowInstalled && context.mounted) {
                  isInstalled.value = true;
                }
              });
            }
          }
          return;
        }

        if (installed) {
          if (item.timerEnabled && requiredDuration > 0) {
            final savedRunning =
                storage.read<bool>('timer_${item.offerId}_running') ?? false;
            final savedStartTimeMs = (eventId.isNotEmpty
                    ? storage.read<int>('timer_${item.offerId}_${eventId}_start_time')
                    : null) ??
                storage.read<int>('timer_${item.offerId}_start_time');

            DateTime? calculatedStart;
            if (savedStartTimeMs != null && savedStartTimeMs > 0) {
              calculatedStart =
                  DateTime.fromMillisecondsSinceEpoch(savedStartTimeMs);
            } else {
              final installTimeMs =
                  await AppManager.getInstallTime(pkg);
              final redirected =
                  storage.read<bool>('redirected_${item.offerId}') ?? false;
              if (installTimeMs > 0 && redirected) {
                calculatedStart =
                    DateTime.fromMillisecondsSinceEpoch(installTimeMs);
                storage.write('timer_${item.offerId}_start_time', installTimeMs);
                if (eventId.isNotEmpty) {
                  storage.write('timer_${item.offerId}_${eventId}_start_time', installTimeMs);
                }
              }
            }

            if (calculatedStart != null) {
              final hasPerm = await AppManager.checkUsagePermission();
              if (!hasPerm) {
                storage.write('timer_${item.offerId}_running', false);
                return;
              }

              final usageSec = await AppManager.getAppUsageDuration(
                item.packageName,
                calculatedStart.millisecondsSinceEpoch,
              );

              if (usageSec >= requiredDuration) {
                storage.write('timer_${item.offerId}_running', false);
                await triggerPostback();
              } else {
                if (isResume && context.mounted && !isDialogShowing.value) {
                  isDialogShowing.value = true;
                  final currentUsage = usageSec > 0 ? usageSec : 0;
                  final usageMessage =
                      'App Usage Incomplete\n\n'
                      '⏱️ Completed: ${currentUsage}s out of ${requiredDuration}s\n\n'
                      'Please open and use the app for the full duration to claim your reward.';

                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    DailyTaskPopup.showTaskNotCompleted(
                      context: context,
                      message: usageMessage,
                      onDismiss: () {
                        isDialogShowing.value = false;
                      },
                    );
                  });
                }
              }
            }
          } else {
            final isSinglePkgOrS2S =
                item.s2sOnly || item.taskMethod == 'SinglePackage';
            if (!item.hasEvents && !isSinglePkgOrS2S) {
              await triggerPostback();
            } else {
              storage.write('redirected_${item.offerId}', false);
            }
          }
        } else {
          final redirected =
              storage.read<bool>('redirected_${item.offerId}') ?? false;
          if (redirected) {
            storage.write('redirected_${item.offerId}', false);
            if (isResume && context.mounted && !isDialogShowing.value) {
              isDialogShowing.value = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                DailyTaskPopup.showAppNotInstalled(
                  context: context,
                  message:
                      'The app is not installed yet. Please install the app to complete the task and receive your coins.',
                  onDismiss: () {
                    isDialogShowing.value = false;
                  },
                );
              });
            }
          }
        }
      } else {
        if (item.timerEnabled && requiredDuration > 0) {
          final savedRunning =
              storage.read<bool>('timer_${item.offerId}_running') ?? false;
          final savedStartTimeMs =
              storage.read<int>('timer_${item.offerId}_start_time');
          final wasRedirected =
              storage.read<bool>('redirected_${item.offerId}') ?? false;

          if (savedRunning || wasRedirected) {
            int sessionSec = 0;
            if (savedStartTimeMs != null && savedStartTimeMs > 0) {
              sessionSec = (DateTime.now().millisecondsSinceEpoch - savedStartTimeMs) ~/ 1000;
              if (sessionSec < 0) sessionSec = 0;
            }
            final prevElapsed = storage.read<int>('timer_${item.offerId}_elapsed') ?? 0;
            final totalElapsed = prevElapsed + sessionSec;
            storage.write('timer_${item.offerId}_elapsed', totalElapsed);
            storage.remove('timer_${item.offerId}_start_time');

            if (totalElapsed >= requiredDuration) {
              storage.write('timer_${item.offerId}_running', false);
              storage.remove('timer_${item.offerId}_elapsed');
              storage.write('redirected_${item.offerId}', false);
              await triggerPostback();
            } else {
              if (isResume && context.mounted && !isDialogShowing.value) {
                isDialogShowing.value = true;
                final timerMessage =
                    'Task Timer Incomplete\n\n'
                    '⏱️ Completed: ${totalElapsed}s out of ${requiredDuration}s\n\n'
                    'Please stay on the page for the full duration to claim your reward.';

                WidgetsBinding.instance.addPostFrameCallback((_) {
                  DailyTaskPopup.showTaskNotCompleted(
                    context: context,
                    message: timerMessage,
                    onDismiss: () {
                      isDialogShowing.value = false;
                    },
                  );
                });
              }
            }
          }
        } else {
          storage.write('redirected_${item.offerId}', false);
        }
      }
    }

    useEffect(() {
      if (item.packageEnabled && item.packageName.trim().isNotEmpty) {
        AppManager.isAppInstalled(item.packageName.trim()).then((installed) {
          isInstalled.value = installed;
          if (installed) {
            final started = storage.read<bool>('started_${item.offerId}') ?? false;
            final redirected = storage.read<bool>('redirected_${item.offerId}') ?? false;
            final hasProgress = started ||
                redirected ||
                (item.hasEvents &&
                    item.events.any((e) => e.completed || e.status == 'completed'));
            if (!hasProgress) {
              storage.write('pre_installed_${item.offerId}', true);
              storage.write('pre_installed_pkg_${item.packageName.trim()}', true);
            }
          }
        });
      }
      checkTaskStatus(false);
      return null;
    }, []);

    useEffect(() {
      if (lifecycleState == AppLifecycleState.resumed) {
        if (item.packageEnabled && item.packageName.trim().isNotEmpty) {
          AppManager.isAppInstalled(item.packageName.trim()).then((installed) {
            isInstalled.value = installed;
          });
        }
        if (pendingRedirection.value) {
          pendingRedirection.value = false;
          wasTaskRedirected.value = true;
          storage.write('redirected_${item.offerId}', true);
        }
        checkTaskStatus(true);
      }
      return null;
    }, [lifecycleState]);

    Future<void> onStartTaskTap() async {
      if (isSubmitting.value) return;

      if (isFullyCompleted) {
        if (item.dailyReset) {
          DailyTaskPopup.showSuccess(
            context: context,
            title: 'Completed for Today!',
            message:
                'You have completed all milestones for today! This task will refresh and become eligible again tomorrow at 12:00 AM IST.',
          );
        } else {
          DailyTaskPopup.showSuccess(
            context: context,
            title: 'Task Completed!',
            message:
                'You have already completed this task and earned all rewards.',
          );
        }
        return;
      }

      if (isEligibleNextDay) {
        DailyTaskPopup.showSuccess(
          context: context,
          title: 'Eligible Tomorrow',
          message:
              'You have completed today\'s milestone! The next day task will unlock tomorrow at 12:00 AM IST.',
        );
        return;
      }

      if (item.packageEnabled) {
        final pkg = item.packageName.trim();
        final wasPreInstalled =
            (storage.read<bool>('pre_installed_${item.offerId}') ?? false) ||
            (storage.read<bool>('pre_installed_pkg_$pkg') ?? false);
        if (wasPreInstalled) {
          if (context.mounted) {
            DailyTaskPopup.showTaskNotCompleted(
              context: context,
              message:
                  'This offer is only for new users. This app was already installed on your device.',
            );
          }
          return;
        }
      }

      storage.write('started_${item.offerId}', true);
      final eventId = activeEvent?.eventId ?? currentEvent?.eventId ?? '';

      if (item.packageEnabled) {
        final needsUsagePermission =
            item.timerEnabled || item.dailyRewardEnabled;
        if (needsUsagePermission) {
          final hasPermission = await AppManager.checkUsagePermission();
          if (!hasPermission) {
            if (context.mounted) {
              await DailyTaskPopup.showUsagePermission(
                context: context,
                onAllow: () async {
                  await AppManager.openUsageSettings();
                },
              );
            }
            return;
          }
        }

        final pkg = item.packageName.trim();
        final installed = await AppManager.isAppInstalled(pkg);
        isInstalled.value = installed;

        if (installed) {
          final launched = await AppManager.launchApp(pkg);
          if (launched) {
            if (item.timerEnabled) {
              storage.write('timer_${item.offerId}_running', true);
              final existingStart = (eventId.isNotEmpty
                      ? storage.read<int>('timer_${item.offerId}_${eventId}_start_time')
                      : null) ??
                  storage.read<int>('timer_${item.offerId}_start_time');
              if (existingStart == null || existingStart <= 0) {
                final nowMs = DateTime.now().millisecondsSinceEpoch;
                if (eventId.isNotEmpty) {
                  storage.write('timer_${item.offerId}_${eventId}_start_time', nowMs);
                }
                storage.write('timer_${item.offerId}_start_time', nowMs);
              }
            }
          } else {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Failed to open app. Please try again.'),
                ),
              );
            }
          }
        } else {
          final url = item.redirectionUrl.isEmpty
              ? 'https://play.google.com/store'
              : item.getRedirectionUrlForEvent(eventId);

          if (context.mounted) {
            await LaunchUrl.inWeb(url: url, context: context);
          }
        }
      } else {
        if (item.timerEnabled) {
          storage.write('timer_${item.offerId}_running', true);
          storage.write(
            'timer_${item.offerId}_start_time',
            DateTime.now().millisecondsSinceEpoch,
          );
        }
        final url = item.getRedirectionUrlForEvent(eventId);
        if (context.mounted) {
          await LaunchUrl.inWeb(url: url, context: context);
        }
      }
    }

    String getButtonText() {
      if (isFullyCompleted) {
        if (item.dailyReset) {
          return 'Eligible Next Day';
        }
        return 'Completed';
      }
      if (isEligibleNextDay) {
        return 'Eligible Next Day';
      }
      if (isSubmitting.value) return 'Submitting...';
      if (item.packageEnabled && item.packageName.trim().isNotEmpty) {
        final pkg = item.packageName.trim();
        final wasPreInstalled =
            (storage.read<bool>('pre_installed_${item.offerId}') ?? false) ||
            (storage.read<bool>('pre_installed_pkg_$pkg') ?? false);
        if (wasPreInstalled) {
          return 'Not Eligible';
        }
        if (isInstalled.value) {
          return 'Open App';
        }
        if (item.redirectionUrl.isEmpty) {
          return 'Open Store';
        }
      }
      return 'Start';
    }

    Future<void> handleUploadScreenshot() async {
      // Package verification check
      if (item.packageEnabled && item.packageName.trim().isNotEmpty) {
        final installed = await AppManager.isAppInstalled(item.packageName.trim());
        if (!installed) {
          if (!context.mounted) return;
          DailyTaskPopup.showTaskNotCompleted(
            context: context,
            message: 'Targeted app installation requirement not fulfilled. Please install the app first before uploading screenshot proof.',
          );
          return;
        }
      }

      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
      if (image == null) return;

      if (!context.mounted) return;
      showDialog(
        context: context,
        builder: (dialogCtx) {
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20.r)),
            backgroundColor: Colors.white,
            elevation: 8,
            child: Padding(
              padding: EdgeInsets.all(20.w),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Confirm Screenshot Proof',
                    style: GoogleFonts.outfit(
                      fontSize: 17.sp,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF451010),
                    ),
                  ),
                  SizedBox(height: 14.h),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14.r),
                    child: Image.file(
                      File(image.path),
                      height: 210.h,
                      fit: BoxFit.contain,
                    ),
                  ),
                  SizedBox(height: 14.h),
                  Text(
                    'Submit this screenshot proof for admin verification and reward processing?',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(fontSize: 13.sp, color: const Color(0xFF6B6A75)),
                  ),
                  SizedBox(height: 20.h),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                            padding: EdgeInsets.symmetric(vertical: 12.h),
                          ),
                          onPressed: () => Navigator.pop(dialogCtx),
                          child: Text(
                            'Cancel',
                            style: GoogleFonts.outfit(color: const Color(0xFF6B6A75), fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      SizedBox(width: 12.w),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF451010),
                            side: const BorderSide(color: Color(0xFFFFCC00), width: 1.4),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                            padding: EdgeInsets.symmetric(vertical: 12.h),
                          ),
                          onPressed: () async {
                            Navigator.pop(dialogCtx);
                            isUploadingScreenshot.value = true;
                            try {
                              final request = http.MultipartRequest(
                                'POST',
                                Uri.parse('${AppConst.serverBaseUrl}/app/submit-task-screenshot'),
                              );
                              request.fields['userId'] = userId;
                              request.fields['userEmail'] = email;
                              request.fields['appName'] = 'GameDost';
                              request.fields['offerId'] = item.offerId;
                              request.fields['offerName'] = item.offerName;
                              request.fields['coins'] = '${item.coins}';

                              request.files.add(
                                await http.MultipartFile.fromPath('screenshot', image.path),
                              );

                              final streamedRes = await request.send();
                              final res = await http.Response.fromStream(streamedRes);

                              if (res.statusCode == 200) {
                                proofStatus.value = 'pending';
                                if (context.mounted) {
                                  DailyTaskPopup.showSuccess(
                                    context: context,
                                    title: 'Verification Pending!',
                                    message: 'Your proof has been submitted for admin verification. Reward coins will be credited upon approval.',
                                  );
                                }
                              } else {
                                if (context.mounted) {
                                  DailyTaskPopup.showTaskNotCompleted(
                                    context: context,
                                    message: 'Failed to upload screenshot proof. Please try again.',
                                  );
                                }
                              }
                            } catch (e) {
                              if (context.mounted) {
                                DailyTaskPopup.showTaskNotCompleted(
                                  context: context,
                                  message: 'Network connection error. Please check your internet connection.',
                                );
                              }
                            } finally {
                              isUploadingScreenshot.value = false;
                            }
                          },
                          child: Text(
                            'Submit',
                            style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    return Container(
      padding: EdgeInsets.fromLTRB(
        16.w,
        10.h,
        16.w,
        MediaQuery.of(context).padding.bottom + 14.h,
      ),
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              if (!isSinglePackageMethod && (!isInstalled.value || item.timerEnabled)) {
                pendingRedirection.value = true;
              }
              onStartTaskTap();
            },
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                _LuminousShimmerButton(
                  child: Container(
                    height: 58.h,
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(20.w, 0, 10.w, 0),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF631818), Color(0xFF451010)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(30.r),
                      border: Border.all(
                        color: const Color(0xFFFFCC00),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF451010).withValues(alpha: 0.28),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        if (isSubmitting.value)
                          const Expanded(
                            child: Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Color(0xFFFFE58F),
                                ),
                              ),
                            ),
                          )
                        else ...[
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  getButtonText(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.outfit(
                                    color: Colors.white,
                                    fontSize: 15.5.sp,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                    height: 1.05,
                                  ),
                                ),
                                if (displayCoins > 0 && !isCompleted) ...[
                                  SizedBox(height: 3.h),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Image.asset(
                                        'assets/icons/money.png',
                                        width: 13.w,
                                        height: 13.w,
                                        fit: BoxFit.contain,
                                      ),
                                      SizedBox(width: 4.w),
                                      Text(
                                        'Get upto ${displayCoins.formatCoins()} coins',
                                        style: GoogleFonts.outfit(
                                          color: const Color(0xFFFFE58F),
                                          fontSize: 11.sp,
                                          fontWeight: FontWeight.w600,
                                          height: 1.0,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          SizedBox(width: 10.w),
                          Container(
                            width: 40.w,
                            height: 40.w,
                            decoration: const BoxDecoration(
                              color: Color(0xFFFFCC00),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              isCompleted
                                  ? (item.dailyReset || isEligibleNextDay
                                      ? Icons.schedule_rounded
                                      : Icons.check_circle_rounded)
                                  : Icons.arrow_forward_rounded,
                              color: const Color(0xFF451010),
                              size: 20.sp,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // Top-Right Circular White/Black "AD" Badge
                Positioned(
                  top: -6.h,
                  right: 10.w,
                  child: Container(
                    width: 20.w,
                    height: 20.w,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFCC00),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF451010),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'AD',
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF451010),
                        fontSize: 8.sp,
                        fontWeight: FontWeight.w900,
                        height: 1.0,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (item.screenshotVerificationEnabled && (proofStatus.value != 'none' || wasTaskRedirected.value) && !isCompleted) ...[
            SizedBox(height: 10.h),
            if (proofStatus.value == 'pending')
              Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 16.w),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(16.r),
                  border: Border.all(color: const Color(0xFFF59E0B)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.hourglass_top_rounded, color: const Color(0xFFD97706), size: 18.sp),
                    SizedBox(width: 8.w),
                    Text(
                      'Verification Pending',
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF92400E),
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              )
            else if (proofStatus.value == 'approved')
              Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 16.w),
                decoration: BoxDecoration(
                  color: const Color(0xFFD1FAE5),
                  borderRadius: BorderRadius.circular(16.r),
                  border: Border.all(color: const Color(0xFF10B981)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.check_circle_rounded, color: const Color(0xFF059669), size: 18.sp),
                    SizedBox(width: 8.w),
                    Text(
                      'Verification Approved',
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF065F46),
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              )
            else if (proofStatus.value == 'rejected_final')
              Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 16.w),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(16.r),
                  border: Border.all(color: const Color(0xFFEF4444)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.cancel_rounded, color: const Color(0xFFDC2626), size: 18.sp),
                        SizedBox(width: 8.w),
                        Text(
                          'Verification Rejected (0 Coins)',
                          style: GoogleFonts.outfit(
                            color: const Color(0xFF991B1B),
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    if (proofReason.value.isNotEmpty) ...[
                      SizedBox(height: 4.h),
                      Text(
                        'Reason: ${proofReason.value}',
                        style: GoogleFonts.outfit(
                          color: const Color(0xFFB91C1C),
                          fontSize: 11.5.sp,
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              )
            else
              GestureDetector(
                onTap: isUploadingScreenshot.value ? null : handleUploadScreenshot,
                child: Container(
                  height: 50.h,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF631818), Color(0xFF451010)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(25.r),
                    border: Border.all(color: const Color(0xFFFFCC00), width: 1.4),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF451010).withValues(alpha: 0.24),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Center(
                    child: isUploadingScreenshot.value
                        ? SizedBox(
                            width: 18.w,
                            height: 18.w,
                            child: const CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.upload_file_rounded, color: Colors.white, size: 19.sp),
                              SizedBox(width: 8.w),
                              Text(
                                proofStatus.value == 'rejected' ? 'RE-UPLOAD SCREENSHOT PROOF' : 'UPLOAD SCREENSHOT PROOF',
                                style: GoogleFonts.outfit(
                                  color: Colors.white,
                                  fontSize: 14.sp,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Luminous Unified Full-Button Shimmer Sweep (Matching Super Offer Step 1 Collect Button)
class _LuminousShimmerButton extends HookWidget {
  const _LuminousShimmerButton({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ctrl = useAnimationController(
      duration: const Duration(milliseconds: 2800),
    );

    useEffect(() {
      ctrl.repeat();
      return null;
    }, [ctrl]);

    return ClipRRect(
      borderRadius: BorderRadius.circular(30.r),
      child: AnimatedBuilder(
        animation: ctrl,
        builder: (context, child) {
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) {
              final double offset = (ctrl.value * 2.8) - 1.4;
              return LinearGradient(
                begin: const Alignment(-1.0, -0.3),
                end: const Alignment(1.0, 0.3),
                colors: [
                  Colors.white.withValues(alpha: 0.0),
                  Colors.white.withValues(alpha: 0.22),
                  Colors.white.withValues(alpha: 0.85),
                  Colors.white.withValues(alpha: 0.22),
                  Colors.white.withValues(alpha: 0.0),
                ],
                stops: const [0.0, 0.35, 0.5, 0.65, 1.0],
                transform: _OffsetGradientTransform(offset),
              ).createShader(bounds);
            },
            child: child,
          );
        },
        child: child,
      ),
    );
  }
}

class _OffsetGradientTransform extends GradientTransform {
  const _OffsetGradientTransform(this.offset);
  final double offset;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(bounds.width * offset, 0.0, 0.0);
  }
}