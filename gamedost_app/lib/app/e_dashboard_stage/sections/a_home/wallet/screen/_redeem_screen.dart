// ignore_for_file: unused_import, depend_on_referenced_packages
import 'dart:math' as math;
import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../../utils/helper/helper.dart';
import '../../../../../../utils/routes/routes_import.gr.dart';
import '../../../../../../widgets/common/custom_loading.dart';
import '../../../../../../widgets/common/custom_toast.dart';
import '../../../../../../widgets/common/internet_image.dart';
import '../../../../../../widgets/screens/loading_screen.dart';
import '../../../../provider/dashboard_provider.dart';
import '../../widgets/balance_card.dart';
import '../model/wallet_catalog_model.dart';
import '../model/redeem_history_model.dart';
import '../provider/handle_redeem_request.dart';
import '../provider/wallet_catalog_provider.dart';
import '../provider/redeem_history_provider.dart';
import '../../../../../../utils/theme/theme.dart';
import '../../../../../../services/local_storage.dart';
import '../../../../../../services/trackmyuser_service.dart';
import '../../../../../b_splash_stage/splash_service.dart';
import '../../../../../../widgets/common/screen_banner_widget.dart';
import '../../../../../../widgets/ads/topon_native_ad_card.dart';
import '../../../../../../utils/constant/constant.dart';

@RoutePage()
class RedeemScreen extends HookConsumerWidget {
  const RedeemScreen({
    super.key,
    required this.userId,
    required this.country,
    required this.isGuest,
  });

  final String userId;
  final String country;
  final bool isGuest;

  // Helper method to format coin balance exactly like mockup (e.g. 12,426.00)
  String _formatBalance(double coins) {
    final String basic = coins.toStringAsFixed(2);
    final List<String> parts = basic.split('.');
    final RegExp reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    parts[0] = parts[0].replaceAllMapped(reg, (Match m) => '${m[1]},');
    return parts.join('.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availableCoins =
        ref.watch(DashboardService.userCoinsProvider(userId)).value ?? 0;
    final userAsync = ref.watch(DashboardService.userDataProvider(userId));

    final hideConfig = ref.watch(hideDenominationConfigProvider);
    final payoutHistoryAsync = ref.watch(payoutHistoryProvider(userId));
    final int userRedeemCount = (payoutHistoryAsync.value ?? [])
        .where((p) => p.status != PayoutStatus.failed)
        .length;

    final topPadding = MediaQuery.of(context).padding.top;

    final String savedWalletCountry = LocalStorage.getSelectedWalletCountry();
    final String defaultUserCountry = WalletCountryHelper.normalize(
      (userAsync.value?.country.trim().isNotEmpty ?? false)
          ? userAsync.value!.country
          : country,
    );
    final selectedCountry = useState<String>(
      savedWalletCountry.isNotEmpty
          ? WalletCountryHelper.normalize(savedWalletCountry, fallback: defaultUserCountry)
          : defaultUserCountry,
    );
    final WalletCountryInfo selectedCountryInfo =
        WalletCountryHelper.infoFor(selectedCountry.value);
    final List<String> configuredCountries =
        ref.watch(walletAvailableCountriesProvider);

    useEffect(() {
      if (LocalStorage.getSelectedWalletCountry().isEmpty &&
          (userAsync.value?.country.trim().isNotEmpty ?? false)) {
        final norm = WalletCountryHelper.normalize(userAsync.value!.country);
        if (norm != selectedCountry.value) {
          selectedCountry.value = norm;
        }
      }
      return null;
    }, [userAsync.value?.country]);

    useEffect(() {
      TrackMyUserService.triggerDynamicEvent(screen: 'redeem', action: 'screen_open');
      Future.microtask(() {
        ref.invalidate(DashboardService.userDataProvider(userId));
        ref.invalidate(walletCatalogProvider(selectedCountry.value));
        ref.invalidate(payoutHistoryProvider(userId));
      });
      return null;
    }, []);

    final catalogAsync = ref.watch(walletCatalogProvider(selectedCountry.value));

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
            // 1. Solid White Background (Matching Home Screen)
            Positioned.fill(
              child: Container(
                color: Colors.white,
              ),
            ),

            // 2. Main Scrollable Content
            Positioned.fill(
              child: RefreshIndicator(
                color: const Color(0xFFEAB308),
                backgroundColor: const Color(0xFFFAF6F0),
                onRefresh: () async {
                  HapticFeedback.lightImpact();
                  ref.invalidate(DashboardService.userDataProvider(userId));
                  ref.invalidate(walletCatalogProvider(selectedCountry.value));
                  ref.invalidate(payoutHistoryProvider(userId));
                  await ref.read(walletCatalogProvider(selectedCountry.value).future);
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  child: Column(
                  children: [
                    // 1. Clean Top Header (Back button only)
                    Padding(
                      padding: EdgeInsets.fromLTRB(16.w, topPadding + 10.h, 16.w, 12.h),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: GestureDetector(
                          onTap: () => AutoRouter.of(context).maybePop(),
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
                      ),
                    ),

                    // 2. Warm Pastel Hero Balance Card (New Layout with Conversion, History & Country Bar)
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16.w),
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8E1),
                          borderRadius: BorderRadius.circular(26.r),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(26.r),
                          child: Stack(
                            children: [
                              // Decorative warm yellow circle containing mascot artwork (top-right, rounded bottom)
                              Positioned(
                                right: -22.w,
                                top: -18.h,
                                child: IgnorePointer(
                                  child: Container(
                                    width: 150.w,
                                    height: 150.w,
                                    clipBehavior: Clip.antiAlias,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFCC00).withValues(alpha: 0.75),
                                      shape: BoxShape.circle,
                                    ),
                                    child: ClipOval(
                                      child: Padding(
                                        padding: EdgeInsets.fromLTRB(8.w, 20.h, 24.w, 6.h),
                                        child: Image.asset(
                                          'assets/icons/balance icon.png',
                                          fit: BoxFit.contain,
                                          alignment: Alignment.center,
                                          filterQuality: FilterQuality.high,
                                          errorBuilder: (_, __, ___) => Image.asset(
                                            'assets/icons/blcards.png',
                                            fit: BoxFit.contain,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              // Main Content
                              Padding(
                                padding: EdgeInsets.fromLTRB(18.w, 16.h, 18.w, 16.h),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Top Row: Label + Conversion Badge
                                    Row(
                                      children: [
                                        Text(
                                          'Available Balance',
                                          style: GoogleFonts.outfit(
                                            color: const Color(0xFF6B6A75),
                                            fontSize: 12.5.sp,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (SplashService.showCoinConversionRate && SplashService.coinConversionRate > 0) ...[
                                          SizedBox(width: 8.w),
                                          Container(
                                            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFE2F6EC),
                                              borderRadius: BorderRadius.circular(12.r),
                                            ),
                                            child: Text(
                                              '≈ ₹${(availableCoins / SplashService.coinConversionRate).toStringAsFixed(2)}',
                                              style: GoogleFonts.outfit(
                                                color: const Color(0xFF059669),
                                                fontSize: 11.sp,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),

                                    SizedBox(height: 8.h),

                                    // Coin Balance Row
                                    Padding(
                                      padding: EdgeInsets.only(right: 92.w),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.center,
                                        children: [
                                          Image.asset(
                                            'assets/icons/money.png',
                                            height: 36.w,
                                            width: 36.w,
                                            fit: BoxFit.contain,
                                          ),
                                          SizedBox(width: 8.w),
                                          Expanded(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                _formatBalance(availableCoins.toDouble()),
                                                style: GoogleFonts.outfit(
                                                  color: const Color(0xFF451010),
                                                  fontSize: 30.sp,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: -0.6,
                                                ),
                                                maxLines: 1,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                    SizedBox(height: 14.h),

                                    // Bottom Action Bar: History button + Country Picker pill
                                    Wrap(
                                      spacing: 8.w,
                                      runSpacing: 8.h,
                                      children: [
                                        GestureDetector(
                                          onTap: () {
                                            HapticFeedback.lightImpact();
                                            AutoRouter.of(context).push(
                                              RedeemHistoryScreenRoute(
                                                userId: userId,
                                              ),
                                            );
                                          },
                                          child: Container(
                                            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 7.h),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF451010),
                                              borderRadius: BorderRadius.circular(20.r),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.history_rounded,
                                                  color: Colors.white,
                                                  size: 13.sp,
                                                ),
                                                SizedBox(width: 5.w),
                                                Text(
                                                  'History',
                                                  style: GoogleFonts.outfit(
                                                    color: Colors.white,
                                                    fontSize: 11.5.sp,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                SizedBox(width: 2.w),
                                                Icon(
                                                  Icons.chevron_right_rounded,
                                                  color: Colors.white,
                                                  size: 14.sp,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        GestureDetector(
                                          onTap: () async {
                                            HapticFeedback.lightImpact();
                                            final String? picked = await _showWalletCountryPickerSheet(
                                              context: context,
                                              selectedCode: selectedCountry.value,
                                              userCountryCode: defaultUserCountry,
                                              configuredCodes: configuredCountries,
                                            );
                                            if (picked != null && picked != selectedCountry.value) {
                                              selectedCountry.value = picked;
                                              LocalStorage.setSelectedWalletCountry(picked);
                                            }
                                          },
                                          child: Container(
                                            padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 6.h),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(alpha: 0.9),
                                              borderRadius: BorderRadius.circular(20.r),
                                              border: Border.all(
                                                color: const Color(0xFFEDE6DA),
                                                width: 1,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  selectedCountryInfo.flag,
                                                  style: TextStyle(fontSize: 13.sp),
                                                ),
                                                SizedBox(width: 5.w),
                                                ConstrainedBox(
                                                  constraints: BoxConstraints(maxWidth: 110.w),
                                                  child: Text(
                                                    selectedCountryInfo.code,
                                                    style: GoogleFonts.outfit(
                                                      color: const Color(0xFF451010),
                                                      fontSize: 11.5.sp,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                SizedBox(width: 2.w),
                                                Icon(
                                                  Icons.keyboard_arrow_down_rounded,
                                                  color: const Color(0xFF451010),
                                                  size: 16.sp,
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
                        ),
                      ),
                    ),

                    SizedBox(height: 16.h),

                    // Screen Banner (Admin Configurable 700x200 with AD badge)
                    const ScreenBannerWidget(
                      screenKey: 'redeemScreen',
                      margin: EdgeInsets.only(bottom: 16, left: 16, right: 16),
                    ),

                    // 4. Dynamic Redeem Sections (All Methods & Denominations displayed directly)
                    catalogAsync.when(
                      data: (List<WalletMethod> methods) {
                        Widget buildEmptyState() {
                          return Center(
                            child: Padding(
                              padding: EdgeInsets.only(top: 32.h, left: 24.w, right: 24.w),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'No redeem methods available for ${selectedCountryInfo.flag} ${selectedCountryInfo.name}',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.outfit(
                                      color: const Color(0xFF94A3B8),
                                      fontSize: 13.sp,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  SizedBox(height: 12.h),
                                  GestureDetector(
                                    onTap: () async {
                                      HapticFeedback.lightImpact();
                                      final String? picked = await _showWalletCountryPickerSheet(
                                        context: context,
                                        selectedCode: selectedCountry.value,
                                        userCountryCode: defaultUserCountry,
                                        configuredCodes: configuredCountries,
                                      );
                                      if (picked != null && picked != selectedCountry.value) {
                                        selectedCountry.value = picked;
                                        LocalStorage.setSelectedWalletCountry(picked);
                                      }
                                    },
                                      child: Container(
                                        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFFDF9),
                                          borderRadius: BorderRadius.circular(16.r),
                                          border: Border.all(
                                            color: const Color(0xFFEDE6DA),
                                            width: 1,
                                          ),
                                        ),
                                        child: Text(
                                          'Change Country',
                                          style: GoogleFonts.outfit(
                                            color: const Color(0xFF451010),
                                            fontSize: 12.sp,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        if (methods.isEmpty) {
                          return buildEmptyState();
                        }

                        // Check if after hiding denominations, there are any visible methods
                        final List<({WalletMethod method, List<WalletDenomination> visibleDenoms})> visibleMethodsList = [];
                        for (final method in methods) {
                          final visibleDenoms = hideConfig.filterDenominations(
                            originalList: method.denominations,
                            userCoins: availableCoins.toDouble(),
                            userRedeemCount: userRedeemCount,
                          );
                          if (visibleDenoms.isNotEmpty) {
                            visibleMethodsList.add((method: method, visibleDenoms: visibleDenoms));
                          }
                        }

                        if (visibleMethodsList.isEmpty) {
                          return buildEmptyState();
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: visibleMethodsList.asMap().entries.expand((indexedEntry) {
                            final index = indexedEntry.key;
                            final entry = indexedEntry.value;
                            final method = entry.method;
                            final visibleDenoms = entry.visibleDenoms;

                            final List<Color> sectionTints = const [
                              Color(0xFFFFFDF9), // Warm Cream
                              Color(0xFFE2F6EC), // Soft Mint
                              Color(0xFFE0F2FE), // Soft Sky
                              Color(0xFFFCE2E7), // Soft Blush
                              Color(0xFFE7E2FF), // Soft Lavender
                              Color(0xFFFFF8E1), // Soft Butter
                            ];
                            final Color cardTint = sectionTints[index % sectionTints.length];

                            final methodWidget = Padding(
                              padding: EdgeInsets.only(bottom: 22.h),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Section Header: Clean Pastel Badge + Method Title + Count Pill
                                  Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 16.w),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 30.w,
                                                height: 30.w,
                                                padding: EdgeInsets.all(5.w),
                                                decoration: BoxDecoration(
                                                  color: cardTint,
                                                  borderRadius: BorderRadius.circular(10.r),
                                                  border: Border.all(
                                                    color: const Color(0xFFEDE6DA),
                                                    width: 0.8,
                                                  ),
                                                ),
                                                child: InternetImage(
                                                  url: method.image,
                                                  fit: BoxFit.contain,
                                                ),
                                              ),
                                              SizedBox(width: 9.w),
                                              Expanded(
                                                child: Text(
                                                  method.title,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: GoogleFonts.outfit(
                                                    color: const Color(0xFF451010),
                                                    fontSize: 17.sp,
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: -0.2,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        SizedBox(width: 8.w),
                                        Container(
                                          padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 3.5.h),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFFFDF9),
                                            borderRadius: BorderRadius.circular(14.r),
                                            border: Border.all(
                                              color: const Color(0xFFEDE6DA),
                                              width: 1,
                                            ),
                                          ),
                                          child: Text(
                                            '${visibleDenoms.length} ${visibleDenoms.length == 1 ? 'option' : 'options'}',
                                            style: GoogleFonts.outfit(
                                              color: const Color(0xFF6B6A75),
                                              fontSize: 10.5.sp,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  SizedBox(height: 12.h),

                                  // Full-Width Horizontal Pastel Row List
                                  Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 16.w),
                                    child: ListView.separated(
                                      shrinkWrap: true,
                                      physics: const NeverScrollableScrollPhysics(),
                                      padding: EdgeInsets.zero,
                                      itemCount: visibleDenoms.length,
                                      separatorBuilder: (_, __) => SizedBox(height: 10.h),
                                      itemBuilder: (context, dIndex) {
                                        final denomination = visibleDenoms[dIndex];
                                        return _buildInlineDenominationCard(
                                          context: context,
                                          method: method,
                                          denomination: denomination,
                                          availableCoins: availableCoins,
                                          userId: userId,
                                          isGuest: isGuest,
                                          selectedCountry: selectedCountry.value,
                                          cardTint: cardTint,
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            );

                            return [
                              methodWidget,
                              // TopOn Native Ad for Wallet (Displayed right after the 1st method)
                              if (index == 0)
                                ToponNativeAdCard(
                                  isEnabled: AdKeys.isWalletNativeEnabled && visibleMethodsList.isNotEmpty,
                                  margin: EdgeInsets.only(left: 16.w, right: 16.w, bottom: 22.h),
                                ),
                            ];
                          }).toList(),
                        );
                      },
                      error: (_, __) => Center(
                        child: Text(
                          'error-subtitle'.tr(),
                          textAlign: TextAlign.center,
                          style: GoogleFonts.outfit(
                            color: Colors.redAccent,
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      loading: () => const Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 40),
                          child: GlowLightingSpinner(size: 32),
                        ),
                      ),
                    ),

                    SizedBox(height: 40.h),
                  ],
                ),
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }

  // Denomination Voucher Card UI (Clean Warm Pastel System)
  Widget _buildInlineDenominationCard({
    required BuildContext context,
    required WalletMethod method,
    required WalletDenomination denomination,
    required double availableCoins,
    required String userId,
    required bool isGuest,
    required String selectedCountry,
    required Color cardTint,
  }) {
    final String amountText = '${method.symbol}${denomination.amount}';
    final String formattedCoins = denomination.coins
        .toString()
        .replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]},');
    final bool isLocked = availableCoins < denomination.coins;

    return Builder(
      builder: (cardCtx) {
        return GestureDetector(
          onTap: () async {
            if (RedeemRequest.isHandling) return;
            HapticFeedback.lightImpact();
            if (denomination.isOutOfStock) {
              CustomToast.showToast(
                cardCtx,
                msg: 'This denomination is currently Out of Stock',
              );
              return;
            }
            final box = cardCtx.findRenderObject() as RenderBox?;
            final rect = box != null && box.hasSize
                ? box.localToGlobal(Offset.zero) & box.size
                : null;
            await RedeemRequest.handle(
              context: cardCtx,
              availableCoins: availableCoins,
              paymentMethod: method,
              userId: userId,
              denomination: denomination,
              isGuest: isGuest,
              originRect: rect,
              country: selectedCountry,
            );
          },
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
            decoration: BoxDecoration(
              color: denomination.isOutOfStock
                  ? const Color(0xFFFEF2F2)
                  : cardTint,
              borderRadius: BorderRadius.circular(18.r),
              border: Border.all(
                color: denomination.isOutOfStock
                    ? const Color(0xFFFCA5A5)
                    : (isLocked
                        ? Colors.black.withValues(alpha: 0.04)
                        : const Color(0xFF451010).withValues(alpha: 0.14)),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                // Left: White Rounded Method Icon
                Container(
                  width: 44.w,
                  height: 44.w,
                  padding: EdgeInsets.all(7.w),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(13.r),
                  ),
                  child: InternetImage(
                    url: method.image,
                    fit: BoxFit.contain,
                  ),
                ),

                SizedBox(width: 12.w),

                // Middle: Amount + Optional Subtitle / Method name
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        amountText,
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF451010),
                          fontSize: 18.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          height: 1.08,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: 2.h),
                      Text(
                        (denomination.subtitle != null && denomination.subtitle!.isNotEmpty)
                            ? denomination.subtitle!
                            : method.title,
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF6B6A75),
                          fontSize: 11.5.sp,
                          fontWeight: FontWeight.w500,
                          height: 1.15,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),

                SizedBox(width: 10.w),

                // Right: Out of Stock OR Coin Pill + Action Circle
                if (denomination.isOutOfStock)
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.block_rounded,
                          size: 12.sp,
                          color: const Color(0xFFDC2626),
                        ),
                        SizedBox(width: 4.w),
                        Text(
                          'OUT OF STOCK',
                          style: GoogleFonts.outfit(
                            color: const Color(0xFFDC2626),
                            fontSize: 9.5.sp,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/icons/money.png',
                              height: 15.w,
                              width: 15.w,
                              fit: BoxFit.contain,
                            ),
                            SizedBox(width: 5.w),
                            Text(
                              formattedCoins,
                              style: GoogleFonts.outfit(
                                color: isLocked
                                    ? const Color(0xFF6B6A75)
                                    : const Color(0xFF451010),
                                fontSize: 12.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Container(
                        width: 28.w,
                        height: 28.w,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isLocked
                              ? const Color(0xFFCBD5E1)
                              : const Color(0xFF451010),
                        ),
                        child: Icon(
                          isLocked
                              ? Icons.lock_rounded
                              : Icons.chevron_right_rounded,
                          color: Colors.white,
                          size: isLocked ? 14.sp : 18.sp,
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

  Future<String?> _showWalletCountryPickerSheet({
    required BuildContext context,
    required String selectedCode,
    required String userCountryCode,
    required List<String> configuredCodes,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _WalletCountryPickerSheet(
        selectedCode: selectedCode,
        userCountryCode: userCountryCode,
        configuredCodes: configuredCodes,
      ),
    );
  }
}

// Backward compatibility alias
typedef WalletScreen = RedeemScreen;

// ---------------------------------------------------------------------------
// FULLSCREEN DENOMINATIONS SCREEN WITH HOME SCREEN DESIGN SYSTEM
// ---------------------------------------------------------------------------
class RedeemDenominationsScreen extends ConsumerWidget {
  final WalletMethod method;
  final double availableCoins;
  final String userId;
  final bool isGuest;
  final String? country;

  const RedeemDenominationsScreen({
    super.key,
    required this.method,
    required this.availableCoins,
    required this.userId,
    required this.isGuest,
    this.country,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideConfig = ref.watch(hideDenominationConfigProvider);
    final payoutHistoryAsync = ref.watch(payoutHistoryProvider(userId));
    final int userRedeemCount = (payoutHistoryAsync.value ?? [])
        .where((p) => p.status != PayoutStatus.failed)
        .length;

    final visibleDenominations = hideConfig.filterDenominations(
      originalList: method.denominations,
      userCoins: availableCoins,
      userRedeemCount: userRedeemCount,
    );

    final String formattedBalance = availableCoins.toStringAsFixed(0).replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );

    return Scaffold(
      backgroundColor: const Color(0xFFFAF6F0),
      body: Stack(
        children: [
          // 1. Solid White Background
          Positioned.fill(
            child: Container(
              color: Colors.white,
            ),
          ),

          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. App Bar Row
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 40.w,
                          height: 40.w,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(15.r),
                            border: Border.all(
                              color: const Color(0xFFF1F5F9),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF451010).withValues(alpha: 0.08),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.arrow_back_rounded,
                            color: const Color(0xFF451010),
                            size: 22.sp,
                          ),
                        ),
                      ),

                      // Current Coins Balance Pill
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8E1),
                          borderRadius: BorderRadius.circular(20.r),
                          border: Border.all(
                            color: const Color(0xFFFFCC00).withValues(alpha: 0.4),
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Image.asset(
                              'assets/icons/money.png',
                              width: 15.w,
                              height: 15.w,
                            ),
                            SizedBox(width: 6.w),
                            Text(
                              formattedBalance,
                              style: GoogleFonts.outfit(
                                color: const Color(0xFF451010),
                                fontSize: 12.5.sp,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 2. Main content area (Scrollable)
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: EdgeInsets.symmetric(horizontal: 20.w),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(height: 20.h),

                        // Method Big Icon Box
                        Container(
                          width: 82.w,
                          height: 82.w,
                          padding: EdgeInsets.all(12.w),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22.r),
                            border: Border.all(
                              color: const Color(0xFFF1F5F9),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF451010).withValues(alpha: 0.15),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14.r),
                            child: InternetImage(
                              url: method.image,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),

                        SizedBox(height: 14.h),

                        // Title Text
                        Text(
                          'Redeem ${method.title}',
                          style: GoogleFonts.outfit(
                            color: const Color(0xFF451010),
                            fontSize: 20.sp,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),

                        SizedBox(height: 24.h),

                        // Denominations Grid
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 14.w,
                            mainAxisSpacing: 14.w,
                            childAspectRatio: 0.80,
                          ),
                          itemCount: visibleDenominations.length,
                          itemBuilder: (context, index) {
                            final denomination = visibleDenominations[index];
                            return _buildPremiumDenominationCard(
                              context: context,
                              denomination: denomination,
                            );
                          },
                        ),

                        SizedBox(height: 40.h),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Denominations Card UI for Fullscreen Screen
  Widget _buildPremiumDenominationCard({
    required BuildContext context,
    required WalletDenomination denomination,
  }) {
    final String amountText = '${method.symbol}${denomination.amount}';
    final String formattedCoins = denomination.coins
        .toString()
        .replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]},');
    final bool isLocked = availableCoins < denomination.coins;

    return Builder(
      builder: (cardCtx) {
        return GestureDetector(
          onTap: () async {
            if (RedeemRequest.isHandling) return;
            HapticFeedback.lightImpact();
            if (denomination.isOutOfStock) {
              CustomToast.showToast(
                cardCtx,
                msg: 'This denomination is currently Out of Stock',
              );
              return;
            }
            final box = cardCtx.findRenderObject() as RenderBox?;
            final rect = box != null && box.hasSize
                ? box.localToGlobal(Offset.zero) & box.size
                : null;
            await RedeemRequest.handle(
              context: cardCtx,
              availableCoins: availableCoins,
              paymentMethod: method,
              userId: userId,
              denomination: denomination,
              isGuest: isGuest,
              originRect: rect,
              country: country ?? LocalStorage.getSelectedWalletCountry(),
            );
          },
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22.r),
              border: Border.all(
                color: denomination.isOutOfStock
                    ? const Color(0xFFFCA5A5)
                    : (isLocked ? const Color(0xFFF1F5F9) : const Color(0xFFFFCC00).withValues(alpha: 0.5)),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: denomination.isOutOfStock
                      ? const Color(0xFFEF4444).withValues(alpha: 0.08)
                      : (isLocked
                          ? const Color(0xFF0F172A).withValues(alpha: 0.03)
                          : const Color(0xFF451010).withValues(alpha: 0.12)),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Reward Voucher Amount
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 48.w,
                            height: 48.w,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFFFFF8E1),
                            ),
                          ),
                          Text(
                            amountText,
                            style: GoogleFonts.outfit(
                              color: const Color(0xFF451010),
                              fontSize: 20.sp,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      if (denomination.subtitle != null && denomination.subtitle!.isNotEmpty) ...[
                        SizedBox(height: 4.h),
                        Text(
                          denomination.subtitle!,
                          style: GoogleFonts.outfit(
                            color: const Color(0xFF64748B),
                            fontSize: 10.5.sp,
                            fontWeight: FontWeight.w600,
                            height: 1.15,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),

                if (denomination.isOutOfStock) ...[
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(vertical: 8.h),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12.r),
                      border: Border.all(
                        color: const Color(0xFFFCA5A5),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.block_rounded,
                          size: 13.sp,
                          color: const Color(0xFFDC2626),
                        ),
                        SizedBox(width: 5.w),
                        Text(
                          'OUT OF STOCK',
                          style: GoogleFonts.outfit(
                            color: const Color(0xFFDC2626),
                            fontSize: 11.5.sp,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  // Coins Price Label
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Image.asset(
                        'assets/icons/money.png',
                        height: 14.h,
                        width: 14.h,
                      ),
                      SizedBox(width: 5.w),
                      Text(
                        formattedCoins,
                        style: GoogleFonts.outfit(
                          color: isLocked ? const Color(0xFF94A3B8) : const Color(0xFF451010),
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),

                  SizedBox(height: 10.h),

                  // Redeem Button
                  _DenominationRedeemButton(
                    onTap: () async {
                      if (RedeemRequest.isHandling) return;
                      final box = cardCtx.findRenderObject() as RenderBox?;
                      final rect = box != null && box.hasSize
                          ? box.localToGlobal(Offset.zero) & box.size
                          : null;
                      await RedeemRequest.handle(
                        context: cardCtx,
                        availableCoins: availableCoins,
                        paymentMethod: method,
                        userId: userId,
                        denomination: denomination,
                        isGuest: isGuest,
                        originRect: rect,
                        country: country ?? LocalStorage.getSelectedWalletCountry(),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

// Backward compatibility alias
typedef WalletDenominationsScreen = RedeemDenominationsScreen;

// Interactive 3D Purple Redeem Button
class _DenominationRedeemButton extends StatefulWidget {
  final VoidCallback onTap;

  const _DenominationRedeemButton({
    required this.onTap,
  });

  @override
  State<_DenominationRedeemButton> createState() =>
      _DenominationRedeemButtonState();
}

class _DenominationRedeemButtonState extends State<_DenominationRedeemButton> {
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
        child: Container(
          width: double.infinity,
          height: 34.h,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                Color(0xFFFFCC00),
                Color(0xFF451010),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: BorderRadius.circular(12.r),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF451010).withValues(
                  alpha: _isPressed ? 0.20 : 0.40,
                ),
                blurRadius: _isPressed ? 4 : 8,
                offset: Offset(0, _isPressed ? 1 : 3),
              ),
            ],
          ),
          child: Text(
            'REDEEM',
            style: GoogleFonts.outfit(
              fontSize: 11.5.sp,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: 0.6,
            ),
          ),
        ),
      ),
    );
  }
}

class _WalletCountryPickerSheet extends StatefulWidget {
  final String selectedCode;
  final String userCountryCode;
  final List<String> configuredCodes;

  const _WalletCountryPickerSheet({
    required this.selectedCode,
    required this.userCountryCode,
    required this.configuredCodes,
  });

  @override
  State<_WalletCountryPickerSheet> createState() =>
      _WalletCountryPickerSheetState();
}

class _WalletCountryPickerSheetState extends State<_WalletCountryPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<WalletCountryInfo> _buildCountryList() {
    final Map<String, WalletCountryInfo> byCode = {
      for (final c in WalletCountryHelper.countries) c.code: c,
    };
    for (final raw in widget.configuredCodes) {
      final norm = WalletCountryHelper.normalize(raw, fallback: '');
      if (norm.isNotEmpty && !byCode.containsKey(norm)) {
        byCode[norm] = WalletCountryInfo(code: norm, name: norm);
      }
    }

    final List<WalletCountryInfo> all = byCode.values.toList();
    final Set<String> priorityCodes = {
      widget.selectedCode.toUpperCase(),
      widget.userCountryCode.toUpperCase(),
      ...widget.configuredCodes.map((e) => e.toUpperCase()),
    };

    all.sort((a, b) {
      final aSel = a.code == widget.selectedCode.toUpperCase();
      final bSel = b.code == widget.selectedCode.toUpperCase();
      if (aSel != bSel) return aSel ? -1 : 1;

      final aPri = priorityCodes.contains(a.code);
      final bPri = priorityCodes.contains(b.code);
      if (aPri != bPri) return aPri ? -1 : 1;

      return a.name.compareTo(b.name);
    });

    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return all;

    return all.where((c) {
      return c.name.toLowerCase().contains(q) ||
          c.code.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final countries = _buildCountryList();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        height: math.min(screenHeight * 0.72, 540.h),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26.r)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 24,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Column(
          children: [
            SizedBox(height: 10.h),
            Container(
              width: 42.w,
              height: 4.5.h,
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(10.r),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20.w, 14.h, 14.w, 10.h),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Select Country',
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF451010),
                          fontSize: 18.sp,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'View payment methods available in your country',
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF64748B),
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      Icons.close_rounded,
                      color: const Color(0xFF94A3B8),
                      size: 22.sp,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w),
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14.r),
                  border: Border.all(
                    color: const Color(0xFFE2E8F0),
                    width: 1.2,
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _query = val),
                  cursorColor: const Color(0xFF451010),
                  style: GoogleFonts.outfit(
                    color: const Color(0xFF451010),
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search country or code (e.g. India, US)...',
                    hintStyle: GoogleFonts.outfit(
                      color: const Color(0xFF94A3B8),
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w500,
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: const Color(0xFF451010),
                      size: 20.sp,
                    ),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: Icon(
                              Icons.clear_rounded,
                              color: const Color(0xFF94A3B8),
                              size: 18.sp,
                            ),
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 14.w,
                      vertical: 12.h,
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(height: 10.h),
            Expanded(
              child: countries.isEmpty
                  ? Center(
                      child: Text(
                        'No matching country found',
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF94A3B8),
                          fontSize: 13.5.sp,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  : ListView.separated(
                      physics: const BouncingScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 24.h),
                      itemCount: countries.length,
                      separatorBuilder: (_, __) => SizedBox(height: 8.h),
                      itemBuilder: (ctx, idx) {
                        final item = countries[idx];
                        final bool isSelected =
                            item.code == widget.selectedCode.toUpperCase();
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.of(context).pop(item.code);
                          },
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 14.w,
                              vertical: 11.h,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFFFFF8E1)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(14.r),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFF451010)
                                    : const Color(0xFFF1F5F9),
                                width: isSelected ? 1.4 : 1.0,
                              ),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  item.flag,
                                  style: TextStyle(fontSize: 20.sp),
                                ),
                                SizedBox(width: 12.w),
                                Expanded(
                                  child: Text(
                                    item.name,
                                    style: GoogleFonts.outfit(
                                      color: const Color(0xFF451010),
                                      fontSize: 14.5.sp,
                                      fontWeight: isSelected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 8.w,
                                    vertical: 3.h,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? const Color(0xFFF3E8FF)
                                        : const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(8.r),
                                  ),
                                  child: Text(
                                    item.code,
                                    style: GoogleFonts.outfit(
                                      color: isSelected
                                          ? const Color(0xFF7E22CE)
                                          : const Color(0xFF64748B),
                                      fontSize: 11.5.sp,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (isSelected) ...[
                                  SizedBox(width: 8.w),
                                  Icon(
                                    Icons.check_circle_rounded,
                                    color: const Color(0xFF451010),
                                    size: 19.sp,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
