// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../../../../services/analytics_service.dart';
import '../../../../../services/cloud_functions.dart';
import '../../../../../services/launch_url.dart';
import '../../../../../services/ad_manager.dart';
import '../../../../../utils/constant/constant.dart';
import '../../../../../widgets/common/screen_banner_widget.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../../b_splash_stage/splash_service.dart';
import '../../../provider/dashboard_provider.dart';
import 'promo_code_install_screen.dart';

@RoutePage()
class PromoCodeScreen extends HookConsumerWidget {
  const PromoCodeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final promoCodeCon = useTextEditingController();
    final isLoading = useState<bool>(false);
    final errorMessage = useState<String?>(null);
    final refreshTrigger = useState<int>(0);
    final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';

    useEffect(() {
      return () {
        if (currentUserId.isNotEmpty) {
          ref.invalidate(DashboardService.userDataProvider(currentUserId));
        }
      };
    }, [currentUserId]);

    // 🚀 Fetch ONLY Current User's Real Dynamic Recent Redemptions
    final recentRedemptionsAsync = useFuture(
      useMemoized(() async {
        try {
          final queryParams = currentUserId.isNotEmpty ? '?userId=${Uri.encodeComponent(currentUserId)}' : '';
          final uri = Uri.parse('${AppConst.serverBaseUrl}/api/promo-code/recent$queryParams');
          final res = await http.get(
            uri,
            headers: {
              'Content-Type': 'application/json',
              if (AppConst.apiKey.isNotEmpty) 'x-api-key': AppConst.apiKey,
              if (currentUserId.isNotEmpty) 'x-user-id': currentUserId,
            },
          ).timeout(const Duration(seconds: 8));

          if (res.statusCode == 200) {
            final data = jsonDecode(res.body);
            if (data['success'] == true && data['data'] is List) {
              return List<Map<String, dynamic>>.from(data['data']);
            }
          }
        } catch (_) {}
        return <Map<String, dynamic>>[];
      }, [refreshTrigger.value, currentUserId]),
    );

    Future<void> submitPromoCode() async {
      if (isLoading.value) return;
      final codeText = promoCodeCon.text.trim();
      if (codeText.isEmpty) {
        errorMessage.value = 'Please enter your special code.';
        _showPromoStatusPopup(
          context: context,
          isSuccess: false,
          tag: 'Oops!',
          title: 'Code Required',
          message: 'Please enter a valid special code to redeem.',
        );
        return;
      }

      FocusScope.of(context).unfocus();
      isLoading.value = true;
      errorMessage.value = null;

      try {
        final res = await CloudFunctions.redeemPromoCodeFull(
          codeText.toUpperCase(),
        );
        final String msg = res['message']?.toString() ?? 'Promo code redeemed successfully!';
        final int claimedCoins = int.tryParse(res['coins']?.toString() ?? '') ?? 0;
        final savedCode = codeText.toUpperCase();

        if (context.mounted) {
          // 🚀 Handle Super Offer Step 1 Style Promo Code with Install & Timer
          if (res['installRequired'] == true) {
            final int reward = int.tryParse(res['reward']?.toString() ?? '') ?? 0;
            final int timerSeconds = int.tryParse(res['timerSeconds']?.toString() ?? '') ?? 30;
            final String targetPackage = res['targetPackage']?.toString() ?? '';
            final String installUrl = res['installUrl']?.toString() ?? '';
            final bool enable2x = res['enable2x'] == true;
            final String adProvider = res['adProvider']?.toString() ?? 'rewarded';

            promoCodeCon.clear();
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PromoCodeInstallScreen(
                  userId: currentUserId,
                  code: savedCode,
                  reward: reward,
                  timerSeconds: timerSeconds,
                  targetPackage: targetPackage,
                  installUrl: installUrl,
                  enable2x: enable2x,
                  adProvider: adProvider,
                ),
              ),
            ).then((claimed) {
              refreshTrigger.value++;
              if (claimed == true && currentUserId.isNotEmpty) {
                ref.invalidate(DashboardService.userDataProvider(currentUserId));
              }
            });
            return;
          }

          AnalyticsService.logPromoCodeRedeemed(code: savedCode);
          promoCodeCon.clear();
          refreshTrigger.value++; // Refresh the real recent redemptions list!

          // 1. Evaluate Promo Code Ad Mode: 'none', 'interstitial', 'rewarded', '2x'
          final String promoMode = AdKeys.promoCodeAdPlacement.trim().toLowerCase();
          final bool is2xMode = (promoMode == '2x' || AdKeys.promoCode2xEnabled) && AdKeys.isAdsEnabled && claimedCoins > 0;

          // 2. Display success dialog (with 2X option if '2x' mode is selected)
          if (is2xMode) {
            _showPromoStatusPopup(
              context: context,
              isSuccess: true,
              tag: 'Success!',
              title: claimedCoins > 0 ? '$claimedCoins Coins Claimed!' : 'Coins Claimed!',
              message: msg.isNotEmpty ? msg : 'Promo code redeemed successfully! Coins credited.',
              secondaryButtonText: 'CLOSE',
              onSecondaryTap: () {
                // Closes and keeps original 1X coins
              },
              primaryButtonText: 'WATCH AD',
              primaryBadgeText: '2X',
              onPrimaryTap: () {
                WidgetsBinding.instance.addPostFrameCallback((_) async {
                  if (!context.mounted) return;

                  await AdManager().showRewardedAd(
                    context: context,
                    showLoading: true,
                    loadingTitle: 'Loading ad...',
                    onAdFailed: () {
                      if (context.mounted) {
                        _showPromoStatusPopup(
                          context: context,
                          isSuccess: false,
                          tag: 'Ad Error',
                          title: 'Ad Unavailable',
                          message: 'No video ad is currently available. Please try again later.',
                        );
                      }
                    },
                    onReward: () async {
                      try {
                        final doubleRes = await CloudFunctions.claimPromoCode2x(
                          code: savedCode,
                          coins: claimedCoins,
                        );
                        if (context.mounted) {
                          _showPromoStatusPopup(
                            context: context,
                            isSuccess: true,
                            tag: '2X Bonus!',
                            title: '2X Coins Earned!',
                            message: doubleRes['message']?.toString() ??
                                'You earned an extra $claimedCoins coins!',
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          _showPromoStatusPopup(
                            context: context,
                            isSuccess: false,
                            tag: 'Error',
                            title: '2X Claim Error',
                            message: e.toString().replaceAll('Exception: ', ''),
                          );
                        }
                      }
                    },
                  );
                });
              },
            );
          } else {
            _showPromoStatusPopup(
              context: context,
              isSuccess: true,
              tag: 'Success!',
              title: claimedCoins > 0 ? '$claimedCoins Coins Claimed!' : 'Coins Claimed!',
              message: msg.isNotEmpty ? msg : 'Promo code redeemed successfully! Coins credited.',
              primaryButtonText: 'GREAT!',
              onPrimaryTap: () {
                if (promoMode == 'interstitial' || promoMode == 'rewarded') {
                  WidgetsBinding.instance.addPostFrameCallback((_) async {
                    if (context.mounted) {
                      await AdManager().showActionPlacementAd(
                        context: context,
                        placement: promoMode,
                        onComplete: () {},
                        loadingTitle: 'Showing ad...',
                      );
                    }
                  });
                }
              },
            );
          }
        }
      } catch (e) {
        if (context.mounted) {
          final cleanMsg = e.toString().replaceAll('Exception: ', '').trim();
          final errTxt = (cleanMsg.isNotEmpty && !cleanMsg.contains('Instance of'))
              ? cleanMsg
              : 'The promo code you entered is invalid or expired.';
          errorMessage.value = errTxt;
          _showPromoStatusPopup(
            context: context,
            isSuccess: false,
            tag: 'Oops!',
            title: 'Redemption Failed',
            message: errTxt,
          );
        }
      } finally {
        isLoading.value = false;
      }
    }

    final redemptionsList = recentRedemptionsAsync.data ?? <Map<String, dynamic>>[];
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    final topPadding = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: const Color(0xFFFAF6F0),
        body: Stack(
          children: [
            // 1. Solid Clean White Base Background
            Positioned.fill(
              child: Container(color: Colors.white),
            ),

            // 2. Main Scrollable Content
            Positioned.fill(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.only(
                  bottom: isKeyboardOpen ? 40.h : 112.h + bottomInset,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Full-bleed Butter-Yellow Hero Header
                    Container(
                      width: double.infinity,
                      color: const Color(0xFFFFF8E1),
                      padding: EdgeInsets.fromLTRB(
                        18.w,
                        topPadding + 10.h,
                        18.w,
                        36.h,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Top App Bar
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
                                    Icons.arrow_back_ios_new_rounded,
                                    color: const Color(0xFF451010),
                                    size: 18.sp,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Center(
                                  child: Text(
                                    'Promo Code',
                                    style: GoogleFonts.plusJakartaSans(
                                      color: const Color(0xFF451010),
                                      fontSize: 18.sp,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(width: 42.w),
                            ],
                          ),

                          SizedBox(height: 18.h),

                          // Promo Code Input Card
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.all(18.r),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(22.r),
                              border: Border.all(
                                color: const Color(0xFFFFCC00),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF451010)
                                      .withValues(alpha: 0.05),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 46.w,
                                      height: 46.w,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF8E1),
                                        borderRadius: BorderRadius.circular(15.r),
                                        border: Border.all(
                                          color: const Color(0xFFFFCC00),
                                          width: 1.2,
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.confirmation_num_rounded,
                                        color: const Color(0xFF451010),
                                        size: 23.sp,
                                      ),
                                    ),
                                    SizedBox(width: 12.w),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Redeem Special Code',
                                            style: GoogleFonts.plusJakartaSans(
                                              color: const Color(0xFF451010),
                                              fontSize: 16.5.sp,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.2,
                                            ),
                                          ),
                                          SizedBox(height: 2.h),
                                          Text(
                                            'Enter code & claim instant reward coins',
                                            style: GoogleFonts.plusJakartaSans(
                                              color: const Color(0xFF6B6A75),
                                              fontSize: 11.5.sp,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),

                                SizedBox(height: 16.h),

                                // Code Input Box with Integrated Paste Button
                                Container(
                                  height: 52.h,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFFDF9),
                                    borderRadius: BorderRadius.circular(16.r),
                                    border: Border.all(
                                      color: errorMessage.value != null
                                          ? const Color(0xFFDC2626)
                                          : const Color(0xFFEDE6DA),
                                      width: 1.2,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(width: 16.w),
                                      Expanded(
                                        child: TextFormField(
                                          controller: promoCodeCon,
                                          textCapitalization:
                                              TextCapitalization.characters,
                                          cursorColor: const Color(0xFF451010),
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFF451010),
                                            fontSize: 14.5.sp,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.6,
                                          ),
                                          onChanged: (_) {
                                            if (errorMessage.value != null) {
                                              errorMessage.value = null;
                                            }
                                          },
                                          decoration: InputDecoration(
                                            hintText: 'Enter your code',
                                            hintStyle:
                                                GoogleFonts.plusJakartaSans(
                                              color: const Color(0xFF8C8B96),
                                              fontSize: 13.5.sp,
                                              fontWeight: FontWeight.w500,
                                            ),
                                            border: InputBorder.none,
                                            isDense: true,
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                        ),
                                      ),
                                      if (promoCodeCon.text.isNotEmpty)
                                        IconButton(
                                          icon: Icon(
                                            Icons.close_rounded,
                                            color: const Color(0xFF6B6A75),
                                            size: 18.sp,
                                          ),
                                          onPressed: () {
                                            promoCodeCon.clear();
                                            errorMessage.value = null;
                                          },
                                        ),
                                      // Paste Button
                                      GestureDetector(
                                        onTap: () async {
                                          HapticFeedback.lightImpact();
                                          final data = await Clipboard.getData(
                                            Clipboard.kTextPlain,
                                          );
                                          if (data?.text != null &&
                                              data!.text!.trim().isNotEmpty) {
                                            promoCodeCon.text =
                                                data.text!.trim();
                                            errorMessage.value = null;
                                          }
                                        },
                                        child: Container(
                                          width: 50.w,
                                          height: 52.h,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFFF8E1),
                                            borderRadius: BorderRadius.only(
                                              topRight: Radius.circular(15.r),
                                              bottomRight:
                                                  Radius.circular(15.r),
                                            ),
                                            border: const Border(
                                              left: BorderSide(
                                                color: Color(0xFFEDE6DA),
                                                width: 1.2,
                                              ),
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Icon(
                                            Icons.content_paste_rounded,
                                            color: const Color(0xFF451010),
                                            size: 19.sp,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                if (errorMessage.value != null) ...[
                                  SizedBox(height: 8.h),
                                  Text(
                                    errorMessage.value!,
                                    style: GoogleFonts.plusJakartaSans(
                                      color: const Color(0xFFDC2626),
                                      fontSize: 11.5.sp,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],

                                SizedBox(height: 14.h),

                                // Apply Code Button (Warm Charcoal Pill)
                                GestureDetector(
                                  onTap: submitPromoCode,
                                  child: Container(
                                    width: double.infinity,
                                    height: 50.h,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF451010),
                                      borderRadius: BorderRadius.circular(25.r),
                                    ),
                                    child: Center(
                                      child: isLoading.value
                                          ? const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.5,
                                                valueColor:
                                                    AlwaysStoppedAnimation<
                                                        Color>(
                                                  Color(0xFFFFCC00),
                                                ),
                                              ),
                                            )
                                          : Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons.check_circle_rounded,
                                                  color:
                                                      const Color(0xFFFFCC00),
                                                  size: 18.sp,
                                                ),
                                                SizedBox(width: 8.w),
                                                Text(
                                                  'Apply Code',
                                                  style: GoogleFonts
                                                      .plusJakartaSans(
                                                    color: Colors.white,
                                                    fontSize: 15.sp,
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
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Overlapping White Content Sheet
                    Transform.translate(
                      offset: Offset(0, -18.h),
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(28.r),
                          ),
                        ),
                        padding: EdgeInsets.fromLTRB(18.w, 20.h, 18.w, 12.h),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Screen Banner (Admin Configurable 700x200 with AD badge)
                            const ScreenBannerWidget(
                              screenKey: 'promoCodeScreen',
                              margin: EdgeInsets.only(bottom: 18),
                            ),

                            // Section Heading: Recent Redemptions
                            Row(
                              children: [
                                Text(
                                  'Recent Redemptions',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF451010),
                                    fontSize: 15.5.sp,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                if (redemptionsList.isNotEmpty) ...[
                                  SizedBox(width: 8.w),
                                  Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 8.w,
                                      vertical: 2.h,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFFDF9),
                                      borderRadius: BorderRadius.circular(10.r),
                                      border: Border.all(
                                        color: const Color(0xFFEDE6DA),
                                        width: 1,
                                      ),
                                    ),
                                    child: Text(
                                      '${redemptionsList.length}',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF4B4A52),
                                        fontSize: 11.sp,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),

                            SizedBox(height: 12.h),

                            // Recent Redemptions List
                            if (recentRedemptionsAsync.connectionState ==
                                ConnectionState.waiting) ...[
                              Padding(
                                padding: EdgeInsets.symmetric(vertical: 26.h),
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      Color(0xFF451010),
                                    ),
                                  ),
                                ),
                              ),
                            ] else if (redemptionsList.isEmpty) ...[
                              Container(
                                width: double.infinity,
                                padding: EdgeInsets.symmetric(
                                  horizontal: 18.w,
                                  vertical: 26.h,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFDF9),
                                  borderRadius: BorderRadius.circular(20.r),
                                  border: Border.all(
                                    color: const Color(0xFFEDE6DA),
                                    width: 1.2,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 48.w,
                                      height: 48.w,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF8E1),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: const Color(0xFFFFCC00),
                                          width: 1.2,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.card_giftcard_rounded,
                                        color: const Color(0xFF451010),
                                        size: 22.sp,
                                      ),
                                    ),
                                    SizedBox(height: 12.h),
                                    Text(
                                      'No Codes Redeemed Yet',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF451010),
                                        fontSize: 14.sp,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(height: 4.h),
                                    Text(
                                      'You haven\'t redeemed any special codes yet. Enter a code above to claim your rewards!',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.plusJakartaSans(
                                        color: const Color(0xFF6B6A75),
                                        fontSize: 12.sp,
                                        fontWeight: FontWeight.w500,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ] else ...[
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: redemptionsList.length,
                                separatorBuilder: (_, __) =>
                                    SizedBox(height: 10.h),
                                itemBuilder: (context, index) {
                                  final item = redemptionsList[index];
                                  final codeText =
                                      item['code']?.toString() ?? 'SPECIAL CODE';
                                  final coinsVal =
                                      item['coins']?.toString() ?? '500';

                                  String dateFormatted =
                                      item['date']?.toString() ?? '';
                                  if (dateFormatted.isEmpty) {
                                    final tsStr = item['timestamp']?.toString();
                                    if (tsStr != null && tsStr.isNotEmpty) {
                                      final dt = DateTime.tryParse(tsStr);
                                      if (dt != null) {
                                        dateFormatted =
                                            'Redeemed on ${DateFormat('dd MMM yyyy').format(dt)}';
                                      }
                                    }
                                  }
                                  if (dateFormatted.isEmpty) {
                                    dateFormatted =
                                        'Redeemed on ${DateFormat('dd MMM yyyy').format(DateTime.now())}';
                                  }

                                  return Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 14.w,
                                      vertical: 12.h,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFFDF9),
                                      borderRadius: BorderRadius.circular(18.r),
                                      border: Border.all(
                                        color: const Color(0xFFEDE6DA),
                                        width: 1.2,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        // Voucher / Gift Badge Icon
                                        Container(
                                          width: 44.w,
                                          height: 44.w,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(14.r),
                                            border: Border.all(
                                              color: const Color(0xFFEDE6DA),
                                              width: 1.0,
                                            ),
                                          ),
                                          child: Image.asset(
                                            'assets/icons/suprerofferdhn.png',
                                            width: 24.w,
                                            height: 24.w,
                                            fit: BoxFit.contain,
                                            errorBuilder: (_, __, ___) => Icon(
                                              Icons.card_giftcard_rounded,
                                              color: const Color(0xFF451010),
                                              size: 22.sp,
                                            ),
                                          ),
                                        ),
                                        SizedBox(width: 12.w),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                codeText,
                                                style:
                                                    GoogleFonts.plusJakartaSans(
                                                  color:
                                                      const Color(0xFF451010),
                                                  fontSize: 14.sp,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                              SizedBox(height: 2.h),
                                              Text(
                                                dateFormatted,
                                                style:
                                                    GoogleFonts.plusJakartaSans(
                                                  color:
                                                      const Color(0xFF6B6A75),
                                                  fontSize: 11.sp,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        // Reward Coin Chip
                                        Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 10.w,
                                            vertical: 5.h,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFFF8E1),
                                            borderRadius:
                                                BorderRadius.circular(12.r),
                                            border: Border.all(
                                              color: const Color(0xFFFFCC00),
                                              width: 1.0,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Image.asset(
                                                'assets/icons/money.png',
                                                width: 14.w,
                                                height: 14.w,
                                                fit: BoxFit.contain,
                                              ),
                                              SizedBox(width: 4.w),
                                              Text(
                                                coinsVal.startsWith('+')
                                                    ? coinsVal
                                                    : '+$coinsVal',
                                                style:
                                                    GoogleFonts.plusJakartaSans(
                                                  color:
                                                      const Color(0xFF451010),
                                                  fontSize: 12.sp,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 3. Pinned Bottom Telegram Community Banner
            if (!isKeyboardOpen)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: EdgeInsets.fromLTRB(
                    16.w,
                    10.h,
                    16.w,
                    bottomInset > 0 ? bottomInset + 6.h : 14.h,
                  ),
                  color: Colors.white.withValues(alpha: 0.92),
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(20.r),
                      border: Border.all(
                        color: const Color(0xFFFFCC00),
                        width: 1.2,
                      ),
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: 14.w,
                      vertical: 12.h,
                    ),
                    child: Row(
                      children: [
                        // Telegram Icon Box
                        Container(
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
                          child: Image.asset(
                            'assets/icons/telegram.png',
                            width: 24.w,
                            height: 24.w,
                            fit: BoxFit.contain,
                          ),
                        ),

                        SizedBox(width: 12.w),

                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Join Telegram Channel',
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF451010),
                                  fontSize: 13.5.sp,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(height: 2.h),
                              Text(
                                'Get daily promo codes & updates',
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF6B6A75),
                                  fontSize: 11.sp,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),

                        SizedBox(width: 8.w),

                        // Join Button
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            final link =
                                SplashService.urlConfig.telegramLink.isNotEmpty
                                    ? SplashService.urlConfig.telegramLink
                                    : 'https://t.me/gamedost';
                            LaunchUrl.inWeb(
                              url: link,
                              context: context,
                            );
                          },
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 14.w,
                              vertical: 9.h,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF451010),
                              borderRadius: BorderRadius.circular(14.r),
                            ),
                            child: Text(
                              'Join Now',
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFFFFCC00),
                                fontSize: 12.sp,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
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
}

Future<void> _showPromoStatusPopup({
  required BuildContext context,
  required bool isSuccess,
  required String tag,
  required String title,
  required String message,
  String primaryButtonText = 'OK, GOT IT',
  String? primaryBadgeText,
  VoidCallback? onPrimaryTap,
  String? secondaryButtonText,
  VoidCallback? onSecondaryTap,
}) {
  final Color heroBg =
      isSuccess ? const Color(0xFFEAF8F0) : const Color(0xFFFFF8E1);
  final Color heroBorder =
      isSuccess ? const Color(0xFFC3E9D4) : const Color(0xFFFFCC00);
  final Color iconColor =
      isSuccess ? const Color(0xFF15803D) : const Color(0xFFB45309);
  final IconData iconData =
      isSuccess ? Icons.check_rounded : Icons.error_outline_rounded;

  return showDialog<void>(
    context: context,
    barrierDismissible: !isSuccess,
    barrierColor: const Color(0xFF451010).withValues(alpha: 0.45),
    builder: (ctx) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.symmetric(horizontal: 24.w),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28.r),
            border: Border.all(color: const Color(0xFFEDE6DA), width: 1.2),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Warm Pastel Hero Band
              Container(
                width: double.infinity,
                color: heroBg,
                padding: EdgeInsets.fromLTRB(20.w, 22.h, 20.w, 18.h),
                child: Column(
                  children: [
                    Container(
                      padding:
                          EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.h),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12.r),
                        border: Border.all(color: heroBorder, width: 1),
                      ),
                      child: Text(
                        tag.toUpperCase(),
                        style: GoogleFonts.plusJakartaSans(
                          color: iconColor,
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    SizedBox(height: 12.h),
                    Container(
                      width: 60.w,
                      height: 60.w,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: heroBorder, width: 2),
                      ),
                      alignment: Alignment.center,
                      child: isSuccess
                          ? Image.asset(
                              'assets/icons/money.png',
                              width: 34.w,
                              height: 34.w,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Icon(
                                iconData,
                                color: iconColor,
                                size: 30.sp,
                              ),
                            )
                          : Icon(
                              iconData,
                              color: iconColor,
                              size: 30.sp,
                            ),
                    ),
                  ],
                ),
              ),

              // Content Body
              Padding(
                padding: EdgeInsets.fromLTRB(20.w, 18.h, 20.w, 20.h),
                child: Column(
                  children: [
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF451010),
                        fontSize: 18.sp,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF6B6A75),
                        fontSize: 12.5.sp,
                        fontWeight: FontWeight.w500,
                        height: 1.45,
                      ),
                    ),
                    SizedBox(height: 20.h),
                    Row(
                      children: [
                        if (secondaryButtonText != null) ...[
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                Navigator.of(ctx).pop();
                                onSecondaryTap?.call();
                              },
                              child: Container(
                                height: 46.h,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFDF9),
                                  borderRadius: BorderRadius.circular(23.r),
                                  border: Border.all(
                                    color: const Color(0xFFEDE6DA),
                                    width: 1.2,
                                  ),
                                ),
                                child: Text(
                                  secondaryButtonText,
                                  style: GoogleFonts.plusJakartaSans(
                                    color: const Color(0xFF451010),
                                    fontSize: 13.sp,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: 10.w),
                        ],
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              Navigator.of(ctx).pop();
                              onPrimaryTap?.call();
                            },
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  height: 46.h,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF451010),
                                    borderRadius: BorderRadius.circular(23.r),
                                  ),
                                  child: Text(
                                    primaryButtonText,
                                    style: GoogleFonts.plusJakartaSans(
                                      color: Colors.white,
                                      fontSize: 13.sp,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                if (primaryBadgeText != null)
                                  Positioned(
                                    top: -8.h,
                                    right: 10.w,
                                    child: Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 7.w,
                                        vertical: 2.h,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFCC00),
                                        borderRadius:
                                            BorderRadius.circular(10.r),
                                        border: Border.all(
                                          color: const Color(0xFF451010),
                                          width: 1.2,
                                        ),
                                      ),
                                      child: Text(
                                        primaryBadgeText,
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF451010),
                                          fontSize: 9.sp,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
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
        ),
      );
    },
  );
}
