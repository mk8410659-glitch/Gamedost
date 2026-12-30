import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../utils/routes/routes_import.gr.dart';
import '../../../../../widgets/common/custom_toast.dart';
import '../../../../b_splash_stage/splash_service.dart';
import '../offerwall/model/offerwall_data_model.dart';
import '../offerwall/provider/offerwall_manager.dart';
import '../offerwall/provider/offerwall_provider.dart';
import '../../../../../services/trackmyuser_service.dart';

class OfferPartnersSection extends HookConsumerWidget {
  const OfferPartnersSection({
    super.key,
    required this.userId,
    required this.email,
    required this.country,
  });

  final String userId;
  final String email;
  final String country;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appDataAsync = ref.watch(SplashService.appDataProvider);
    final bool isOfferwallHidden = SplashService.isScreenHidden('offerwall');
    final bool isSurveyHidden = SplashService.isScreenHidden('survey');

    final surveyOffers = useMemoized<List<OfferwallProvider>>(
      () {
        final list = List<OfferwallProvider>.from(
          OfferwallManager.getOffersByCategory(
            category: OfferwallCategory.survey,
          ),
        );
        return list;
      },
      [appDataAsync],
    );

    final taskOffers = useMemoized<List<OfferwallProvider>>(
      () {
        final list = List<OfferwallProvider>.from(
          OfferwallManager.getOffersByCategory(
            category: OfferwallCategory.task,
          ),
        );
        return list;
      },
      [appDataAsync],
    );

    final bool hasEnabledOfferwalls = taskOffers.any((e) => e.enabled);
    final bool hasEnabledSurveys = surveyOffers.any((e) => e.enabled);

    final bool isOfferwallActive = !isOfferwallHidden && hasEnabledOfferwalls;
    final bool isSurveyActive = !isSurveyHidden && hasEnabledSurveys;

    if (!isOfferwallActive && !isSurveyActive) {
      return const SizedBox.shrink();
    }

    final selectedFilterIndex = useState<int>(!isOfferwallActive && isSurveyActive ? 1 : 0); // 0: Offerwalls, 1: Surveys
    final currentPageIndex = useState<int>(0);

    // Keep filter selection synchronized with active states
    useEffect(() {
      if (selectedFilterIndex.value == 1 && !isSurveyActive) {
        selectedFilterIndex.value = 0;
        currentPageIndex.value = 0;
      } else if (selectedFilterIndex.value == 0 && !isOfferwallActive) {
        selectedFilterIndex.value = 1;
        currentPageIndex.value = 0;
      }
      return null;
    }, [isOfferwallActive, isSurveyActive]);
    
    // Filter displayed list based on selected category tab (0: Offerwalls, 1: Surveys)
    // Limits to TOP 5 cards: enabled items first
    final List<_QuickOfferItem> displayedOffers = useMemoized<List<_QuickOfferItem>>(() {
      final List<_QuickOfferItem> items = [];

      if (selectedFilterIndex.value == 0 && isOfferwallActive) {
        for (final offer in taskOffers) {
          if (offer.enabled) {
            items.add(_QuickOfferItem(
              offer: offer,
              categoryLabel: 'OFFERWALL',
            ));
          }
        }
      } else if (selectedFilterIndex.value == 1 && isSurveyActive) {
        for (final offer in surveyOffers) {
          if (offer.enabled) {
            items.add(_QuickOfferItem(
              offer: offer,
              categoryLabel: 'SURVEY',
            ));
          }
        }
      }

      return items.take(5).toList();
    }, [taskOffers, surveyOffers, isOfferwallActive, isSurveyActive, selectedFilterIndex.value]);

    if (displayedOffers.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Header Row: Maroon Gradient "Offer Partners" Banner + "View More" Pill Button
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 14.w),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  padding: EdgeInsets.fromLTRB(10.w, 8.h, 12.w, 8.h),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF631818), Color(0xFF451010)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(20.r),
                    border: Border.all(
                      color: const Color(0xFFFFCC00).withValues(alpha: 0.45),
                      width: 1.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF451010).withValues(alpha: 0.18),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38.w,
                        height: 38.w,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFFFFCC00).withValues(alpha: 0.24),
                              const Color(0xFFFF9800).withValues(alpha: 0.12),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12.r),
                          border: Border.all(
                            color: const Color(0xFFFFCC00).withValues(alpha: 0.45),
                            width: 1.0,
                          ),
                        ),
                        padding: EdgeInsets.all(6.w),
                        alignment: Alignment.center,
                        child: const CustomPaint(
                          size: Size.square(26),
                          painter: _OfferGiftBoxPainter(),
                        ),
                      ),
                      SizedBox(width: 9.w),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RichText(
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              text: TextSpan(
                                children: [
                                  TextSpan(
                                    text: 'Offer ',
                                    style: GoogleFonts.outfit(
                                      color: Colors.white,
                                      fontSize: 15.5.sp,
                                      fontWeight: FontWeight.w800,
                                      height: 1.1,
                                    ),
                                  ),
                                  TextSpan(
                                    text: 'Partners',
                                    style: GoogleFonts.outfit(
                                      color: const Color(0xFFFFCC00),
                                      fontSize: 15.5.sp,
                                      fontWeight: FontWeight.w800,
                                      height: 1.1,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: 1.5.h),
                            Text(
                              'Complete offers & earn coins',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 9.5.sp,
                                fontWeight: FontWeight.w400,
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

              // Right Section: Context-Aware "View More" Pill Button
              _PopScaleButton(
                scaleDown: 0.94,
                onTap: () async {
                  HapticFeedback.lightImpact();
                  if (selectedFilterIndex.value == 0 && isOfferwallActive) {
                    await AutoRouter.of(context).push(
                      OfferwallScreenRoute(
                        userId: userId,
                        offerwallList: taskOffers,
                        title: 'task-partner',
                        email: email,
                      ),
                    );
                  } else if (selectedFilterIndex.value == 1 && isSurveyActive) {
                    await AutoRouter.of(context).push(
                      OfferwallScreenRoute(
                        userId: userId,
                        offerwallList: surveyOffers,
                        title: 'survey-partner',
                        email: email,
                      ),
                    );
                  } else if (isOfferwallActive) {
                    await AutoRouter.of(context).push(
                      OfferwallScreenRoute(
                        userId: userId,
                        offerwallList: taskOffers,
                        title: 'task-partner',
                        email: email,
                      ),
                    );
                  } else if (isSurveyActive) {
                    await AutoRouter.of(context).push(
                      OfferwallScreenRoute(
                        userId: userId,
                        offerwallList: surveyOffers,
                        title: 'survey-partner',
                        email: email,
                      ),
                    );
                  }
                },
                child: Container(
                  padding: EdgeInsets.fromLTRB(12.w, 7.h, 7.w, 7.h),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF6F0),
                    borderRadius: BorderRadius.circular(24.r),
                    border: Border.all(
                      color: const Color(0xFF451010).withValues(alpha: 0.22),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF451010).withValues(alpha: 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'View More',
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF451010),
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(width: 5.w),
                      Container(
                        width: 20.w,
                        height: 20.w,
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

        SizedBox(height: 12.h),

        // 2. Category Switcher Pill Tabs (Offerwalls, Surveys)
        if (isOfferwallActive && isSurveyActive) ...[
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 14.w),
            child: Container(
              padding: EdgeInsets.all(3.w),
              decoration: BoxDecoration(
                color: const Color(0xFFFAF6F0),
                borderRadius: BorderRadius.circular(26.r),
                border: Border.all(
                  color: const Color(0xFFEDE6DA),
                  width: 1.0,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildFilterChip(
                      label: 'Offerwalls',
                      icon: Icons.grid_view_rounded,
                      isSelected: selectedFilterIndex.value == 0,
                      onTap: () {
                        selectedFilterIndex.value = 0;
                        currentPageIndex.value = 0;
                      },
                    ),
                  ),
                  SizedBox(width: 4.w),
                  Expanded(
                    child: _buildFilterChip(
                      label: 'Surveys',
                      icon: Icons.assignment_turned_in_rounded,
                      isSelected: selectedFilterIndex.value == 1,
                      onTap: () {
                        selectedFilterIndex.value = 1;
                        currentPageIndex.value = 0;
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 14.h),
        ],

        // 3. Wide Horizontal Partner Card(s) (matching 16:9 screenshot layout)
        if (displayedOffers.isNotEmpty) ...[
          SizedBox(
            height: 168.h,
            child: PageView.builder(
              controller: PageController(
                viewportFraction: displayedOffers.length > 1 ? 0.92 : 1.0,
              ),
              itemCount: displayedOffers.length,
              onPageChanged: (idx) => currentPageIndex.value = idx,
              itemBuilder: (context, index) {
                final item = displayedOffers[index];
                return Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: displayedOffers.length > 1 ? 5.w : 14.w,
                  ),
                  child: _buildOfferPartnerWideCard(
                    context: context,
                    item: item,
                    userId: userId,
                    email: email,
                  ),
                );
              },
            ),
          ),
          if (displayedOffers.length > 1) ...[
            SizedBox(height: 8.h),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(displayedOffers.length, (idx) {
                final active = idx == currentPageIndex.value;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: EdgeInsets.symmetric(horizontal: 2.5.w),
                  height: 4.5.h,
                  width: active ? 16.w : 5.w,
                  decoration: BoxDecoration(
                    color: active
                        ? const Color(0xFF451010)
                        : const Color(0xFFD6CFC4),
                    borderRadius: BorderRadius.circular(4.r),
                  ),
                );
              }),
            ),
          ],
        ] else
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
            child: Container(
              padding: EdgeInsets.all(16.w),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16.r),
              ),
              child: Center(
                child: Text(
                  'No offers available right now.',
                  style: GoogleFonts.poppins(
                    color: const Color(0xFF64748B),
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  // Filter Chip Widget
  Widget _buildFilterChip({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return _PopScaleButton(
      scaleDown: 0.96,
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        width: double.infinity,
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 9.h),
        decoration: BoxDecoration(
          gradient: isSelected
              ? const LinearGradient(
                  colors: [Color(0xFF631818), Color(0xFF451010)],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                )
              : null,
          color: isSelected ? null : Colors.transparent,
          borderRadius: BorderRadius.circular(22.r),
          border: isSelected
              ? Border.all(
                  color: const Color(0xFFFFCC00),
                  width: 1.6,
                )
              : null,
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF451010).withValues(alpha: 0.16),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: isSelected ? Colors.white : const Color(0xFF451010),
              size: 15.sp,
            ),
            SizedBox(width: 6.w),
            Text(
              label,
              style: GoogleFonts.outfit(
                color: isSelected ? Colors.white : const Color(0xFF451010),
                fontSize: 12.5.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Wide Horizontal Partner Card (matching screenshot layout in Home Maroon/Gold theme)
  Widget _buildOfferPartnerWideCard({
    required BuildContext context,
    required _QuickOfferItem item,
    required String userId,
    required String email,
  }) {
    final offer = item.offer;

    return _PopScaleButton(
      scaleDown: 0.97,
      onTap: () async {
        HapticFeedback.lightImpact();
        if (offer.enabled) {
          TrackMyUserService.triggerDynamicEvent(
            screen: 'offerwall',
            action: 'offerwall_open',
          );
          await offer.show(
            context: context,
            userId: userId,
            email: email,
          );
        } else {
          CustomToast.showToast(context, msg: 'Locked');
        }
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24.r),
          border: Border.all(
            color: const Color(0xFF451010).withValues(alpha: 0.14),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF451010).withValues(alpha: 0.12),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24.r),
          child: Container(
            color: const Color(0xFF451010),
            child: Stack(
              children: [
                // Right Side: 3D Clipboard & Coins Artwork
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: 164.w,
                  child: Image.asset(
                    'assets/icons/offer_partner_clipboard.jpg',
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                  ),
                ),

                // Left Side: Diagonal/Curved Warm Cream Panel
                Positioned.fill(
                  child: CustomPaint(
                    painter: const _OfferPartnerCardSplitPainter(),
                  ),
                ),

                // Left Content: Logo + Title/Subtitle + Golden Reward Button
                Positioned(
                  left: 12.w,
                  top: 12.h,
                  bottom: 12.h,
                  right: 126.w,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Top Row: Partner Logo + Name & Subtitle
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 58.w,
                            height: 58.w,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Hero(
                                  tag: 'partner_graphic_${offer.name}_${item.categoryLabel}',
                                  child: Container(
                                    width: 52.w,
                                    height: 52.w,
                                    padding: EdgeInsets.all(7.w),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(15.r),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF451010)
                                              .withValues(alpha: 0.14),
                                          blurRadius: 8,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Image.asset(
                                      offer.logoImage,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => Icon(
                                        Icons.grid_view_rounded,
                                        color: const Color(0xFF451010),
                                        size: 24.w,
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: Image.asset(
                                    'assets/icons/money.png',
                                    width: 21.w,
                                    height: 21.w,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: 8.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  offer.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.outfit(
                                    color: const Color(0xFF451010),
                                    fontSize: 18.sp,
                                    fontWeight: FontWeight.w800,
                                    height: 1.05,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                SizedBox(height: 3.h),
                                Text(
                                  'Complete offers & earn rewards',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.outfit(
                                    color: const Color(0xFF5B5964),
                                    fontSize: 10.sp,
                                    fontWeight: FontWeight.w500,
                                    height: 1.15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      // Bottom: Large Golden Yellow Reward Pill Button
                      Container(
                        padding: EdgeInsets.fromLTRB(6.w, 5.h, 6.w, 5.h),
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
                                  .withValues(alpha: 0.16),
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
                              width: 24.w,
                              height: 24.w,
                              fit: BoxFit.contain,
                            ),
                            SizedBox(width: 6.w),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Get upto',
                                  style: GoogleFonts.outfit(
                                    color: const Color(0xFF451010),
                                    fontSize: 9.sp,
                                    fontWeight: FontWeight.w600,
                                    height: 1.0,
                                  ),
                                ),
                                Text(
                                  '500 coins',
                                  style: GoogleFonts.outfit(
                                    color: const Color(0xFF451010),
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.w800,
                                    height: 1.08,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(width: 10.w),
                            Container(
                              width: 24.w,
                              height: 24.w,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                color: Color(0xFF451010),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                offer.enabled
                                    ? Icons.chevron_right_rounded
                                    : Icons.lock_rounded,
                                color: Colors.white,
                                size: offer.enabled ? 16.sp : 12.sp,
                              ),
                            ),
                          ],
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

class _OfferPartnerCardSplitPainter extends CustomPainter {
  const _OfferPartnerCardSplitPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    final Path path = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.65, 0)
      ..quadraticBezierTo(w * 0.63, h * 0.55, w * 0.44, h)
      ..lineTo(0, h)
      ..close();

    final Paint paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFFFFFFF),
          Color(0xFFFAF6F0),
          Color(0xFFFFF4D6),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w * 0.66, h));

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// Unique Color Palette for Each Card
class _CardThemePalette {
  final Color outerGlowColor;
  final Color innerDomeColor;
  final Color logoBadgeBg;
  final Color accentArrowColor;

  const _CardThemePalette({
    required this.outerGlowColor,
    required this.innerDomeColor,
    required this.logoBadgeBg,
    required this.accentArrowColor,
  });
}

final List<_CardThemePalette> _themePalettes = const [
  // 1. Soft Mint Green (matching screenshot #1)
  _CardThemePalette(
    outerGlowColor: Color(0xFFE2F6EC),
    innerDomeColor: Color(0xFFC7EBD9),
    logoBadgeBg: Color(0xFFFFFFFF),
    accentArrowColor: Color(0xFF10B981),
  ),
  // 2. Soft Periwinkle Blue (matching screenshot #2)
  _CardThemePalette(
    outerGlowColor: Color(0xFFE3ECFF),
    innerDomeColor: Color(0xFFCDDDFB),
    logoBadgeBg: Color(0xFFFFFFFF),
    accentArrowColor: Color(0xFF6F8BFF),
  ),
  // 3. Soft Lavender Purple (matching screenshot #3)
  _CardThemePalette(
    outerGlowColor: Color(0xFFEAE6FF),
    innerDomeColor: Color(0xFFD7D0FA),
    logoBadgeBg: Color(0xFFFFFFFF),
    accentArrowColor: Color(0xFF7C5CFA),
  ),
  // 4. Soft Blush Pink (matching screenshot #4)
  _CardThemePalette(
    outerGlowColor: Color(0xFFFCE5E8),
    innerDomeColor: Color(0xFFF6CED5),
    logoBadgeBg: Color(0xFFFFFFFF),
    accentArrowColor: Color(0xFFE11D48),
  ),
  // 5. Soft Cream Amber (matching screenshot #6)
  _CardThemePalette(
    outerGlowColor: Color(0xFFFFF7DF),
    innerDomeColor: Color(0xFFF8E8BA),
    logoBadgeBg: Color(0xFFFFFFFF),
    accentArrowColor: Color(0xFFF5B700),
  ),
  // 6. Soft Sky Cyan
  _CardThemePalette(
    outerGlowColor: Color(0xFFE0F2FE),
    innerDomeColor: Color(0xFFC5E6FC),
    logoBadgeBg: Color(0xFFFFFFFF),
    accentArrowColor: Color(0xFF0284C7),
  ),
];

// Data Helper Holder
class _QuickOfferItem {
  final OfferwallProvider offer;
  final String categoryLabel;

  _QuickOfferItem({
    required this.offer,
    required this.categoryLabel,
  });
}

// Reusable Pop Scale Button with Tactile Haptic Press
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

class _OfferGiftBoxPainter extends CustomPainter {
  const _OfferGiftBoxPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Box Base (Glossy Crimson-Red / Coral 3D Box)
    final boxRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.14, h * 0.42, w * 0.72, h * 0.48),
      Radius.circular(w * 0.10),
    );
    final boxPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFFF5252), Color(0xFFD50000), Color(0xFF8E0000)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(boxRect.outerRect);
    canvas.drawRRect(boxRect, boxPaint);

    // Subtle bottom shadow on box
    final boxShadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.14, h * 0.42, w * 0.72, h * 0.10),
        Radius.circular(w * 0.04),
      ),
      boxShadow,
    );

    // 2. Vertical Golden Ribbon on Box
    final vRibbon = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.43, h * 0.42, w * 0.14, h * 0.48),
      Radius.circular(w * 0.02),
    );
    final goldRibbonPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFFFF176), Color(0xFFFFD54F), Color(0xFFFFA000)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(vRibbon.outerRect);
    canvas.drawRRect(vRibbon, goldRibbonPaint);

    // 3. Box Lid (Slightly wider & glossy)
    final lidRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.08, h * 0.28, w * 0.84, h * 0.18),
      Radius.circular(w * 0.08),
    );
    final lidPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFFF6E6E), Color(0xFFE53935), Color(0xFFB71C1C)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(lidRect.outerRect);
    canvas.drawRRect(lidRect, lidPaint);

    // Lid top specular highlight
    final lidHighlight = Paint()
      ..color = Colors.white.withValues(alpha: 0.30)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.12, h * 0.30, w * 0.76, h * 0.04),
        Radius.circular(w * 0.03),
      ),
      lidHighlight,
    );

    // 4. Vertical Golden Ribbon on Lid
    final lidRibbon = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.43, h * 0.28, w * 0.14, h * 0.18),
      Radius.circular(w * 0.02),
    );
    canvas.drawRRect(lidRibbon, goldRibbonPaint);

    // 5. 3D Golden Bow Loops on Top
    final bowPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFFFF59D), Color(0xFFFFCA28), Color(0xFFFF8F00)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Rect.fromLTWH(w * 0.20, h * 0.06, w * 0.60, h * 0.26));

    final leftLoop = Path()
      ..moveTo(w * 0.50, h * 0.28)
      ..cubicTo(w * 0.26, h * 0.28, w * 0.18, h * 0.08, w * 0.36, h * 0.10)
      ..cubicTo(w * 0.45, h * 0.11, w * 0.49, h * 0.20, w * 0.50, h * 0.28)
      ..close();
    canvas.drawPath(leftLoop, bowPaint);

    final rightLoop = Path()
      ..moveTo(w * 0.50, h * 0.28)
      ..cubicTo(w * 0.74, h * 0.28, w * 0.82, h * 0.08, w * 0.64, h * 0.10)
      ..cubicTo(w * 0.55, h * 0.11, w * 0.51, h * 0.20, w * 0.50, h * 0.28)
      ..close();
    canvas.drawPath(rightLoop, bowPaint);

    // Bow Center Knot
    final knotPaint = Paint()..color = const Color(0xFFFFB300);
    canvas.drawCircle(Offset(w * 0.50, h * 0.25), w * 0.065, knotPaint);
    canvas.drawCircle(
      Offset(w * 0.49, h * 0.24),
      w * 0.03,
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );

    // 6. Sparkle Star (Top-Right)
    final sparklePaint = Paint()..color = const Color(0xFFFFF59D);
    final sx = w * 0.86;
    final sy = h * 0.14;
    final sr = w * 0.075;
    final sparkle = Path()
      ..moveTo(sx, sy - sr)
      ..lineTo(sx + sr * 0.28, sy - sr * 0.28)
      ..lineTo(sx + sr, sy)
      ..lineTo(sx + sr * 0.28, sy + sr * 0.28)
      ..lineTo(sx, sy + sr)
      ..lineTo(sx - sr * 0.28, sy + sr * 0.28)
      ..lineTo(sx - sr, sy)
      ..lineTo(sx - sr * 0.28, sy - sr * 0.28)
      ..close();
    canvas.drawPath(sparkle, sparklePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
