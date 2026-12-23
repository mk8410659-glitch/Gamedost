import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../../../widgets/common/shimmer_tag.dart';

const Color _warmBase = Color(0xFFF1EAE0);
const Color _warmHighlight = Color(0xFFFAF6F0);
const Color _warmCardBg = Color(0xFFFAF6F0);
const Color _warmBorder = Color(0xFFEDE6DA);

const Color _butterBg = Color(0xFFFFF6D6);
const Color _butterBase = Color(0xFFF2E5B5);
const Color _butterHighlight = Color(0xFFFFFBEB);

const Color _lavenderBg = Color(0xFFE5DDFC);
const Color _lavenderBase = Color(0xFFD3C7F7);
const Color _lavenderHighlight = Color(0xFFF2EEFE);

const Color _blushBg = Color(0xFFFCE2E7);
const Color _blushBase = Color(0xFFF5C6D0);
const Color _blushHighlight = Color(0xFFFFF1F4);

class HomeScreenShimmer extends StatelessWidget {
  const HomeScreenShimmer({super.key});

  Widget _box({
    required double width,
    required double height,
    double borderRadius = 12.0,
    Color? baseColor,
    Color? highlightColor,
  }) {
    return ShimmerTag(
      type: ShimmerType.pulse,
      baseColor: baseColor ?? _warmBase,
      highlightColor: highlightColor ?? _warmHighlight,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: baseColor ?? _warmBase,
          borderRadius: BorderRadius.circular(borderRadius.r),
        ),
      ),
    );
  }

  Widget _circle({
    required double size,
    Color? baseColor,
    Color? highlightColor,
  }) {
    return ShimmerTag(
      type: ShimmerType.pulse,
      baseColor: baseColor ?? _warmBase,
      highlightColor: highlightColor ?? _warmHighlight,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: baseColor ?? _warmBase,
          shape: BoxShape.circle,
        ),
      ),
    );
  }

  Widget _sectionHeader(double titleWidth) {
    return Row(
      children: [
        _box(width: 16.w, height: 16.w, borderRadius: 4, baseColor: _butterBase, highlightColor: _butterHighlight),
        SizedBox(width: 8.w),
        _box(width: titleWidth, height: 16.h, borderRadius: 6),
      ],
    );
  }

  // 1. Pinned Top Header (_HomeTopHeaderCard)
  Widget _buildPinnedHeader() {
    return Container(
      width: double.infinity,
      color: Colors.white,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 10.h),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Row(
                  children: [
                    _box(width: 46.w, height: 46.w, borderRadius: 16),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _box(width: 96.w, height: 15.h, borderRadius: 6),
                          SizedBox(height: 6.h),
                          _box(width: 118.w, height: 10.h, borderRadius: 5),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 8.w),
              _box(width: 92.w, height: 46.w, borderRadius: 24),
              SizedBox(width: 8.w),
              _circle(size: 46.w),
            ],
          ),
        ),
      ),
    );
  }

  // 2. Home Banner Slider (_HomeBannerSlider: 140.h, 26.r with peeking side banners)
  Widget _buildBannerSlider() {
    return SizedBox(
      height: 140.h,
      child: Row(
        children: [
          // Left peeking edge
          Container(
            width: 10.w,
            height: 140.h,
            decoration: BoxDecoration(
              color: _warmBase,
              borderRadius: BorderRadius.only(
                topRight: Radius.circular(20.r),
                bottomRight: Radius.circular(20.r),
              ),
            ),
          ),
          SizedBox(width: 10.w),
          // Main centered banner
          Expanded(
            child: _box(
              width: double.infinity,
              height: 140.h,
              borderRadius: 26,
            ),
          ),
          SizedBox(width: 10.w),
          // Right peeking edge
          Container(
            width: 10.w,
            height: 140.h,
            decoration: BoxDecoration(
              color: _warmBase,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(20.r),
                bottomLeft: Radius.circular(20.r),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 3. Daily Task Section (Exact 2-column tall cards + 3 dots below)
  Widget _buildDailyTaskSection() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _circle(size: 20.w, baseColor: _butterBase, highlightColor: _butterHighlight),
              SizedBox(width: 8.w),
              _box(width: 102.w, height: 18.h, borderRadius: 6),
            ],
          ),
          SizedBox(height: 12.h),
          Row(
            children: [
              for (int i = 0; i < 2; i++) ...[
                if (i > 0) SizedBox(width: 12.w),
                Expanded(
                  child: Container(
                    height: 196.h,
                    padding: EdgeInsets.fromLTRB(12.w, 16.h, 12.w, 12.h),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEBE4D8),
                      borderRadius: BorderRadius.circular(24.r),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _box(width: 82.w, height: 16.h, borderRadius: 6, baseColor: const Color(0xFFDDD4C5)),
                        SizedBox(height: 6.h),
                        _box(width: 96.w, height: 10.h, borderRadius: 5, baseColor: const Color(0xFFDDD4C5)),
                        SizedBox(height: 14.h),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _box(width: 44.w, height: 9.h, borderRadius: 4, baseColor: const Color(0xFFDDD4C5)),
                                SizedBox(height: 4.h),
                                _box(width: 56.w, height: 22.h, borderRadius: 11, baseColor: Colors.white),
                              ],
                            ),
                            _circle(size: 32.w, baseColor: const Color(0xFFDDD4C5)),
                          ],
                        ),
                        const Spacer(),
                        _box(width: 82.w, height: 74.h, borderRadius: 18, baseColor: const Color(0xFFDDD4C5)),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: 12.h),
          // 3 Centered Pagination Dots
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _circle(size: 6.w),
              SizedBox(width: 5.w),
              _circle(size: 6.w),
              SizedBox(width: 5.w),
              _box(width: 16.w, height: 6.h, borderRadius: 3, baseColor: const Color(0xFFDDD4C5)),
            ],
          ),
        ],
      ),
    );
  }

  // 4. Wide Pastel Stacked Banner (Arrow Wave & Super Offer inside TopRecommendedTaskWidget)
  Widget _buildWideBanner({
    required Color bg,
    required Color base,
    required Color highlight,
    double height = 118,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      child: Container(
        height: height.h,
        width: double.infinity,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(24.r),
        ),
        padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 14.h),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _box(width: 72.w, height: 12.h, borderRadius: 6, baseColor: base, highlightColor: highlight),
                  SizedBox(height: 8.h),
                  _box(width: 132.w, height: 18.h, borderRadius: 6, baseColor: base, highlightColor: highlight),
                  SizedBox(height: 10.h),
                  _box(width: 88.w, height: 28.h, borderRadius: 14, baseColor: base, highlightColor: highlight),
                ],
              ),
            ),
            SizedBox(width: 12.w),
            _box(width: 82.w, height: 82.w, borderRadius: 20, baseColor: base, highlightColor: highlight),
          ],
        ),
      ),
    );
  }

  // 5. Daily Challenge Hero Card (_PlayGamesHeroBanner: 158.h, butter-yellow)
  Widget _buildDailyChallengeHero() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      child: Container(
        width: double.infinity,
        height: 154.h,
        decoration: BoxDecoration(
          color: _butterBg,
          borderRadius: BorderRadius.circular(26.r),
        ),
        padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 16.h),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _box(width: 82.w, height: 12.h, borderRadius: 5, baseColor: _butterBase, highlightColor: _butterHighlight),
                  SizedBox(height: 8.h),
                  _box(width: 138.w, height: 22.h, borderRadius: 6, baseColor: _butterBase, highlightColor: _butterHighlight),
                  SizedBox(height: 8.h),
                  _box(width: 112.w, height: 11.h, borderRadius: 5, baseColor: _butterBase, highlightColor: _butterHighlight),
                  SizedBox(height: 14.h),
                  _box(width: 96.w, height: 32.h, borderRadius: 16, baseColor: _butterBase, highlightColor: _butterHighlight),
                ],
              ),
            ),
            SizedBox(width: 10.w),
            _box(width: 106.w, height: 106.w, borderRadius: 24, baseColor: _butterBase, highlightColor: _butterHighlight),
          ],
        ),
      ),
    );
  }

  // 6. Quick Shortcuts Row (_HomeQuickShortcutGrid: 6 horizontal items)
  Widget _buildQuickShortcuts() {
    return SizedBox(
      height: 82.h,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        itemCount: 6,
        separatorBuilder: (_, __) => SizedBox(width: 10.w),
        itemBuilder: (_, __) {
          return Container(
            width: 66.w,
            padding: EdgeInsets.symmetric(vertical: 10.h, horizontal: 4.w),
            decoration: BoxDecoration(
              color: _warmCardBg,
              borderRadius: BorderRadius.circular(18.r),
              border: Border.all(color: _warmBorder, width: 1),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _circle(size: 32.w),
                SizedBox(height: 8.h),
                _box(width: 44.w, height: 9.h, borderRadius: 4),
              ],
            ),
          );
        },
      ),
    );
  }

  // 7. Battle Arena Wide Banner
  Widget _buildBattleArenaCard() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: Container(
        height: 112.h,
        width: double.infinity,
        decoration: BoxDecoration(
          color: _warmCardBg,
          borderRadius: BorderRadius.circular(24.r),
          border: Border.all(color: _warmBorder, width: 1),
        ),
        padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 14.h),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _box(width: 116.w, height: 17.h, borderRadius: 6),
                  SizedBox(height: 7.h),
                  _box(width: 146.w, height: 11.h, borderRadius: 5),
                  SizedBox(height: 12.h),
                  _box(width: 82.w, height: 26.h, borderRadius: 13),
                ],
              ),
            ),
            SizedBox(width: 12.w),
            _box(width: 78.w, height: 78.w, borderRadius: 18),
          ],
        ),
      ),
    );
  }

  // 8. Play Games & Watch Video 2-Column Pair
  Widget _buildSlantedPair() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 148.h,
              padding: EdgeInsets.all(14.w),
              decoration: BoxDecoration(
                color: _lavenderBg,
                borderRadius: BorderRadius.circular(22.r),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: _box(width: 64.w, height: 64.w, borderRadius: 16, baseColor: _lavenderBase, highlightColor: _lavenderHighlight)),
                  const Spacer(),
                  _box(width: 86.w, height: 14.h, borderRadius: 5, baseColor: _lavenderBase, highlightColor: _lavenderHighlight),
                  SizedBox(height: 6.h),
                  _box(width: 60.w, height: 18.h, borderRadius: 9, baseColor: _lavenderBase, highlightColor: _lavenderHighlight),
                ],
              ),
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Container(
              height: 148.h,
              padding: EdgeInsets.all(14.w),
              decoration: BoxDecoration(
                color: _blushBg,
                borderRadius: BorderRadius.circular(22.r),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: _box(width: 64.w, height: 64.w, borderRadius: 16, baseColor: _blushBase, highlightColor: _blushHighlight)),
                  const Spacer(),
                  _box(width: 86.w, height: 14.h, borderRadius: 5, baseColor: _blushBase, highlightColor: _blushHighlight),
                  SizedBox(height: 6.h),
                  _box(width: 60.w, height: 18.h, borderRadius: 9, baseColor: _blushBase, highlightColor: _blushHighlight),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 9. Offer Partners Section
  Widget _buildOfferPartners() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _sectionHeader(124.w),
              const Spacer(),
              _box(width: 68.w, height: 24.h, borderRadius: 12),
            ],
          ),
          SizedBox(height: 10.h),
          Row(
            children: [
              _box(width: 84.w, height: 30.h, borderRadius: 15, baseColor: _butterBase, highlightColor: _butterHighlight),
              SizedBox(width: 8.w),
              _box(width: 74.w, height: 30.h, borderRadius: 15),
            ],
          ),
          SizedBox(height: 12.h),
          Container(
            height: 112.h,
            width: double.infinity,
            padding: EdgeInsets.all(14.w),
            decoration: BoxDecoration(
              color: _warmCardBg,
              borderRadius: BorderRadius.circular(22.r),
              border: Border.all(color: _warmBorder, width: 1),
            ),
            child: Row(
              children: [
                _box(width: 68.w, height: 68.w, borderRadius: 16),
                SizedBox(width: 14.w),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _box(width: 110.w, height: 15.h, borderRadius: 6),
                      SizedBox(height: 7.h),
                      _box(width: 140.w, height: 10.h, borderRadius: 4),
                      SizedBox(height: 10.h),
                      _box(width: 74.w, height: 22.h, borderRadius: 11),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 10. More Ways Vertical List Cards
  Widget _buildMoreWays() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(96.w),
          SizedBox(height: 12.h),
          for (int i = 0; i < 2; i++) ...[
            if (i > 0) SizedBox(height: 8.h),
            Container(
              height: 72.h,
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
              decoration: BoxDecoration(
                color: _warmCardBg,
                borderRadius: BorderRadius.circular(20.r),
                border: Border.all(color: _warmBorder, width: 1),
              ),
              child: Row(
                children: [
                  _box(width: 46.w, height: 46.w, borderRadius: 14),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _box(width: 106.w, height: 14.h, borderRadius: 5),
                        SizedBox(height: 6.h),
                        _box(width: 136.w, height: 10.h, borderRadius: 4),
                      ],
                    ),
                  ),
                  _circle(size: 28.w),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // 11. More Apps + Social Media Footer
  Widget _buildMoreAppsAndFooter() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(124.w),
          SizedBox(height: 12.h),
          for (int i = 0; i < 2; i++) ...[
            if (i > 0) SizedBox(height: 10.h),
            Container(
              height: 76.h,
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
              decoration: BoxDecoration(
                color: _warmCardBg,
                borderRadius: BorderRadius.circular(22.r),
                border: Border.all(color: _warmBorder, width: 1),
              ),
              child: Row(
                children: [
                  _box(width: 48.w, height: 48.w, borderRadius: 14),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _box(width: 110.w, height: 14.h, borderRadius: 5),
                        SizedBox(height: 6.h),
                        _box(width: 140.w, height: 10.h, borderRadius: 4),
                      ],
                    ),
                  ),
                  _box(width: 62.w, height: 32.h, borderRadius: 14),
                ],
              ),
            ),
          ],
          SizedBox(height: 14.h),
          Center(child: _box(width: 136.w, height: 34.h, borderRadius: 17)),
          SizedBox(height: 22.h),
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(18.w, 16.h, 14.w, 16.h),
            decoration: BoxDecoration(
              color: _warmCardBg,
              borderRadius: BorderRadius.circular(24.r),
              border: Border.all(color: _warmBorder, width: 1),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _box(width: 132.w, height: 16.h, borderRadius: 6),
                      SizedBox(height: 6.h),
                      _box(width: 158.w, height: 10.h, borderRadius: 4),
                      SizedBox(height: 14.h),
                      _box(width: 92.w, height: 30.h, borderRadius: 15),
                    ],
                  ),
                ),
                SizedBox(width: 10.w),
                _box(width: 82.w, height: 82.w, borderRadius: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      child: Stack(
        children: [
          Positioned.fill(
            top: 78.h + MediaQuery.of(context).padding.top,
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.only(top: 10.h, bottom: 96.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildBannerSlider(),
                  SizedBox(height: 14.h),
                  _buildDailyTaskSection(),
                  SizedBox(height: 16.h),
                  // TopRecommendedTaskWidget exact order:
                  _buildWideBanner(bg: _lavenderBg, base: _lavenderBase, highlight: _lavenderHighlight),
                  SizedBox(height: 12.h),
                  _buildWideBanner(bg: _blushBg, base: _blushBase, highlight: _blushHighlight),
                  SizedBox(height: 14.h),
                  _buildDailyChallengeHero(),
                  SizedBox(height: 10.h),
                  _buildQuickShortcuts(),
                  SizedBox(height: 12.h),
                  _buildBattleArenaCard(),
                  SizedBox(height: 16.h),
                  _buildSlantedPair(),
                  SizedBox(height: 22.h),
                  _buildOfferPartners(),
                  SizedBox(height: 18.h),
                  _buildMoreWays(),
                  SizedBox(height: 24.h),
                  _buildMoreAppsAndFooter(),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildPinnedHeader(),
          ),
        ],
      ),
    );
  }
}
