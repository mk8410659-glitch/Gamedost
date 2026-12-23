import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../utils/helper/helper.dart';
import '../../../../../utils/routes/routes_import.gr.dart';
import '../../../../../widgets/common/custom_loading.dart';
import '../../../../../widgets/common/internet_image.dart';
import '../../../../../widgets/common/shimmer_tag.dart';
import '../watch_video/widgets/no_daily_task.dart';
import 'daily_task_model.dart';
import 'daily_task_provider.dart';

@RoutePage()
class DailyTaskScreen extends HookConsumerWidget {
  const DailyTaskScreen({
    super.key,
    required this.country,
    required this.email,
    required this.userId,
    this.tasks,
  });

  final String userId;
  final String email;
  final String country;
  final List<DailyTaskModel>? tasks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = dailyTaskProvider((
      userId: userId,
      email: email,
      countryCode: country,
      offerType: DailyTaskType.dailyTask,
    ));

    useEffect(() {
      Future.microtask(() async {
        ref.invalidate(provider);
        await ref.read(provider.future).catchError((_) => <DailyTaskModel>[]);
      });
      return null;
    }, [userId]);

    final asyncOffers = ref.watch(provider);

    final selectedFilter = useState<String?>(null);
    final categoriesState = useState<List<String>>([]);

    if (asyncOffers.value != null && asyncOffers.value!.isNotEmpty) {
      final allTypes = {
        for (final o in asyncOffers.value!)
          if (o.offerCategory.trim().isNotEmpty) o.offerCategory.trim(),
      }.toList();
      if (categoriesState.value.length != allTypes.length ||
          !categoriesState.value.every((e) => allTypes.contains(e))) {
        categoriesState.value = allTypes;
      }
    }

    final loadingId = useState<String?>(null);
    final scrollController = useScrollController();
    final topPadding = MediaQuery.of(context).padding.top;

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
            // 1. Home-Matched Golden-Cream Background
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFFFE58F),
                      Color(0xFFFAF6F0),
                      Colors.white,
                    ],
                    stops: [0.0, 0.25, 0.6],
                  ),
                ),
              ),
            ),

            // 2. Main Scrollable Feed
            Positioned.fill(
              child: RefreshIndicator(
                color: const Color(0xFF451010),
                backgroundColor: Colors.white,
                edgeOffset: topPadding + 60.h,
                onRefresh: () async {
                  try {
                    final _ = await ref.refresh(provider.future);
                  } catch (_) {}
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
                              // Minimal Top Header Bar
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
                                    // Left: Beige Back Arrow + Title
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
                                                color: const Color(0xFFFFCC00),
                                                width: 1.2,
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

                                        // Main Title: "Daily Task"
                                        Text(
                                          'Daily Task',
                                          style: GoogleFonts.outfit(
                                            color: const Color(0xFF451010),
                                            fontSize: 19.sp,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.3,
                                          ),
                                        ),
                                      ],
                                    ),

                                    // Right: Dark Maroon & Gold Task History Icon Button
                                    GestureDetector(
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        AutoRouter.of(context).push(
                                          DailyTaskHistoryScreenRoute(
                                            userId: userId,
                                            email: email,
                                            country: country,
                                          ),
                                        );
                                      },
                                      child: Container(
                                        width: 42.w,
                                        height: 42.w,
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            colors: [Color(0xFF631818), Color(0xFF451010)],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                          borderRadius: BorderRadius.circular(14.r),
                                          border: Border.all(
                                            color: const Color(0xFFFFCC00),
                                            width: 1.2,
                                          ),
                                        ),
                                        child: Center(
                                          child: Icon(
                                            Icons.history_rounded,
                                            color: const Color(0xFFFFCC00),
                                            size: 20.sp,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              // Executive Category Filter Chips Row (All, Popular, Sports, Education, etc.)
                              if (categoriesState.value.isNotEmpty)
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
                                          isSelected: selectedFilter.value == null ||
                                              selectedFilter.value == '__all__',
                                          onTap: () {
                                            HapticFeedback.lightImpact();
                                            selectedFilter.value = null;
                                          },
                                        ),
                                        for (final category in categoriesState.value) ...[
                                          SizedBox(width: 8.w),
                                          _FilterChip(
                                            label: category,
                                            isSelected: selectedFilter.value == category,
                                            onTap: () {
                                              HapticFeedback.lightImpact();
                                              selectedFilter.value = category;
                                            },
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),

                              // Task Cards Section
                              Padding(
                                padding: EdgeInsets.symmetric(horizontal: 16.w),
                                child: () {
                                  final asyncOffers = ref.watch(provider);
                                  if (asyncOffers.value != null) {
                                    return _buildTaskListSection(
                                      context,
                                      asyncOffers.value!,
                                      selectedFilter.value,
                                      loadingId,
                                    );
                                  }
                                  return asyncOffers.when(
                                    data: (offers) => _buildTaskListSection(
                                      context,
                                      offers,
                                      selectedFilter.value,
                                      loadingId,
                                    ),
                                    error: (_, __) => SizedBox(
                                      height: 300.h,
                                      child: const NoDailyTask(),
                                    ),
                                    loading: () => const _DailyTaskListShimmer(),
                                  );
                                }(),
                              ),

                              SizedBox(
                                height: MediaQuery.of(context).padding.bottom + 30.h,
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
          ],
        ),
      ),
    );
  }

  Widget _buildTaskListSection(
    BuildContext context,
    List<DailyTaskModel> offers,
    String? selectedFilter,
    ValueNotifier<String?> loadingId,
  ) {
    if (offers.isEmpty) {
      return SizedBox(
        height: 300.h,
        child: const NoDailyTask(),
      );
    }

    // Filter by Category
    final categoryFiltered = (selectedFilter == null || selectedFilter == '__all__'
        ? offers
        : offers.where((o) => o.offerCategory == selectedFilter).toList())
      ..sort((a, b) {
        if (a.priority != null && b.priority != null) {
          final pComp = a.priority!.compareTo(b.priority!);
          if (pComp != 0) return pComp;
          return b.coins.compareTo(a.coins);
        }
        if (a.priority != null) return -1;
        if (b.priority != null) return 1;
        return b.timestamp.compareTo(a.timestamp);
      });

    if (categoryFiltered.isEmpty) {
      return SizedBox(
        height: 250.h,
        child: Center(
          child: Text(
            'No tasks found for this category',
            style: GoogleFonts.outfit(
              color: const Color(0xFF64748B),
              fontSize: 13.5.sp,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      itemCount: categoryFiltered.length,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemBuilder: (context, index) {
        final item = categoryFiltered[index];
        final heroTag = 'task_card_list_${item.offerId}_$index';
        return _DailyTaskCardWidget(
          item: item,
          index: index,
          heroTag: heroTag,
          isLoading: loadingId.value == item.offerId,
          onTap: () {
            _navigateToTaskDetails(
              context,
              item,
              heroTag: heroTag,
            );
          },
        );
      },
    );
  }

  void _navigateToTaskDetails(
    BuildContext context,
    DailyTaskModel item, {
    String? heroTag,
  }) {
    AutoRouter.of(context).push(
      DailyTaskDetailsScreenRoute(
        item: item,
        cardColor: item.color,
        userId: userId,
        email: email,
        country: country,
        heroTag: heroTag,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// EXECUTIVE CATEGORY FILTER CHIP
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
          color: isSelected
              ? const Color(0xFF451010)
              : Colors.white,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(
            color: isSelected
                ? const Color(0xFFFFCC00)
                : const Color(0xFFEADFD5),
            width: 1.2,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: GoogleFonts.outfit(
            color: isSelected ? Colors.white : const Color(0xFF451010),
            fontSize: 12.5.sp,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// EXECUTIVE WHITE DAILY TASK CARD (Exact 1-to-1 Screenshot Mockup Layout)
// ---------------------------------------------------------------------------
class _DailyTaskCardWidget extends StatefulWidget {
  final DailyTaskModel item;
  final int index;
  final String heroTag;
  final bool isLoading;
  final VoidCallback onTap;

  const _DailyTaskCardWidget({
    required this.item,
    required this.index,
    required this.heroTag,
    required this.isLoading,
    required this.onTap,
  });

  @override
  State<_DailyTaskCardWidget> createState() => _DailyTaskCardWidgetState();
}

class _DailyTaskCardWidgetState extends State<_DailyTaskCardWidget> {
  bool _isPressed = false;

  Widget _buildNewShimmerTag() {
    final badgeRadius = BorderRadius.only(
      topRight: Radius.circular(21.r),
      bottomLeft: Radius.circular(12.r),
    );

    return ClipRRect(
      borderRadius: badgeRadius,
      child: ShimmerTag(
        type: ShimmerType.shining,
        duration: const Duration(milliseconds: 1400),
        blendMode: BlendMode.srcATop,
        baseColor: Colors.transparent,
        highlightColor: Colors.white.withValues(alpha: 0.35),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 3.5.h),
          color: const Color(0xFFFFCC00),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                color: const Color(0xFF451010),
                size: 10.sp,
              ),
              SizedBox(width: 3.w),
              Text(
                'New',
                style: GoogleFonts.outfit(
                  color: const Color(0xFF451010),
                  fontSize: 9.5.sp,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final isFirstPriority = item.priority == 1;
    final totalEventCoins = (item.hasEvents && item.events.isNotEmpty)
        ? item.events.fold<int>(0, (sum, e) => sum + e.coins)
        : 0;
    final displayCoins = totalEventCoins > 0 ? totalEventCoins : item.coins;
    final subtitle = item.cleanSubtitle;

    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        if (!widget.isLoading) {
          HapticFeedback.lightImpact();
          widget.onTap();
        }
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedScale(
        scale: _isPressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: Container(
          margin: EdgeInsets.only(bottom: 12.h),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF631818), Color(0xFF451010)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22.r),
            border: Border.all(
              color: const Color(0xFFFFCC00).withValues(alpha: 0.55),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF451010).withValues(alpha: 0.16),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(21.r),
            child: Stack(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    13.w,
                    isFirstPriority ? 16.h : 13.h,
                    13.w,
                    13.h,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Left: Crisp White-Framed App Icon
                      Container(
                        width: 56.w,
                        height: 56.w,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18.r),
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF262426)
                                  .withValues(alpha: 0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16.r),
                          child: InternetImage(
                            url: item.imagePath.isNotEmpty
                                ? item.imagePath
                                : item.bannerPath,
                            width: 56.w,
                            height: 56.w,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      SizedBox(width: 13.w),

                      // Center: Clean Editorial Title, Subtitle & Meta
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              item.offerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                color: Colors.white,
                                fontSize: 15.5.sp,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.25,
                              ),
                            ),
                            SizedBox(height: 2.h),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                color: Colors.white.withValues(alpha: 0.78),
                                fontSize: 11.5.sp,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            if (item.rating.trim().isNotEmpty ||
                                item.downloads.trim().isNotEmpty ||
                                item.offerCategory.trim().isNotEmpty) ...[
                              SizedBox(height: 5.h),
                              Row(
                                children: [
                                  if (item.rating.trim().isNotEmpty) ...[
                                    Icon(
                                      Icons.star_rounded,
                                      color: const Color(0xFFFFCC00),
                                      size: 13.sp,
                                    ),
                                    SizedBox(width: 2.w),
                                    Text(
                                      item.rating.trim(),
                                      style: GoogleFonts.outfit(
                                        color: Colors.white,
                                        fontSize: 10.5.sp,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (item.downloads.trim().isNotEmpty)
                                      Padding(
                                        padding: EdgeInsets.symmetric(
                                            horizontal: 5.w),
                                        child: Text(
                                          '•',
                                          style: GoogleFonts.outfit(
                                            color: Colors.white.withValues(alpha: 0.55),
                                            fontSize: 10.sp,
                                          ),
                                        ),
                                      ),
                                  ],
                                  if (item.downloads.trim().isNotEmpty)
                                    Flexible(
                                      child: Text(
                                        item.downloads.trim(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.outfit(
                                          color: Colors.white.withValues(alpha: 0.78),
                                          fontSize: 10.5.sp,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      SizedBox(width: 10.w),

                      // Right: Sleek High-Contrast Dark Charcoal Coin Pill
                      widget.isLoading
                          ? SizedBox(
                              width: 72.w,
                              height: 38.h,
                              child: const Center(
                                child: GlowLightingSpinner(size: 16),
                              ),
                            )
                          : Container(
                              height: 38.h,
                              padding: EdgeInsets.symmetric(horizontal: 12.w),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFFFD54F), Color(0xFFFFCC00)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(19.r),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.16),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Image.asset(
                                    'assets/icons/money.png',
                                    width: 17.sp,
                                    height: 17.sp,
                                    fit: BoxFit.contain,
                                  ),
                                  SizedBox(width: 5.w),
                                  Text(
                                    displayCoins.formatCoins(),
                                    style: GoogleFonts.outfit(
                                      color: const Color(0xFF451010),
                                      fontSize: 13.sp,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ],
                  ),
                ),
                if (isFirstPriority)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: _buildNewShimmerTag(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// SHIMMER SKELETON FOR DAILY TASK LIST
// ---------------------------------------------------------------------------
class _DailyTaskListShimmer extends StatelessWidget {
  const _DailyTaskListShimmer();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: 6,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemBuilder: (context, index) {
        return ShimmerTag(
          child: Container(
            margin: EdgeInsets.only(bottom: 12.h),
            height: 88.h,
            decoration: BoxDecoration(
              color: const Color(0xFFFAF6F0),
              borderRadius: BorderRadius.circular(20.r),
              border: Border.all(
                color: const Color(0xFFEDE6DA),
                width: 1,
              ),
            ),
          ),
        );
      },
    );
  }
}
