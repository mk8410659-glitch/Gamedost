// ignore_for_file: unused_import, deprecated_member_use, depend_on_referenced_packages
import 'dart:math' as math;
import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lottie/lottie.dart';

import '../../../../../../services/analytics_service.dart';
import '../../../../../../services/cloud_functions.dart';
import '../../../../../../services/launch_url.dart';
import '../../../../../../services/local_storage.dart';
import '../../../../../../utils/helper/helper.dart';
import '../../../../../../utils/routes/routes_import.gr.dart';
import '../../../../../../utils/theme/theme.dart';
import '../../../../../../widgets/common/custom_toast.dart';
import '../../../../../../widgets/common/custom_loading.dart';
import '../../../../../../widgets/common/internet_image.dart';
import '../../../../../../services/security_service.dart';
import '../../../../../../services/ad_manager.dart';
import '../../../../../../services/trackmyuser_service.dart';
import '../../../../../../utils/constant/constant.dart';
import '../../../../../b_splash_stage/splash_service.dart';
import '../../../../provider/dashboard_provider.dart';
import '../../../../../d_authentication_stage/users_data_model.dart';
import '../model/wallet_catalog_model.dart';
import 'wallet_catalog_provider.dart';
import '../../../../../../widgets/common/custom_status_popup.dart';
import '../../offerwall/model/offerwall_data_model.dart';
import '../../offerwall/provider/offerwall_manager.dart';
import '../../widgets/daily_checkin_sheet.dart';

class RedeemRequest {
  static bool _isHandling = false;
  static String? _mobileCheckedUserId;
  static bool get isHandling => _isHandling;

  static Future<void> handle({
    required BuildContext context,
    required double availableCoins,
    required String userId,
    required WalletMethod paymentMethod,
    required WalletDenomination denomination,
    required bool isGuest,
    Rect? originRect,
    UserDataModel? cachedUser,
    String? country,
  }) async {
    if (_isHandling) return;
    _isHandling = true;

    try {
      final bool hasInsufficient = isGuest || availableCoins < denomination.coins;

      // If user has sufficient balance and is not a guest, ensure account details (mobile number) are completed first!
      if (!hasInsufficient && !isGuest) {
        // Fast instant local check (0ms delay)
        final UserDataModel? user = cachedUser ?? DashboardService.cachedUser;
        String currentMobile = (user?.mobileNo.trim().isNotEmpty ?? false)
            ? user!.mobileNo.trim()
            : LocalStorage.getUserMobile().trim();

        // Fallback to network fetch only ONCE per user if mobile number is completely missing locally
        if (currentMobile.isEmpty && _mobileCheckedUserId != userId) {
          _mobileCheckedUserId = userId;
          final fetched = await DashboardService.fetchUserProfile(userId);
          currentMobile = fetched?.mobileNo.trim() ?? '';
          if (currentMobile.isNotEmpty) {
            LocalStorage.setUserMobile(currentMobile);
          }
        }

        if (currentMobile.isEmpty) {
          if (!context.mounted) return;
          final bool? detailsSaved = await showGeneralDialog<bool>(
            context: context,
            barrierDismissible: true,
            barrierLabel: 'Dismiss',
            barrierColor: Colors.black.withValues(alpha: 0.78),
            transitionDuration: const Duration(milliseconds: 240),
            pageBuilder: (ctx, anim1, anim2) {
              return Dialog(
                backgroundColor: Colors.transparent,
                insetPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 24.h),
                child: _WithdrawAccountDetailsPopup(
                  userId: userId,
                  currentName: user?.name ?? '',
                ),
              );
            },
            transitionBuilder: (ctx, anim, secondaryAnim, child) {
              return ScaleTransition(
                scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
                child: FadeTransition(opacity: anim, child: child),
              );
            },
          );

          // If user canceled or didn't save, do not proceed to redeem
          if (detailsSaved != true) {
            return;
          }
        }
      }

    if (!context.mounted) return;

    // Calculate alignment relative to screen from originRect for the emerging expansion animation
    final screenSize = MediaQuery.of(context).size;
    final Alignment originAlignment;
    if (originRect != null && screenSize.width > 0 && screenSize.height > 0) {
      final originCenter = originRect.center;
      final alignX = (originCenter.dx / screenSize.width) * 2 - 1.0;
      final alignY = (originCenter.dy / screenSize.height) * 2 - 1.0;
      originAlignment = Alignment(alignX.clamp(-1.0, 1.0), alignY.clamp(-1.0, 1.0));
    } else {
      originAlignment = Alignment.center;
    }

    final Widget dialogContent = hasInsufficient
        ? _InsufficientBalanceSheet(
            amount: denomination.amount,
            coins: denomination.coins,
            availableCoins: availableCoins,
            symbol: paymentMethod.symbol,
            image: paymentMethod.image,
            methodName: paymentMethod.title,
            message: isGuest
                ? 'guest-mode-restriction'
                : 'insufficient-coins-message',
          )
        : RedeemPopup(
            userId: userId,
            paymentMethod: paymentMethod,
            denomination: denomination,
            availableCoins: availableCoins,
            country: country,
            parentContext: context,
          );

    final bool? result = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.78),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, anim1, anim2) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 24.h),
          child: dialogContent,
        );
      },
      transitionBuilder: (ctx, anim, secondaryAnim, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInBack,
        );

        return ScaleTransition(
          alignment: originAlignment,
          scale: Tween<double>(begin: 0.12, end: 1.0).animate(curved),
          child: FadeTransition(
            opacity: CurvedAnimation(
              parent: anim,
              curve: const Interval(0.0, 0.60, curve: Curves.easeOut),
            ),
            child: child,
          ),
        );
      },
    );

    if (result == true) {
      if (context.mounted) {
        AutoRouter.of(
          context,
        ).push(RedeemHistoryScreenRoute(userId: userId));

        if (!LocalStorage.hasUserRated()) {
          Future.delayed(const Duration(milliseconds: 500), () {
            if (context.mounted) {
              CustomToast.showRatingDialog(context);
            }
          });
        }
      }
    }
    } finally {
      _isHandling = false;
    }
  }
}

// Backward compatibility alias
typedef PaymentRequest = RedeemRequest;

// ---------------------------------------------------------------------------
// REDEEM POPUP (MODERN DARK CYBER VOUCHER MODAL)
// ---------------------------------------------------------------------------
class RedeemPopup extends HookWidget {
  const RedeemPopup({
    super.key,
    required this.userId,
    required this.paymentMethod,
    required this.denomination,
    required this.availableCoins,
    this.country,
    this.parentContext,
  });

  final String userId;
  final WalletMethod paymentMethod;
  final WalletDenomination denomination;
  final double availableCoins;
  final String? country;
  final BuildContext? parentContext;

  @override
  Widget build(BuildContext context) {
    final formKey = useMemoized(() => GlobalKey<FormState>());

    final controllers = useMemoized(() {
      final map = <String, TextEditingController>{};
      for (final field in paymentMethod.validators) {
        if (field.toLowerCase().contains('email')) {
          map[field] = TextEditingController(
            text: FirebaseAuth.instance.currentUser?.email ?? '',
          );
        } else {
          map[field] = TextEditingController();
        }
      }
      return map;
    });

    useEffect(() {
      return () {
        for (final con in controllers.values) {
          con.dispose();
        }
      };
    }, []);

    final statusMessage = useState<String?>(null);
    final isSuccess = useState(false);
    final isTaskIncomplete = useState(false);
    final incompleteTaskKey = useState<String?>(null);
    final isLoading = useState(false);
    final returnedRedeemCode = useState<String?>(null);

    String cleanKey(String k) {
      return k.contains(':') ? k.split(':')[0] : k;
    }

    IconData getPrefixIcon(String key) {
      final k = cleanKey(key).toLowerCase();
      if (k.contains('bank') || k.contains('account') || k.contains('acc')) {
        return Icons.account_balance_rounded;
      } else if (k.contains('ifsc') || k.contains('branch')) {
        return Icons.pin_outlined;
      } else if (k.contains('name') || k.contains('holder')) {
        return Icons.person_rounded;
      } else if (k.contains('email')) {
        return Icons.alternate_email_rounded;
      } else if (k.contains('upi') || k.contains('vpa') || k.contains('wallet')) {
        return Icons.account_balance_wallet_rounded;
      } else if (k.contains('phone') || k.contains('mobile') || k == 'number') {
        return Icons.phone_android_rounded;
      } else if (k.contains('op') || k.contains('operator') || k.contains('sim')) {
        return Icons.sim_card_rounded;
      } else if (k.contains('state') || k.contains('circle') || k.contains('region')) {
        return Icons.location_on_rounded;
      }
      return Icons.edit_note_rounded;
    }

    String getFieldLabel(String key) {
      final clean = cleanKey(key);
      final k = clean.toLowerCase();
      if (k == 'email' || k == 'emailaddress' || k == 'email_address') {
        return 'EMAIL ADDRESS';
      } else if (k == 'upi' || k == 'upiid' || k == 'upi_id' || k == 'vpa') {
        return 'UPI ID / VPA';
      } else if (k == 'accountholdername' || k == 'account_holder_name' || k == 'holder_name') {
        return 'ACCOUNT HOLDER NAME';
      } else if (k == 'name' || k == 'fullname' || k == 'full_name') {
        return 'FULL NAME';
      } else if (k == 'accountnumber' || k == 'account_number' || k == 'bank_account' || k == 'bankaccount' || k == 'bank_account_number' || k == 'acc_number' || k == 'account_no' || k == 'account') {
        return 'BANK ACCOUNT NUMBER';
      } else if (k == 'ifsc' || k == 'ifsccode' || k == 'ifsc_code') {
        return 'IFSC CODE';
      } else if (k == 'mobile' || k == 'mobilenumber' || k == 'mobile_number' || k == 'phone' || k == 'phonenumber' || k == 'phone_number') {
        return 'MOBILE NUMBER';
      } else if (k.contains('opcode') || k == 'operator') {
        return 'OPERATOR';
      } else if (k.contains('state') || k.contains('circle')) {
        return 'TELECOM CIRCLE / STATE';
      }
      // Dynamic fallback: splits camelCase (e.g. accountNumber -> ACCOUNT NUMBER) and snake_case
      final separated = clean
          .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
          .replaceAll('_', ' ')
          .replaceAll('-', ' ')
          .trim()
          .toUpperCase();
      return separated;
    }

    String getHintText(String key) {
      final clean = cleanKey(key);
      if (paymentMethod.hints.containsKey(clean) &&
          paymentMethod.hints[clean]!.isNotEmpty) {
        return paymentMethod.hints[clean]!;
      }
      for (final entry in paymentMethod.hints.entries) {
        if (entry.key.trim().toLowerCase() == clean.toLowerCase() && entry.value.isNotEmpty) {
          return entry.value;
        }
      }
      final normalizedClean = clean.replaceAll('_', '').replaceAll('-', '').toLowerCase();
      for (final entry in paymentMethod.hints.entries) {
        final entryNorm = entry.key.replaceAll('_', '').replaceAll('-', '').toLowerCase();
        if (entryNorm == normalizedClean && entry.value.isNotEmpty) {
          return entry.value;
        }
      }
      final k = clean.toLowerCase();
      if (k == 'email' || k == 'emailaddress' || k == 'email_address') {
        return 'enter-email'.tr();
      } else if (k == 'upi' || k == 'upiid' || k == 'upi_id' || k == 'vpa') {
        return 'enter-upi'.tr();
      } else if (k == 'accountholdername' || k == 'account_holder_name' || k == 'holder_name') {
        return 'Enter Account Holder Name';
      } else if (k == 'name' || k == 'fullname' || k == 'full_name') {
        return 'enter-name'.tr();
      } else if (k == 'accountnumber' || k == 'account_number' || k == 'bank_account' || k == 'bankaccount' || k == 'bank_account_number' || k == 'acc_number' || k == 'account_no' || k == 'account') {
        return 'Enter your Bank Account Number';
      } else if (k == 'ifsc' || k == 'ifsccode' || k == 'ifsc_code') {
        return 'Enter 11-digit IFSC Code';
      } else if (k == 'mobile' || k == 'mobilenumber' || k == 'mobile_number' || k == 'phone' || k == 'phonenumber' || k == 'phone_number') {
        return 'Enter 10-digit mobile number';
      } else if (k.contains('opcode') || k == 'operator') {
        return 'Select Operator';
      } else if (k.contains('state') || k.contains('circle')) {
        return 'Select Telecom Circle';
      }
      return 'Enter ${clean.replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}').replaceAll('_', ' ').replaceAll('-', ' ').trim().caps()}';
    }

    String? Function(String?)? getValidator(String key) {
      final clean = cleanKey(key);
      final k = clean.toLowerCase();
      if (k.contains('email')) {
        return emailValidator;
      } else if (k == 'upi' || k == 'upiid' || k == 'upi_id' || k == 'vpa') {
        return upiValidator;
      } else if (k == 'name' || k == 'fullname' || k == 'full_name' || k.contains('holder')) {
        return nameValidator;
      } else if (k == 'accountnumber' || k == 'account_number' || k == 'bank_account' || k == 'bankaccount' || k == 'bank_account_number' || k == 'acc_number' || k == 'account_no' || k == 'account') {
        return (value) {
          if (value == null || value.trim().isEmpty) {
            return 'Bank account number is required';
          }
          final trimmed = value.trim();
          if (!RegExp(r'^\d{8,20}$').hasMatch(trimmed)) {
            return 'Enter a valid bank account number (8-20 digits)';
          }
          return null;
        };
      } else if (k == 'ifsc' || k == 'ifsccode' || k == 'ifsc_code') {
        return (value) {
          if (value == null || value.trim().isEmpty) {
            return 'IFSC code is required';
          }
          final trimmed = value.trim().toUpperCase();
          if (!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(trimmed)) {
            return 'Enter a valid 11-digit IFSC code (e.g. SBIN0001234)';
          }
          return null;
        };
      } else if (k == 'mobile' || k == 'mobilenumber' || k == 'mobile_number' || k == 'phone' || k == 'phonenumber' || k == 'phone_number') {
        return (value) {
          if (value == null || value.trim().isEmpty) {
            return 'Mobile number is required';
          }
          final trimmed = value.trim();
          if (!RegExp(r'^\d{10,12}$').hasMatch(trimmed)) {
            return 'Enter a valid 10-digit mobile number';
          }
          return null;
        };
      }
      return (value) {
        if (value == null || value.trim().isEmpty) {
          return '${getHintText(key)} is required';
        }
        return null;
      };
    }

    TextInputType getKeyboardType(String key) {
      final k = cleanKey(key).toLowerCase();
      if (k.contains('email')) {
        return TextInputType.emailAddress;
      } else if (k == 'accountnumber' || k == 'account_number' || k == 'bank_account' || k == 'bankaccount' || k == 'acc_number' || k == 'account_no' || k == 'account' || k.contains('phone') || k.contains('mobile') || k == 'number') {
        return TextInputType.number;
      }
      return TextInputType.text;
    }

    Widget buildLabeledField(String key) {
      final controller = controllers[key];
      if (controller == null) return const SizedBox.shrink();

      return Padding(
        padding: EdgeInsets.only(bottom: 14.h),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Field Label
            Padding(
              padding: EdgeInsets.only(left: 2.w, bottom: 6.h),
              child: Text(
                getFieldLabel(key),
                style: GoogleFonts.outfit(
                  color: const Color(0xFF6B6A75),
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ),

            // Field Input Box
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFFAF6F0),
                borderRadius: BorderRadius.circular(14.r),
                border: Border.all(
                  color: const Color(0xFFEDE6DA),
                  width: 1,
                ),
              ),
              child: key.contains(':')
                  ? DropdownButtonFormField<String>(
                      isExpanded: true,
                      dropdownColor: Colors.white,
                      value: controller.text.isNotEmpty &&
                              key.split(':')[1].split('|').map((e) => e.trim()).toList().contains(controller.text)
                          ? controller.text
                          : null,
                      hint: Text(
                        getHintText(key),
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF94A3B8),
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      icon: const Icon(
                        Icons.arrow_drop_down_rounded,
                        color: Color(0xFF451010),
                      ),
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF451010),
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        hintText: getHintText(key),
                        hintStyle: GoogleFonts.outfit(
                          color: const Color(0xFF94A3B8),
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w400,
                        ),
                        prefixIcon: Icon(
                          getPrefixIcon(key),
                          color: const Color(0xFFD97706),
                          size: 20.sp,
                        ),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(
                          vertical: 10.h,
                          horizontal: 16.w,
                        ),
                        errorStyle: GoogleFonts.outfit(
                          color: const Color(0xFFEF4444),
                          fontSize: 11.5.sp,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      items: key
                          .split(':')[1]
                          .split('|')
                          .map((e) => e.trim())
                          .where((e) => e.isNotEmpty)
                          .map((opt) {
                        return DropdownMenuItem<String>(
                          value: opt,
                          child: Text(
                            opt,
                            style: GoogleFonts.outfit(
                              color: const Color(0xFF451010),
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          controller.text = val;
                        }
                      },
                      validator: getValidator(key),
                    )
                  : TextFormField(
                      controller: controller,
                      keyboardType: getKeyboardType(key),
                      cursorColor: const Color(0xFF451010),
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF451010),
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        hintText: getHintText(key),
                        hintStyle: GoogleFonts.outfit(
                          color: const Color(0xFF94A3B8),
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w400,
                        ),
                        prefixIcon: Icon(
                          getPrefixIcon(key),
                          color: const Color(0xFFD97706),
                          size: 20.sp,
                        ),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(
                          vertical: 14.h,
                          horizontal: 16.w,
                        ),
                        errorStyle: GoogleFonts.outfit(
                          color: const Color(0xFFEF4444),
                          fontSize: 11.5.sp,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      validator: getValidator(key),
                    ),
            ),
          ],
        ),
      );
    }

    if (statusMessage.value != null) {
      final detail = controllers.entries
          .where((e) => e.value.text.trim().isNotEmpty)
          .map((e) => e.value.text.trim())
          .firstOrNull;

      return _RedeemResultView(
        userId: userId,
        isSuccess: isSuccess.value,
        isTaskIncomplete: isTaskIncomplete.value,
        isAutoPay: paymentMethod.autoPayment,
        message: statusMessage.value!,
        redeemCode: returnedRedeemCode.value,
        accountDetail: detail,
        paymentMethodTitle: paymentMethod.title,
        paymentMethodImage: paymentMethod.image,
        onContinue: () => Navigator.pop(context, isSuccess.value),
        onCompleteNow: isTaskIncomplete.value
            ? () {
                final targetCtx = (parentContext != null && parentContext!.mounted)
                    ? parentContext!
                    : context;
                final router = AutoRouter.of(targetCtx);
                final taskKey = incompleteTaskKey.value ?? '';
                Navigator.pop(context, false);
                Future.microtask(() {
                  _openPrerequisiteScreen(
                    context: targetCtx,
                    router: router,
                    taskKey: taskKey,
                    userId: userId,
                    country: country,
                  );
                });
              }
            : null,
      );
    }

    return AnimatedPadding(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28.r),
            border: Border.all(
              color: const Color(0xFFEDE6DA),
              width: 1,
            ),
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
                // Form Content (Edge-to-edge top receipt hero + padded body)
                Form(
                  key: formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Full-bleed Top Voucher Hero
                      _VoucherReceiptCard(
                        paymentMethod: paymentMethod,
                        denomination: denomination,
                        country: country,
                      ),

                      // Subtle dashed ticket separator
                      Container(
                        width: double.infinity,
                        height: 1,
                        color: const Color(0xFFEDE6DA),
                      ),

                      Padding(
                        padding: EdgeInsets.fromLTRB(20.w, 18.h, 20.w, 20.h),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Input Fields with clean labels
                            for (final field in paymentMethod.validators)
                              buildLabeledField(field),

                            SizedBox(height: 8.h),

                            // Full-width Confirm Action Button
                            _PopScaleButton(
                              onTap: isLoading.value
                                  ? () {}
                              : () async {
                                  if (!formKey.currentState!.validate()) {
                                    return;
                                  }

                                  isLoading.value = true;

                                  try {
                                    final paymentDetailMap = {
                                      for (final field in paymentMethod.validators)
                                        field.contains(':')
                                            ? field.split(':')[0].trim()
                                            : field.trim(): controllers[field]?.text.trim() ?? '',
                                    };

                                    final response = await CloudFunctions.requestPayout(
                                      id: denomination.id,
                                      coinsRequired: denomination.coins,
                                      amount: denomination.amount,
                                      paymentMethod: paymentMethod.id,
                                      paymentDetail: paymentDetailMap,
                                      country: country,
                                    );

                                    if (response['response'] == 'success' || response['success'] == true) {
                                      isSuccess.value = true;
                                      TrackMyUserService.triggerDynamicEvent(
                                        screen: 'redeem',
                                        action: 'redeem_success',
                                        revenue: denomination.amount,
                                      );
                                      if (context.mounted) {
                                        await AdManager().showActionPlacementAd(
                                          context: context,
                                          placement: AdKeys.redeemAdPlacement,
                                          onComplete: () {},
                                          loadingTitle: 'Loading ad...',
                                        );
                                      }
                                      AnalyticsService.logPayoutRequested(
                                        amount: denomination.amount,
                                        coins: denomination.coins,
                                        paymentMethod: paymentMethod.id,
                                        status: (response['status'] ?? response['payout']?['status'] ?? response['data']?['status'])?.toString(),
                                      );
                                      Map<String, dynamic>? payoutMap;
                                      if (response['payout'] is Map) {
                                        payoutMap = Map<String, dynamic>.from(response['payout'] as Map);
                                      } else if (response['data'] is Map) {
                                        payoutMap = Map<String, dynamic>.from(response['data'] as Map);
                                      }

                                      final dynamic foundCode = response['redeemCode'] ??
                                          response['giftCode'] ??
                                          response['gift_code'] ??
                                          response['code'] ??
                                          response['voucherCode'] ??
                                          response['pin'] ??
                                          response['giftPin'] ??
                                          payoutMap?['redeemCode'] ??
                                          payoutMap?['giftCode'] ??
                                          payoutMap?['gift_code'] ??
                                          payoutMap?['code'] ??
                                          payoutMap?['voucherCode'] ??
                                          payoutMap?['pin'] ??
                                          payoutMap?['giftPin'];

                                      if (foundCode != null &&
                                          foundCode.toString().trim().isNotEmpty &&
                                          foundCode.toString().trim().toLowerCase() != 'null' &&
                                          foundCode.toString().trim().toLowerCase() != 'n/a') {
                                        returnedRedeemCode.value = foundCode.toString().trim();
                                      }

                                      final apiStatus = (response['status'] ?? payoutMap?['status'])?.toString();
                                      if (apiStatus == 'inprogress') {
                                        statusMessage.value = 'withdraw-processing'.tr();
                                      } else {
                                        statusMessage.value =
                                            'withdraw-success-message'.tr();
                                      }
                                    } else {
                                      final errReason = response['message']?.toString() ??
                                          response['error']?.toString() ??
                                          response['reason']?.toString();
                                      final bool isCheck = response['isRedeemCheck'] == true ||
                                          response['taskKey'] != null ||
                                          (errReason != null &&
                                              (errReason.toLowerCase().contains('remaining') ||
                                               errReason.toLowerCase().contains('complete ')));
                                      isTaskIncomplete.value = isCheck;
                                      if (isCheck) {
                                        incompleteTaskKey.value = _resolveTaskKey(
                                          response['taskKey']?.toString(),
                                          errReason,
                                        );
                                      }
                                      statusMessage.value = (errReason != null && errReason.isNotEmpty)
                                          ? errReason
                                          : 'The redeem couldn’t be completed. Please try again later.';
                                    }
                                  } catch (e) {
                                    final errStr = e.toString();
                                    statusMessage.value = errStr.contains('Exception:')
                                        ? errStr.replaceAll('Exception:', '').trim()
                                        : 'The redeem couldn’t be completed. Please try again later.';
                                  } finally {
                                    isLoading.value = false;
                                  }
                                },
                          child: Container(
                            width: double.infinity,
                            height: 50.h,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFF451010),
                              borderRadius: BorderRadius.circular(16.r),
                            ),
                                    child: isLoading.value
                                        ? SizedBox(
                                            width: 20.w,
                                            height: 20.w,
                                            child: const CircularProgressIndicator(
                                              strokeWidth: 2.2,
                                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                            ),
                                          )
                                        : Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Text(
                                                'Confirm Redeem',
                                                style: GoogleFonts.outfit(
                                                  color: Colors.white,
                                                  fontSize: 15.sp,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.1,
                                                ),
                                              ),
                                              SizedBox(width: 6.w),
                                              Icon(
                                                Icons.arrow_forward_rounded,
                                                color: Colors.white,
                                                size: 17.sp,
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

                // Top Right Close (X) Button
                Positioned(
                  top: 10.h,
                  right: 10.w,
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      Navigator.pop(context);
                    },
                    child: Container(
                      width: 32.w,
                      height: 32.w,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFAF6F0),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFEDE6DA),
                          width: 1,
                        ),
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 17.sp,
                        color: const Color(0xFF451010),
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
  }
}

// Backward compatibility alias
typedef WithdrawPopup = RedeemPopup;

// ---------------------------------------------------------------------------
// VOUCHER RECEIPT CARD COMPONENT
// ---------------------------------------------------------------------------
class _VoucherReceiptCard extends StatelessWidget {
  const _VoucherReceiptCard({
    required this.paymentMethod,
    required this.denomination,
    this.country,
  });

  final WalletMethod paymentMethod;
  final WalletDenomination denomination;
  final String? country;

  @override
  Widget build(BuildContext context) {
    final String formattedCoins = denomination.coins
        .toString()
        .replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
        );
    final WalletCountryInfo? countryInfo =
        (country != null && country!.trim().isNotEmpty)
            ? WalletCountryHelper.infoFor(country)
            : null;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20.w, 22.h, 20.w, 18.h),
      decoration: const BoxDecoration(
        color: Color(0xFFFFF8E1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Centered Floating Logo Badge
          Container(
            width: 56.w,
            height: 56.w,
            padding: EdgeInsets.all(9.w),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18.r),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF451010).withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: InternetImage(
              url: paymentMethod.image,
              fit: BoxFit.contain,
            ),
          ),

          SizedBox(height: 10.h),

          // Method Title + Country Pill
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  paymentMethod.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    color: const Color(0xFF451010),
                    fontSize: 15.5.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (countryInfo != null) ...[
                SizedBox(width: 7.w),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.5.h),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                  child: Text(
                    '${countryInfo.flag} ${countryInfo.code}',
                    style: GoogleFonts.outfit(
                      color: const Color(0xFF451010),
                      fontSize: 10.5.sp,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),

          if (denomination.subtitle != null && denomination.subtitle!.isNotEmpty) ...[
            SizedBox(height: 2.h),
            Text(
              denomination.subtitle!,
              style: GoogleFonts.outfit(
                color: const Color(0xFF6B6A75),
                fontSize: 11.5.sp,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],

          SizedBox(height: 8.h),

          // Huge Centered Payout Amount
          Text(
            '${paymentMethod.symbol}${denomination.amount}',
            style: GoogleFonts.outfit(
              color: const Color(0xFF451010),
              fontSize: 32.sp,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              height: 1.05,
            ),
          ),

          SizedBox(height: 8.h),

          // Coin Cost Pill
          Container(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 5.h),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18.r),
              border: Border.all(
                color: const Color(0xFFEDE6DA),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/icons/money.png',
                  height: 16.w,
                  width: 16.w,
                ),
                SizedBox(width: 5.w),
                Text(
                  '$formattedCoins coins',
                  style: GoogleFonts.outfit(
                    color: const Color(0xFF451010),
                    fontSize: 12.5.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// INSUFFICIENT BALANCE BOTTOM SHEET (MODERN DARK WARNING MODAL)
// ---------------------------------------------------------------------------
class _InsufficientBalanceSheet extends StatelessWidget {
  const _InsufficientBalanceSheet({
    required this.image,
    required this.symbol,
    required this.amount,
    required this.coins,
    required this.availableCoins,
    required this.methodName,
    required this.message,
  });

  final String image;
  final String symbol;
  final int amount;
  final int coins;
  final double availableCoins;
  final String methodName;
  final String message;

  @override
  Widget build(BuildContext context) {
    final int missingCoins = (coins - availableCoins).toInt().clamp(0, coins);

    final String formattedCoins = coins.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );
    final String formattedMissing = missingCoins.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28.r),
        child: Stack(
          children: [
            // Top Right Close (X) Button
            Positioned(
              top: 14.h,
              right: 14.w,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(context);
                },
                child: Container(
                  width: 32.w,
                  height: 32.w,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.85),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFEDE6DA),
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    size: 17.sp,
                    color: const Color(0xFF451010),
                  ),
                ),
              ),
            ),

            // Content
            Padding(
              padding: EdgeInsets.fromLTRB(20.w, 24.h, 20.w, 20.h),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // 1. Icon Aura
                  Container(
                    width: 80.w,
                    height: 80.w,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFFEF2F2),
                    ),
                    padding: EdgeInsets.all(8.w),
                    child: Container(
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFFFEE2E2),
                      ),
                      child: Icon(
                        Icons.priority_high_rounded,
                        color: const Color(0xFFEF4444),
                        size: 38.sp,
                      ),
                    ),
                  ),

                  SizedBox(height: 16.h),

                  Text(
                    'Insufficient Coins',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(
                      color: const Color(0xFF451010),
                      fontSize: 20.sp,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  SizedBox(height: 6.h),
                  Text(
                    missingCoins > 0
                        ? 'You need $formattedMissing more coins to redeem this voucher. Play games or complete tasks to earn more!'
                        : message.tr(),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(
                      color: const Color(0xFF64748B),
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w400,
                      height: 1.4,
                    ),
                  ),

                  SizedBox(height: 18.h),

                  // Voucher Card
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(14.w),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(16.r),
                      border: Border.all(
                        color: const Color(0xFFF1F5F9),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38.w,
                          height: 38.w,
                          padding: EdgeInsets.all(6.w),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          child: InternetImage(
                            url: image,
                            fit: BoxFit.contain,
                          ),
                        ),
                        SizedBox(width: 10.w),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              methodName,
                              style: GoogleFonts.outfit(
                                color: const Color(0xFF451010),
                                fontSize: 15.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '$symbol$amount',
                              style: GoogleFonts.outfit(
                                color: const Color(0xFF451010),
                                fontSize: 13.5.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10.w,
                            vertical: 5.h,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF8E1),
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Image.asset(
                                'assets/icons/money.png',
                                height: 15.h,
                                width: 15.h,
                              ),
                              SizedBox(width: 5.w),
                              Text(
                                formattedCoins,
                                style: GoogleFonts.outfit(
                                  color: const Color(0xFF451010),
                                  fontSize: 13.sp,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  SizedBox(height: 20.h),

                  // Button
                  _PopScaleButton(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: double.infinity,
                      height: 46.h,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444),
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                      child: Text(
                        'GOT IT',
                        style: GoogleFonts.outfit(
                          color: Colors.white,
                          fontSize: 14.5.sp,
                          fontWeight: FontWeight.w700,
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
    );
  }
}

// ---------------------------------------------------------------------------
// REDEEM RESULT VIEW (MATCHING USER SUCCESS POPUP MOCKUP)
// ---------------------------------------------------------------------------
class _RedeemResultView extends StatelessWidget {
  const _RedeemResultView({
    required this.isSuccess,
    this.isTaskIncomplete = false,
    this.isAutoPay = false,
    required this.message,
    required this.onContinue,
    this.onCompleteNow,
    this.userId,
    this.redeemCode,
    this.accountDetail,
    this.paymentMethodTitle,
    this.paymentMethodImage,
  });

  final bool isSuccess;
  final bool isTaskIncomplete;
  final bool isAutoPay;
  final String message;
  final VoidCallback onContinue;
  final VoidCallback? onCompleteNow;
  final String? userId;
  final String? redeemCode;
  final String? accountDetail;
  final String? paymentMethodTitle;
  final String? paymentMethodImage;

  @override
  Widget build(BuildContext context) {
    final titleLower = (paymentMethodTitle ?? '').toLowerCase();
    final bool isVoucher = titleLower.contains('gift') ||
        titleLower.contains('card') ||
        titleLower.contains('voucher') ||
        titleLower.contains('play') ||
        titleLower.contains('amazon') ||
        (redeemCode != null && redeemCode!.isNotEmpty);

    final hasCode = redeemCode != null &&
        redeemCode!.trim().isNotEmpty &&
        redeemCode!.trim().toLowerCase() != 'null' &&
        redeemCode!.toLowerCase() != 'n/a';
    final String cleanCode = hasCode ? redeemCode!.trim() : '';

    final bool isGooglePlay = titleLower.contains('google') ||
        titleLower.contains('play') ||
        cleanCode.startsWith('http');

    final bool isManualSuccess = isSuccess && !hasCode && !isAutoPay;

    final String mainTitle;
    if (isSuccess) {
      if (isManualSuccess) {
        mainTitle = 'Redeem Success';
      } else {
        mainTitle = isVoucher ? 'Voucher Purchased!' : 'Redeem Successful!';
      }
    } else if (isTaskIncomplete) {
      mainTitle = 'Task Inprogress';
    } else {
      mainTitle = 'Redeem Failed!';
    }

    Widget? customBody;
    String primaryButtonText;
    VoidCallback onPrimaryTap;

    if (isManualSuccess) {
      primaryButtonText = 'Done';
      onPrimaryTap = onContinue;
    } else if (isSuccess && cleanCode.isNotEmpty) {
      customBody = GestureDetector(
        onTap: () {
          Clipboard.setData(ClipboardData(text: cleanCode));
          HapticFeedback.lightImpact();

          if (isGooglePlay) {
            CustomToast.showToast(
              context,
              msg: 'Code Copied! Opening Google Play...',
            );
            LaunchUrl.inWeb(
              url: 'https://play.google.com/redeem?code=${Uri.encodeComponent(cleanCode)}',
              context: context,
            );
          } else {
            CustomToast.showToast(
              context,
              msg: 'copied-to-clipboard'.tr(),
            );
          }
        },
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.all(14.w),
          decoration: BoxDecoration(
            color: const Color(0xFFFAF6F0),
            borderRadius: BorderRadius.circular(18.r),
            border: Border.all(
              color: const Color(0xFFEDE6DA),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 32.w,
                    height: 32.w,
                    padding: EdgeInsets.all(5.w),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                    child: (paymentMethodImage != null && paymentMethodImage!.isNotEmpty)
                        ? InternetImage(
                            url: paymentMethodImage!,
                            fit: BoxFit.contain,
                          )
                        : Icon(
                            Icons.confirmation_number_rounded,
                            color: const Color(0xFF451010),
                            size: 16.sp,
                          ),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Text(
                      paymentMethodTitle ?? 'Voucher Code',
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF451010),
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                    decoration: BoxDecoration(
                      color: const Color(0xFF451010),
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.copy_rounded,
                          color: Colors.white,
                          size: 12.sp,
                        ),
                        SizedBox(width: 4.w),
                        Text(
                          isGooglePlay ? 'Copy & Redeem' : 'Copy',
                          style: GoogleFonts.outfit(
                            color: Colors.white,
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12.h),
              Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 11.h),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(13.r),
                  border: Border.all(
                    color: const Color(0xFFEDE6DA),
                    width: 1,
                  ),
                ),
                child: SelectableText(
                  cleanCode,
                  style: GoogleFonts.outfit(
                    color: const Color(0xFF451010),
                    fontSize: 15.5.sp,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      );
      primaryButtonText = 'Done';
      onPrimaryTap = onContinue;
    } else {
      primaryButtonText = isSuccess
          ? 'Done'
          : (isTaskIncomplete ? 'Complete Now' : 'Try Later');
      onPrimaryTap = (isTaskIncomplete && onCompleteNow != null)
          ? onCompleteNow!
          : onContinue;
    }

    final String? popupMessage;
    if (cleanCode.isNotEmpty) {
      popupMessage = null;
    } else if (isManualSuccess) {
      popupMessage =
          'Your redeem request has been successfully submitted. Please wait up to 24 hours.';
    } else if (message.isNotEmpty) {
      popupMessage = message;
    } else {
      popupMessage = isSuccess
          ? 'Your redeem request has been successfully submitted. Please wait up to 24 hours.'
          : 'The redeem couldn’t be completed. Please try again later.';
    }

    final Color bandColor = isTaskIncomplete
        ? const Color(0xFFFFF8E1)
        : (isSuccess ? const Color(0xFFE2F6EC) : const Color(0xFFFCE2E7));
    final Color accentColor = isTaskIncomplete
        ? const Color(0xFFD97706)
        : (isSuccess ? const Color(0xFF16A34A) : const Color(0xFFE11D48));
    final IconData statusIcon = isTaskIncomplete
        ? Icons.priority_high_rounded
        : (isSuccess ? Icons.check_rounded : Icons.close_rounded);
    final String popupTag = isTaskIncomplete
        ? 'Notice'
        : (isSuccess ? 'Congratulations' : 'Oops!');

    return Container(
      width: double.infinity,
      constraints: BoxConstraints(maxWidth: 350.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28.r),
        border: Border.all(
          color: const Color(0xFFEDE6DA),
          width: 1,
        ),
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
                // Top Pastel Status Hero Band
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(22.w, 28.h, 22.w, 20.h),
                  color: bandColor,
                  child: Column(
                    children: [
                      Container(
                        width: 68.w,
                        height: 68.w,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: accentColor.withValues(alpha: 0.18),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Container(
                            width: 48.w,
                            height: 48.w,
                            decoration: BoxDecoration(
                              color: accentColor,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              statusIcon,
                              color: Colors.white,
                              size: 28.sp,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: 12.h),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.5.h),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                        child: Text(
                          popupTag.toUpperCase(),
                          style: GoogleFonts.outfit(
                            color: accentColor,
                            fontSize: 10.sp,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                      SizedBox(height: 8.h),
                      Text(
                        mainTitle,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF451010),
                          fontSize: 21.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                ),

                // White Body + CTA
                Padding(
                  padding: EdgeInsets.fromLTRB(20.w, 18.h, 20.w, 20.h),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (popupMessage != null && popupMessage.isNotEmpty) ...[
                        Text(
                          popupMessage,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.outfit(
                            color: const Color(0xFF4B4A52),
                            fontSize: 13.5.sp,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                          ),
                        ),
                        SizedBox(height: 18.h),
                      ],
                      if (customBody != null) ...[
                        customBody,
                        SizedBox(height: 18.h),
                      ],
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          onPrimaryTap();
                        },
                        child: Container(
                          width: double.infinity,
                          height: 48.h,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFF451010),
                            borderRadius: BorderRadius.circular(16.r),
                          ),
                          child: Text(
                            primaryButtonText,
                            style: GoogleFonts.outfit(
                              color: Colors.white,
                              fontSize: 14.5.sp,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // Top Right Close Button
            Positioned(
              top: 12.h,
              right: 12.w,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  onContinue();
                },
                child: Container(
                  width: 30.w,
                  height: 30.w,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.9),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFEDE6DA),
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    size: 16.sp,
                    color: const Color(0xFF451010),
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

class _PopScaleButton extends StatefulWidget {
  const _PopScaleButton({
    required this.onTap,
    required this.child,
  });

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_PopScaleButton> createState() => _PopScaleButtonState();
}

class _PopScaleButtonState extends State<_PopScaleButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.94).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) {
        HapticFeedback.lightImpact();
        _controller.forward();
      },
      onTapUp: (_) {
        _controller.reverse();
        widget.onTap();
      },
      onTapCancel: () => _controller.reverse(),
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) => Transform.scale(
          scale: _scaleAnimation.value,
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// MANDATORY WITHDRAWAL ACCOUNT DETAILS POPUP (FIRST-TIME REDEMPTION)
// ---------------------------------------------------------------------------
class _WithdrawAccountDetailsPopup extends ConsumerStatefulWidget {
  const _WithdrawAccountDetailsPopup({
    required this.userId,
    required this.currentName,
  });

  final String userId;
  final String currentName;

  @override
  ConsumerState<_WithdrawAccountDetailsPopup> createState() => _WithdrawAccountDetailsPopupState();
}

class _WithdrawAccountDetailsPopupState extends ConsumerState<_WithdrawAccountDetailsPopup> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _mobileController;
  String _selectedGender = 'Male';
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentName);
    _mobileController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _mobileController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final String name = _nameController.text.trim();
    final String rawMobile = _mobileController.text.trim();

    if (name.isEmpty || name.length < 3) {
      CustomToast.showToast(context, msg: 'Please enter a valid name (at least 3 characters)');
      return;
    }

    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(rawMobile)) {
      CustomToast.showToast(context, msg: 'Please enter a valid 10-digit mobile number');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      final token = await user?.getIdToken() ?? '';
      final fullMobile = '+91$rawMobile';

      final detailsInput = {
        'name': name,
        'email': user?.email ?? '',
        'photoUrl': user?.photoURL ?? '',
        'mobileNo': fullMobile,
        'gender': _selectedGender,
        'country': 'IN',
        'deviceId': SplashService.deviceId,
        'gaid': SplashService.gaid,
      };

      final res = await SecurityService.post(
        AppConst.saveUserDetailsApi,
        userId: widget.userId,
        deviceId: SplashService.deviceId,
        token: token,
        body: detailsInput,
      ).timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        LocalStorage.setUserMobile(fullMobile);
        RedeemRequest._mobileCheckedUserId = widget.userId;
        ref.invalidate(DashboardService.userDataProvider(widget.userId));
        if (mounted) {
          Navigator.of(context).pop(true);
        }
      } else {
        if (mounted) {
          CustomToast.showToast(context, msg: 'Failed to save account details. Please try again.');
        }
      }
    } catch (e) {
      if (mounted) {
        CustomToast.showToast(context, msg: 'Network error. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(maxWidth: 360.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28.r),
        border: Border.all(
          color: const Color(0xFFEDE6DA),
          width: 1,
        ),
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
            // Soft warm yellow top band accent
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 92.h,
              child: Container(
                color: const Color(0xFFFFF8E1),
              ),
            ),

            Padding(
              padding: EdgeInsets.fromLTRB(22.w, 22.h, 22.w, 22.h),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Icon & Title
                    Row(
                      children: [
                        Container(
                          width: 46.w,
                          height: 46.w,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFCC00),
                            borderRadius: BorderRadius.circular(15.r),
                          ),
                          child: Icon(
                            Icons.verified_user_rounded,
                            color: const Color(0xFF451010),
                            size: 24.sp,
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Account Verification',
                                style: GoogleFonts.outfit(
                                  color: const Color(0xFF451010),
                                  fontSize: 18.5.sp,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              SizedBox(height: 2.h),
                              Text(
                                'Required once to enable payouts',
                                style: GoogleFonts.outfit(
                                  color: const Color(0xFF6B6A75),
                                  fontSize: 12.sp,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: 28.w),
                      ],
                    ),

                    SizedBox(height: 24.h),

                    // 1. Full Name Label & Field
                    Text(
                      'FULL NAME',
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF64748B),
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                    SizedBox(height: 6.h),
                    TextFormField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF451010),
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Enter your full name',
                        hintStyle: GoogleFonts.outfit(
                          color: const Color(0xFF94A3B8),
                          fontSize: 13.sp,
                        ),
                        prefixIcon: Icon(
                          Icons.person_outline_rounded,
                          color: const Color(0xFFD97706),
                          size: 19.sp,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFFAF6F0),
                        contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 13.h),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14.r),
                          borderSide: const BorderSide(color: Color(0xFFEDE6DA), width: 1),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14.r),
                          borderSide: const BorderSide(color: Color(0xFFEDE6DA), width: 1),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14.r),
                          borderSide: const BorderSide(color: Color(0xFF451010), width: 1.4),
                        ),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'Name is required';
                        if (val.trim().length < 3) return 'Name must be at least 3 characters';
                        return null;
                      },
                    ),

                    SizedBox(height: 14.h),

                    // 2. Mobile Number Label & Field
                    Text(
                      'MOBILE NUMBER',
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF64748B),
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                    SizedBox(height: 6.h),
                    TextFormField(
                      controller: _mobileController,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF451010),
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.0,
                      ),
                      decoration: InputDecoration(
                        hintText: '10-digit mobile number',
                        hintStyle: GoogleFonts.outfit(
                          color: const Color(0xFF94A3B8),
                          fontSize: 13.sp,
                          letterSpacing: 0,
                        ),
                        prefixIcon: Container(
                          padding: EdgeInsets.symmetric(horizontal: 12.w),
                          margin: EdgeInsets.only(right: 8.w),
                          decoration: const BoxDecoration(
                            border: Border(
                              right: BorderSide(color: Color(0xFFEDE6DA), width: 1),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '🇮🇳 +91',
                                style: GoogleFonts.outfit(
                                  color: const Color(0xFF451010),
                                  fontSize: 13.5.sp,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        filled: true,
                        fillColor: const Color(0xFFFAF6F0),
                        contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 13.h),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14.r),
                          borderSide: const BorderSide(color: Color(0xFFEDE6DA), width: 1),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14.r),
                          borderSide: const BorderSide(color: Color(0xFFEDE6DA), width: 1),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14.r),
                          borderSide: const BorderSide(color: Color(0xFF451010), width: 1.4),
                        ),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'Mobile number is required';
                        if (!RegExp(r'^[6-9]\d{9}$').hasMatch(val.trim())) {
                          return 'Enter valid 10-digit number';
                        }
                        return null;
                      },
                    ),

                    SizedBox(height: 14.h),

                    // 3. Gender Label & Selector
                    Text(
                      'GENDER',
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF64748B),
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Row(
                      children: [
                        _buildGenderChip('Male', Icons.male_rounded),
                        SizedBox(width: 12.w),
                        _buildGenderChip('Female', Icons.female_rounded),
                      ],
                    ),

                    SizedBox(height: 22.h),

                    // 4. Save & Continue Button
                    GestureDetector(
                      onTap: _isLoading ? null : _submit,
                      child: Container(
                        width: double.infinity,
                        height: 50.h,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFF451010),
                          borderRadius: BorderRadius.circular(16.r),
                        ),
                        child: _isLoading
                            ? SizedBox(
                                width: 22.w,
                                height: 22.w,
                                child: const CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    'Save Details',
                                    style: GoogleFonts.outfit(
                                      color: Colors.white,
                                      fontSize: 14.5.sp,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.1,
                                    ),
                                  ),
                                  SizedBox(width: 6.w),
                                  Icon(
                                    Icons.arrow_forward_rounded,
                                    color: Colors.white,
                                    size: 17.sp,
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Top Right Close Button
            Positioned(
              top: 12.h,
              right: 12.w,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.of(context).pop(false);
                },
                child: Container(
                  width: 32.w,
                  height: 32.w,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.85),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFEDE6DA),
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    size: 17.sp,
                    color: const Color(0xFF451010),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGenderChip(String label, IconData icon) {
    final isSelected = _selectedGender == label;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _selectedGender = label);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.symmetric(vertical: 11.h),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFFFFF8E1) : const Color(0xFFFAF6F0),
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(
              color: isSelected ? const Color(0xFF451010) : const Color(0xFFEDE6DA),
              width: isSelected ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18.sp,
                color: isSelected ? const Color(0xFF451010) : const Color(0xFF6B6A75),
              ),
              SizedBox(width: 6.w),
              Text(
                label,
                style: GoogleFonts.outfit(
                  color: isSelected ? const Color(0xFF451010) : const Color(0xFF6B6A75),
                  fontSize: 13.sp,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _resolveTaskKey(String? rawKey, String? message) {
  final k = (rawKey ?? '').trim().toLowerCase();
  if (k.isNotEmpty) return k;

  final msg = (message ?? '').toLowerCase();
  if (msg.contains('super offer')) return 'super_offer';
  if (msg.contains('daily challenge')) return 'daily_challenge';
  if (msg.contains('daily task')) return 'daily_task';
  if (msg.contains('battle')) return 'battle_arena';
  if (msg.contains('read')) return 'read_and_earn';
  if (msg.contains('watch') || msg.contains('video')) return 'watch_earn';
  if (msg.contains('play game')) return 'play_games';
  if (msg.contains('arrow') || msg.contains('wave') || msg.contains('diamond') || msg.contains('catch')) return 'arrow_wave';
  if (msg.contains('giveaway')) return 'giveaway';
  if (msg.contains('offerwall')) return 'offerwall';
  if (msg.contains('survey')) return 'survey';
  if (msg.contains('check-in') || msg.contains('checkin') || msg.contains('streak')) return 'daily_checkin';
  return '';
}

void _openPrerequisiteScreen({
  required BuildContext context,
  required StackRouter router,
  required String taskKey,
  required String userId,
  String? country,
}) {
  final email = FirebaseAuth.instance.currentUser?.email ??
      (DashboardService.cachedUser?.email ?? '');
  final cleanCountry = (country != null && country.trim().isNotEmpty) ? country.trim() : 'IN';
  final key = taskKey.trim().toLowerCase();

  switch (key) {
    case 'super_offer':
    case 'super_offer_unlock':
    case 'super_offer_step1':
    case 'super_offer_all_steps':
      router.push(SuperOfferScreenRoute(userId: userId));
      break;
    case 'daily_challenge':
      router.push(const DailyChallengeScreenRoute());
      break;
    case 'daily_task':
    case 'daily_tasks':
      router.push(DailyTaskScreenRoute(
        userId: userId,
        email: email,
        country: cleanCountry,
      ));
      break;
    case 'battle_arena':
      router.push(BattleArenaScreenRoute(userId: userId, email: email));
      break;
    case 'read_and_earn':
    case 'read_earn':
      router.push(ReadTskScreenRoute(userId: userId));
      break;
    case 'watch_earn':
    case 'watch_video':
      router.push(WatchVideoScreenRoute(
        userId: userId,
        email: email,
        country: cleanCountry,
      ));
      break;
    case 'play_games':
      router.push(PlayGamesScreenRoute(userId: userId));
      break;
    case 'arrow_wave':
    case 'diamond_catch': {
      final config = SplashService.superOfferConfig;
      router.push(
        ArrowWaveScreenRoute(
          userId: userId,
          installGems: (config['installGems'] as num?)?.toInt() ?? 2,
          gameGems: (config['gameGems'] as num?)?.toInt() ?? 1,
          dailyGemsForInstall: (config['dailyGemsForInstall'] as num?)?.toInt() ?? 10,
          gemsRequired: (config['gemsRequired'] is num)
              ? (config['gemsRequired'] as num).toInt()
              : (int.tryParse(config['gemsRequired']?.toString().split(',').first.trim() ?? '') ?? 0),
        ),
      );
      break;
    }
    case 'giveaway':
      router.push(GiveawayScreenRoute(userId: userId));
      break;
    case 'offerwall':
    case 'offerwalls': {
      final taskOffers = OfferwallManager.getOffersByCategory(category: OfferwallCategory.task);
      final surveyOffers = OfferwallManager.getOffersByCategory(category: OfferwallCategory.survey);
      final allOffers = [...taskOffers, ...surveyOffers];
      router.push(
        OfferwallScreenRoute(
          userId: userId,
          email: email,
          title: 'Offerwall Partners',
          offerwallList: allOffers.isNotEmpty ? allOffers : taskOffers,
        ),
      );
      break;
    }
    case 'survey':
    case 'surveys': {
      final surveyOffers = OfferwallManager.getOffersByCategory(category: OfferwallCategory.survey);
      router.push(
        OfferwallScreenRoute(
          userId: userId,
          email: email,
          title: 'Surveys & Research',
          offerwallList: surveyOffers,
        ),
      );
      break;
    }
    case 'daily_checkin':
    case 'checkin':
    case 'daily_streak':
    case 'streak':
      if (context.mounted) {
        final userData = DashboardService.cachedUser;
        DailyCheckInPopup.show(
          context: context,
          userId: userId,
          streak: userData?.streak ?? 0,
          streakClaimed: userData?.streakClaimed ?? false,
        );
      }
      break;
    default:
      router.push(const DailyChallengeScreenRoute());
      break;
  }
}
