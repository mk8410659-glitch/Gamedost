import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../services/launch_url.dart';
import '../../../../../utils/routes/routes_import.gr.dart';
import '../../../../../widgets/common/custom_loading.dart';
import '../../../../b_splash_stage/splash_service.dart';
import 'model/giveaway_model.dart';
import 'provider/giveaway_provider.dart';

@RoutePage()
class GiveawayScreen extends HookConsumerWidget {
  const GiveawayScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useEffect(() {
      Future.microtask(() {
        ref.invalidate(GiveawayProviders.giveawaysProvider);
      });
      return null;
    }, const []);

    final selectedIndex = useState<int>(0);
    final pageController = usePageController(initialPage: 0);
    final giveawaysAsync = ref.watch(GiveawayProviders.giveawaysProvider);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Color(0xFFFAF6F0),
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFFAF6F0),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 8.h),

              // =========================================================
              // Top Header Bar: Modern Back Button + Title + Tutorial Pill
              // =========================================================
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                child: Row(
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
                    Expanded(
                      child: Text(
                        'Giveaways',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18.5.sp,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF451010),
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    // Right: "How To?" Button
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        LaunchUrl.inWeb(
                          url: SplashService.getTutorialUrl(
                            'giveaway',
                            SplashService.urlConfig.giveawayTutorial,
                          ),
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
                              size: 15.sp,
                            ),
                            SizedBox(width: 5.w),
                            Text(
                              'How To?',
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF451010),
                                fontSize: 11.5.sp,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: 14.h),

              // =========================================================
              // Modern Segmented Filter Tabs
              // =========================================================
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                child: Container(
                  padding: EdgeInsets.all(4.r),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFDF9),
                    borderRadius: BorderRadius.circular(16.r),
                    border: Border.all(
                      color: const Color(0xFFEDE6DA),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _FilterTab(
                          label: 'Live Giveaways',
                          icon: Icons.local_fire_department_rounded,
                          isSelected: selectedIndex.value == 0,
                          onTap: () {
                            HapticFeedback.lightImpact();
                            selectedIndex.value = 0;
                            pageController.animateToPage(
                              0,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeInOut,
                            );
                          },
                        ),
                      ),
                      SizedBox(width: 6.w),
                      Expanded(
                        child: _FilterTab(
                          label: 'Completed',
                          icon: Icons.emoji_events_rounded,
                          isSelected: selectedIndex.value == 1,
                          onTap: () {
                            HapticFeedback.lightImpact();
                            selectedIndex.value = 1;
                            pageController.animateToPage(
                              1,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeInOut,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              SizedBox(height: 14.h),

              // =========================================================
              // Main Giveaway Grid Pages
              // =========================================================
              Expanded(
                child: giveawaysAsync.when(
                  loading: () => const Center(
                    child: GlowLightingSpinner(size: 28),
                  ),
                  error: (_, __) => Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 56.w,
                          height: 56.w,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEE2E2),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFFECACA),
                              width: 1.0,
                            ),
                          ),
                          child: Icon(
                            Icons.cloud_off_rounded,
                            color: const Color(0xFFEF4444),
                            size: 26.sp,
                          ),
                        ),
                        SizedBox(height: 12.h),
                        Text(
                          'error-subtitle'.tr(),
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF6B6A75),
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  data: (_) {
                    final ongoingAndUpcoming = [
                      ...ref.watch(GiveawayProviders.filteredGiveawaysProvider(GiveawayStatus.upcoming)),
                      ...ref.watch(GiveawayProviders.filteredGiveawaysProvider(GiveawayStatus.ongoing)),
                    ];

                    final declared = ref.watch(GiveawayProviders.filteredGiveawaysProvider(GiveawayStatus.declared));

                    return PageView(
                      controller: pageController,
                      onPageChanged: (index) {
                        selectedIndex.value = index;
                      },
                      children: [
                        _buildGiveawayGrid(
                          context: context,
                          ref: ref,
                          list: ongoingAndUpcoming,
                          emptyMsg: 'No live giveaways at this moment',
                          isDeclaredTab: false,
                        ),
                        _buildGiveawayGrid(
                          context: context,
                          ref: ref,
                          list: declared,
                          emptyMsg: 'No completed giveaways yet',
                          isDeclaredTab: true,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGiveawayGrid({
    required BuildContext context,
    required WidgetRef ref,
    required List<GiveawayModel> list,
    required String emptyMsg,
    required bool isDeclaredTab,
  }) {
    return RefreshIndicator(
      color: const Color(0xFF451010),
      backgroundColor: const Color(0xFFFFFDF9),
      onRefresh: () async {
        HapticFeedback.lightImpact();
        ref.invalidate(GiveawayProviders.giveawaysProvider);
        try {
          await ref.read(GiveawayProviders.giveawaysProvider.future);
        } catch (_) {}
      },
      child: list.isEmpty
          ? LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 32.w),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 22.w,
                          vertical: 28.h,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFDF9),
                          borderRadius: BorderRadius.circular(22.r),
                          border: Border.all(
                            color: const Color(0xFFEDE6DA),
                            width: 1,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 60.w,
                              height: 60.w,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF8E1),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFFFFCC00),
                                  width: 1,
                                ),
                              ),
                              child: Icon(
                                isDeclaredTab
                                    ? Icons.emoji_events_rounded
                                    : Icons.card_giftcard_rounded,
                                color: const Color(0xFF631818),
                                size: 28.sp,
                              ),
                            ),
                            SizedBox(height: 14.h),
                            Text(
                              emptyMsg,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF451010),
                                fontSize: 14.5.sp,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            SizedBox(height: 5.h),
                            Text(
                              isDeclaredTab
                                  ? 'Past giveaway winners will appear here once announced.'
                                  : 'Check back soon for new giveaways and grand reward events!',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF6B6A75),
                                fontSize: 11.5.sp,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : ListView.separated(
              padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 24.h),
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              itemCount: list.length,
              separatorBuilder: (_, __) => SizedBox(height: 14.h),
              itemBuilder: (_, index) {
                final giveaway = list[index];
                return _GiveawayCard(
                  userId: userId,
                  giveaway: giveaway,
                );
              },
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Modern Giveaway Card Component (Matching App Card Standard)
// ---------------------------------------------------------------------------
class _GiveawayCard extends HookConsumerWidget {
  const _GiveawayCard({
    required this.giveaway,
    required this.userId,
  });

  final GiveawayModel giveaway;
  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPressed = useState(false);
    final joined = ref.watch(
      GiveawayProviders.joinedProvider((userId, giveaway.id)),
    );

    final serverTime = ref.watch(GiveawayProviders.tickingServerTimeProvider).value;
    if (serverTime == null) return const SizedBox.shrink();

    final status = giveaway.getStatus(serverTime);
    final progress = giveaway.totalSlots > 0
        ? (giveaway.joinedCount / giveaway.totalSlots).clamp(0.0, 1.0)
        : 0.0;

    final isLive = status == GiveawayStatus.ongoing;
    final isDeclared = status == GiveawayStatus.declared;

    return GestureDetector(
      onTapDown: (_) {
        isPressed.value = true;
        HapticFeedback.lightImpact();
      },
      onTapUp: (_) {
        isPressed.value = false;
        AutoRouter.of(context).push(
          GiveawayDetailScreenRoute(
            giveaway: giveaway,
            userId: userId,
          ),
        );
      },
      onTapCancel: () => isPressed.value = false,
      child: AnimatedScale(
        scale: isPressed.value ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeInOut,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFFFFFDF9),
            borderRadius: BorderRadius.circular(22.r),
            border: Border.all(
              color: const Color(0xFFEDE6DA),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF451010).withValues(alpha: 0.06),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Wide Editorial Banner Image
              Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 2.25,
                    child: Image.network(
                      giveaway.bannerUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: const Color(0xFFFFF8E1),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.card_giftcard_rounded,
                          color: const Color(0xFF631818),
                          size: 36.sp,
                        ),
                      ),
                    ),
                  ),

                  // Status Pill (Top-Left)
                  Positioned(
                    top: 10.h,
                    left: 10.w,
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                      decoration: BoxDecoration(
                        color: isDeclared
                            ? const Color(0xFFD97706)
                            : (isLive
                                ? const Color(0xFFE11D48)
                                : const Color(0xFF451010)),
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isLive) ...[
                            Container(
                              width: 6.w,
                              height: 6.w,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                            SizedBox(width: 5.w),
                          ],
                          Text(
                            isDeclared
                                ? 'RESULTS'
                                : (isLive ? 'LIVE' : 'UPCOMING'),
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white,
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Joined Badge (Top-Right)
                  if (joined)
                    Positioned(
                      top: 10.h,
                      right: 10.w,
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 4.h),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2F6EC),
                          borderRadius: BorderRadius.circular(10.r),
                          border: Border.all(
                            color: const Color(0xFF86EFAC),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              color: const Color(0xFF15803D),
                              size: 12.sp,
                            ),
                            SizedBox(width: 4.w),
                            Text(
                              'JOINED',
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF15803D),
                                fontSize: 9.5.sp,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),

              // 2. Clean Body Content
              Padding(
                padding: EdgeInsets.fromLTRB(14.w, 12.h, 14.w, 14.h),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Title + Slots Count Pill
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            giveaway.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF451010),
                              fontSize: 16.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        SizedBox(width: 8.w),
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAF6F0),
                            borderRadius: BorderRadius.circular(10.r),
                            border: Border.all(
                              color: const Color(0xFFEDE6DA),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.people_alt_rounded,
                                color: const Color(0xFF451010),
                                size: 12.sp,
                              ),
                              SizedBox(width: 4.w),
                              Text(
                                '${giveaway.joinedCount}/${giveaway.totalSlots}',
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF451010),
                                  fontSize: 11.sp,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    SizedBox(height: 10.h),

                    // Slim Progress Bar
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6.r),
                      child: Container(
                        height: 6.h,
                        width: double.infinity,
                        color: const Color(0xFFFAF6F0),
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: progress,
                          child: Container(
                            decoration: BoxDecoration(
                              color: isDeclared
                                  ? const Color(0xFFFFCC00)
                                  : const Color(0xFF451010),
                            ),
                          ),
                        ),
                      ),
                    ),

                    SizedBox(height: 12.h),

                    // Footer Row: Status Hint + Compact Pill Button
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            isDeclared
                                ? 'Winners announced'
                                : (isLive
                                    ? '${(giveaway.totalSlots - giveaway.joinedCount).clamp(0, giveaway.totalSlots)} slots left'
                                    : 'Starting soon'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF6B6A75),
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        SizedBox(width: 10.w),
                        Container(
                          height: 38.h,
                          padding: EdgeInsets.symmetric(horizontal: 14.w),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isDeclared
                                ? const Color(0xFFFFF8E1)
                                : (joined
                                    ? const Color(0xFFE2F6EC)
                                    : const Color(0xFF451010)),
                            borderRadius: BorderRadius.circular(12.r),
                            border: isDeclared
                                ? Border.all(
                                    color: const Color(0xFFFFCC00),
                                    width: 1,
                                  )
                                : (joined
                                    ? Border.all(
                                        color: const Color(0xFF86EFAC),
                                        width: 1,
                                      )
                                    : null),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isDeclared
                                    ? Icons.emoji_events_rounded
                                    : (joined
                                        ? Icons.check_circle_rounded
                                        : Icons.arrow_forward_rounded),
                                color: isDeclared
                                    ? const Color(0xFF451010)
                                    : (joined
                                        ? const Color(0xFF15803D)
                                        : const Color(0xFFFFCC00)),
                                size: 15.sp,
                              ),
                              SizedBox(width: 5.w),
                              Text(
                                isDeclared
                                    ? 'View Winners'
                                    : (joined ? 'Joined' : 'Enter'),
                                style: GoogleFonts.plusJakartaSans(
                                  color: isDeclared
                                      ? const Color(0xFF451010)
                                      : (joined
                                          ? const Color(0xFF15803D)
                                          : Colors.white),
                                  fontSize: 12.5.sp,
                                  fontWeight: FontWeight.w800,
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
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Modern Tab Component
// ---------------------------------------------------------------------------
class _FilterTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _FilterTab({
    required this.label,
    required this.icon,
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
        height: 38.h,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF451010) : Colors.transparent,
          borderRadius: BorderRadius.circular(12.r),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isSelected ? const Color(0xFFFFCC00) : const Color(0xFF6B6A75),
              size: 15.sp,
            ),
            SizedBox(width: 6.w),
            Text(
              label,
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                color: isSelected ? Colors.white : const Color(0xFF6B6A75),
                fontSize: 12.5.sp,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
