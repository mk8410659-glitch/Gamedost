// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';

import 'package:auto_route/auto_route.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:http/http.dart' as http;


import '../../../../services/launch_url.dart';
import '../../../../services/security_service.dart';
import '../../../../utils/constant/constant.dart';
import '../../../../utils/routes/routes_import.gr.dart';
import '../../../../utils/helper/helper.dart';
import '../../../../widgets/common/custom_toast.dart';
import '../../../../widgets/common/custom_status_popup.dart';
import '../../../../widgets/common/internet_image.dart';
import '../../../b_splash_stage/splash_service.dart';
import '../../../d_authentication_stage/authentication_service.dart';
import '../a_home/wallet/model/redeem_history_model.dart';
import '../a_home/wallet/provider/redeem_history_provider.dart';

class ProfileBody extends HookConsumerWidget {
  const ProfileBody({
    super.key,
    required this.coins,
    required this.gems,
    required this.email,
    required this.name,
    required this.userId,
    required this.photoUrl,
    required this.referralCode,
    this.currentIndex,
  });

  final String userId;
  final String email;
  final String name;
  final double coins;
  final int gems;
  final String photoUrl;
  final String referralCode;
  final ValueNotifier<int>? currentIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topPadding = MediaQuery.of(context).padding.top;
    final displayName = name.isNotEmpty ? name : 'Guest User';
    final displayEmail = email.isNotEmpty ? email : 'Guest Account';

    // Fetch user's total successful redeems only (failed/pending are excluded) to determine their badge tier
    final redeemHistoryAsync = ref.watch(payoutHistoryProvider(userId));
    final int redeemCount = redeemHistoryAsync.value
            ?.where((p) => p.status == PayoutStatus.successful)
            .length ??
        0;
    final badge = ProfileBadgeHelper.getBadge(redeemCount);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFFAF6F0),
        body: Stack(
          children: [
            // 1. Solid White Background
            Positioned.fill(
              child: Container(
                color: Colors.white,
              ),
            ),

            // 2. Main Scrollable Content
            Positioned.fill(
              child: SafeArea(
                bottom: false,
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.symmetric(horizontal: 18.w),
                  child: Column(
                    children: [
                      SizedBox(height: topPadding > 0 ? topPadding + 36.h : 48.h),

                      // -------------------------------------------------------------
                      // 1. TOP EXECUTIVE PROFILE CARD (MATCHING USER MOCKUP 1-TO-1)
                      // -------------------------------------------------------------
                      SizedBox(
                        width: double.infinity,
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.topCenter,
                          children: [
                            // Main Dark Maroon + Golden Waves Profile Card
                            Container(
                              width: double.infinity,
                              margin: EdgeInsets.only(top: 44.w),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF631818),
                                    Color(0xFF451010),
                                  ],
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                ),
                                borderRadius: BorderRadius.circular(28.r),
                                border: Border.all(
                                  color: const Color(0xFFFFCC00),
                                  width: 1.8,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF451010).withValues(alpha: 0.22),
                                    blurRadius: 18,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(26.r),
                                child: Stack(
                                  children: [
                                    // Smooth Decorative Golden Waves at the Top
                                    Positioned(
                                      top: 0,
                                      left: 0,
                                      right: 0,
                                      height: 92.h,
                                      child: CustomPaint(
                                        painter: const _ProfileCardGoldenWavesPainter(),
                                      ),
                                    ),
                                    Padding(
                                      padding: EdgeInsets.fromLTRB(16.w, 54.w, 16.w, 14.w),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          // User Display Name & Email Header
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      displayName,
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: GoogleFonts.outfit(
                                                        color: Colors.white,
                                                        fontSize: 19.sp,
                                                        fontWeight: FontWeight.w800,
                                                        letterSpacing: -0.3,
                                                      ),
                                                    ),
                                                    SizedBox(height: 2.h),
                                                    Text(
                                                      displayEmail,
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: GoogleFonts.outfit(
                                                        color: Colors.white.withValues(alpha: 0.80),
                                                        fontSize: 12.sp,
                                                        fontWeight: FontWeight.w500,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),

                                              SizedBox(width: 8.w),

                                              // User ID Pill (Tap to Copy)
                                              GestureDetector(
                                                onTap: () {
                                                  HapticFeedback.lightImpact();
                                                  Clipboard.setData(ClipboardData(text: userId));
                                                  CustomToast.showToast(context, msg: 'copied-to-clipboard');
                                                },
                                                child: Container(
                                                  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white.withValues(alpha: 0.92),
                                                    borderRadius: BorderRadius.circular(14.r),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        'ID: ',
                                                        style: GoogleFonts.outfit(
                                                          color: const Color(0xFF451010).withValues(alpha: 0.72),
                                                          fontSize: 11.sp,
                                                          fontWeight: FontWeight.w500,
                                                        ),
                                                      ),
                                                      Text(
                                                        userId.length > 8 ? '${userId.substring(0, 8)}...' : userId,
                                                        style: GoogleFonts.outfit(
                                                          color: const Color(0xFF451010),
                                                          fontSize: 11.sp,
                                                          fontWeight: FontWeight.w700,
                                                        ),
                                                      ),
                                                      SizedBox(width: 4.w),
                                                      Icon(
                                                        Icons.copy_rounded,
                                                        color: const Color(0xFF451010),
                                                        size: 11.sp,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),

                                          SizedBox(height: 16.h),

                                          // 3-Column White Stats Panel (Total Coins | Total Gems | Badge Tier)
                                          Container(
                                            padding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 6.w),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius: BorderRadius.circular(20.r),
                                              border: Border.all(
                                                color: const Color(0xFFFFCC00),
                                                width: 1.6,
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                // 1. Total Coins
                                                Expanded(
                                                  child: GestureDetector(
                                                    onTap: () => AutoRouter.of(context).push(
                                                      RedeemScreenRoute(
                                                        userId: userId,
                                                        country: '',
                                                        isGuest: false,
                                                      ),
                                                    ),
                                                    child: Column(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Row(
                                                          mainAxisAlignment: MainAxisAlignment.center,
                                                          children: [
                                                            Image.asset(
                                                              'assets/icons/money.png',
                                                              width: 20.w,
                                                              height: 20.w,
                                                              fit: BoxFit.contain,
                                                            ),
                                                            SizedBox(width: 5.w),
                                                            Flexible(
                                                              child: Text(
                                                                coins.formatK(),
                                                                style: GoogleFonts.outfit(
                                                                  color: const Color(0xFF451010),
                                                                  fontSize: 16.sp,
                                                                  fontWeight: FontWeight.w900,
                                                                  letterSpacing: -0.3,
                                                                ),
                                                                maxLines: 1,
                                                                overflow: TextOverflow.ellipsis,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        SizedBox(height: 2.h),
                                                        Text(
                                                          'Total Coins',
                                                          textAlign: TextAlign.center,
                                                          style: GoogleFonts.outfit(
                                                            color: const Color(0xFF64748B),
                                                            fontSize: 11.sp,
                                                            fontWeight: FontWeight.w500,
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),

                                                // Vertical Divider 1
                                                Container(
                                                  height: 28.h,
                                                  width: 1.2,
                                                  color: const Color(0xFFE2E8F0),
                                                ),

                                                // 2. Total Gems
                                                Expanded(
                                                  child: GestureDetector(
                                                    onTap: () => AutoRouter.of(context).push(
                                                      SuperOfferScreenRoute(userId: userId),
                                                    ),
                                                    child: Column(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Row(
                                                          mainAxisAlignment: MainAxisAlignment.center,
                                                          children: [
                                                            Image.asset(
                                                              'assets/icons/gem (1).png',
                                                              width: 19.w,
                                                              height: 19.w,
                                                              fit: BoxFit.contain,
                                                            ),
                                                            SizedBox(width: 5.w),
                                                            Flexible(
                                                              child: Text(
                                                                '$gems',
                                                                style: GoogleFonts.outfit(
                                                                  color: const Color(0xFF451010),
                                                                  fontSize: 16.sp,
                                                                  fontWeight: FontWeight.w900,
                                                                  letterSpacing: -0.3,
                                                                ),
                                                                maxLines: 1,
                                                                overflow: TextOverflow.ellipsis,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        SizedBox(height: 2.h),
                                                        Text(
                                                          'Total Gems',
                                                          textAlign: TextAlign.center,
                                                          style: GoogleFonts.outfit(
                                                            color: const Color(0xFF64748B),
                                                            fontSize: 11.sp,
                                                            fontWeight: FontWeight.w500,
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),

                                                // Vertical Divider 2
                                                Container(
                                                  height: 28.h,
                                                  width: 1.2,
                                                  color: const Color(0xFFE2E8F0),
                                                ),

                                                // 3. Badge Tier (Interactive)
                                                Expanded(
                                                  child: GestureDetector(
                                                    onTap: () {
                                                      HapticFeedback.lightImpact();
                                                      Navigator.of(context).push(
                                                        MaterialPageRoute(
                                                          builder: (_) => _BadgeTiersScreen(
                                                            currentBadge: badge,
                                                            redeemCount: redeemCount,
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                    child: Column(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Row(
                                                          mainAxisAlignment: MainAxisAlignment.center,
                                                          children: [
                                                            Image.asset(
                                                              badge.iconPath,
                                                              width: 20.w,
                                                              height: 20.w,
                                                              fit: BoxFit.contain,
                                                              errorBuilder: (_, __, ___) => Image.asset(
                                                                'assets/icons/coin (1).png',
                                                                width: 20.w,
                                                                height: 20.w,
                                                                fit: BoxFit.contain,
                                                              ),
                                                            ),
                                                            SizedBox(width: 5.w),
                                                            Flexible(
                                                              child: Text(
                                                                badge.title,
                                                                style: GoogleFonts.outfit(
                                                                  color: const Color(0xFF451010),
                                                                  fontSize: 15.sp,
                                                                  fontWeight: FontWeight.w900,
                                                                  letterSpacing: -0.2,
                                                                ),
                                                                maxLines: 1,
                                                                overflow: TextOverflow.ellipsis,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        SizedBox(height: 2.h),
                                                        Text(
                                                          'Badge Tier',
                                                          textAlign: TextAlign.center,
                                                          style: GoogleFonts.outfit(
                                                            color: const Color(0xFF64748B),
                                                            fontSize: 11.sp,
                                                            fontWeight: FontWeight.w500,
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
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
                                  ],
                                ),
                              ),
                            ),

                            // Top Centered Overlapping Avatar with Thick Golden Ring
                            Positioned(
                              top: 0,
                              child: SizedBox(
                                width: 92.w,
                                height: 92.w,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Container(
                                      width: 88.w,
                                      height: 88.w,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: const Color(0xFF6D28D9),
                                        border: Border.all(
                                          color: const Color(0xFFFFCC00),
                                          width: 3.5.w,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFF451010).withValues(alpha: 0.25),
                                            blurRadius: 16,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: ClipOval(
                                        child: photoUrl.isNotEmpty
                                            ? AvatarInternetImage(
                                                url: photoUrl,
                                                size: 80.w,
                                                borderWidth: 0,
                                                borderColor: Colors.transparent,
                                              )
                                            : Center(
                                                child: Text(
                                                  displayName.trim().isNotEmpty
                                                      ? displayName.trim()[0].toUpperCase()
                                                      : 'G',
                                                  style: GoogleFonts.outfit(
                                                    color: Colors.white,
                                                    fontSize: 34.sp,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ),

                                    // Google Icon Badge (Bottom-Right)
                                    Positioned(
                                      right: 2.w,
                                      bottom: 2.h,
                                      child: Container(
                                        width: 26.w,
                                        height: 26.w,
                                        padding: EdgeInsets.all(4.5.w),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.white,
                                          border: Border.all(
                                            color: const Color(0xFFF1F5F9),
                                            width: 1.2,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFF0F172A).withValues(alpha: 0.12),
                                              blurRadius: 6,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: Image.asset(
                                          'assets/icons/google.png',
                                          fit: BoxFit.contain,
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

                      SizedBox(height: 14.h),

                      // Golden Yellow Promo Code Banner (Matching Screenshot 1-to-1)
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFFFFE15A),
                              Color(0xFFFFCC00),
                            ],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                          ),
                          borderRadius: BorderRadius.circular(20.r),
                          border: Border.all(
                            color: const Color(0xFFF59E0B),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFEAB308).withValues(alpha: 0.22),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            // Left Tilted Dark Maroon Ticket Icon
                            Transform.rotate(
                              angle: -0.14,
                              child: Container(
                                width: 38.w,
                                height: 30.h,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF451010),
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                child: Icon(
                                  Icons.confirmation_number_rounded,
                                  color: const Color(0xFFFFCC00),
                                  size: 18.sp,
                                ),
                              ),
                            ),
                            SizedBox(width: 10.w),

                            // Center Column
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Have a Promo Code?',
                                    style: GoogleFonts.outfit(
                                      color: const Color(0xFF451010),
                                      fontSize: 13.5.sp,
                                      fontWeight: FontWeight.w800,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  SizedBox(height: 1.h),
                                  Text(
                                    'Unlock exciting rewards',
                                    style: GoogleFonts.outfit(
                                      color: const Color(0xFF451010),
                                      fontSize: 10.5.sp,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),

                            SizedBox(width: 6.w),

                            // Right Dark Maroon Pill Button "Apply Code"
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                AutoRouter.of(context).push(const PromoCodeScreenRoute());
                              },
                              child: Container(
                                padding: EdgeInsets.symmetric(horizontal: 13.w, vertical: 8.h),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF451010),
                                  borderRadius: BorderRadius.circular(20.r),
                                ),
                                child: Text(
                                  'Apply Code',
                                  style: GoogleFonts.outfit(
                                    color: Colors.white,
                                    fontSize: 11.5.sp,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      SizedBox(height: 20.h),

                      // -------------------------------------------------------------
                      // 2. SECTION 1: OPTIONS
                      // -------------------------------------------------------------


                      _buildModernMenuTile(
                        icon: Icons.card_giftcard_rounded,
                        title: 'Redeem',
                        onTap: () => AutoRouter.of(context).push(
                          RedeemScreenRoute(
                            userId: userId,
                            country: '',
                            isGuest: false,
                          ),
                        ),
                      ),
                      _buildModernMenuTile(
                        icon: Icons.receipt_long_rounded,
                        title: 'History',
                        onTap: () => AutoRouter.of(context).push(
                          RedeemHistoryScreenRoute(userId: userId),
                        ),
                      ),
                      _buildModernMenuTile(
                        icon: Icons.history_rounded,
                        title: 'Task History',
                        onTap: () => AutoRouter.of(context).push(
                          TaskHistoryScreenRoute(userId: userId),
                        ),
                      ),
                      _buildModernMenuTile(
                        icon: Icons.language_rounded,
                        title: 'App Language',
                        onTap: () => AutoRouter.of(context).push(
                          const ChangeLanguageScreenRoute(),
                        ),
                      ),



                      SizedBox(height: 20.h),

                      // -------------------------------------------------------------
                      // 3. SECTION 2: SUPPORT & HELP
                      // -------------------------------------------------------------
                      _buildSectionHeader(
                        title: 'SUPPORT & HELP',
                        icon: Icons.support_agent_rounded,
                      ),
                      SizedBox(height: 10.h),

                      if (!SplashService.isScreenHidden('contactSupport'))
                        _buildModernMenuTile(
                          icon: Icons.headphones_rounded,
                          title: 'Help & Support',
                          onTap: () {
                            if (!SplashService.isScreenEnabled('contactSupport')) {
                              CustomStatusPopup.showComingSoon(
                                context: context,
                                title: 'Help & Support Coming Soon!',
                                message: 'Help & Support feature is currently under active development and will be available very soon.',
                              );
                              return;
                            }
                            AutoRouter.of(context).push(
                              ContactSupportScreenRoute(
                                userId: userId,
                                email: email,
                              ),
                            );
                          },
                        ),
                      if (!SplashService.isScreenHidden('serviceRequest'))
                        _buildModernMenuTile(
                          icon: Icons.design_services_rounded,
                          title: 'Service Requests',
                          onTap: () {
                            if (!SplashService.isScreenEnabled('serviceRequest')) {
                              CustomStatusPopup.showComingSoon(
                                context: context,
                                title: 'Service Requests Coming Soon!',
                                message: 'Service Requests feature is currently under active development and will be available very soon.',
                              );
                              return;
                            }
                            AutoRouter.of(context).push(
                              ServicesScreenRoute(
                                userId: userId,
                                email: email,
                              ),
                            );
                          },
                        ),
                      _buildModernMenuTile(
                        icon: Icons.menu_book_rounded,
                        title: 'How To Use',
                        onTap: () => AutoRouter.of(context).push(
                          const HowToUseScreenRoute(),
                        ),
                      ),

                      _buildModernMenuTile(
                        icon: Icons.description_rounded,
                        title: 'Terms & Conditions',
                        onTap: () => LaunchUrl.inWeb(
                          url: SplashService.urlConfig.termsOfService,
                          context: context,
                        ),
                      ),
                      _buildModernMenuTile(
                        icon: Icons.security_rounded,
                        title: 'Privacy Policy',
                        onTap: () => LaunchUrl.inWeb(
                          url: SplashService.urlConfig.privacyPolicy,
                          context: context,
                        ),
                      ),

                      SizedBox(height: 20.h),

                      // -------------------------------------------------------------
                      // 4. SECTION 3: ACCOUNT ACTIONS
                      // -------------------------------------------------------------
                      _buildSectionHeader(
                        title: 'ACCOUNT ACTIONS',
                        icon: Icons.manage_accounts_rounded,
                      ),
                      SizedBox(height: 10.h),

                      _buildModernMenuTile(
                        icon: Icons.logout_rounded,
                        title: 'Logout',
                        onTap: () async {
                          final bool confirmed = await CustomStatusPopup.showConfirmLogout(context: context);
                          if (confirmed && context.mounted) {
                            await AuthenticationService.signOut(context);
                          }
                        },
                      ),
                      _buildModernMenuTile(
                        icon: Icons.delete_outline_rounded,
                        title: 'Delete Account',
                        onTap: () async {
                          final bool confirmed = await CustomStatusPopup.showConfirmDeleteAccount(context: context);
                          if (confirmed) {
                            try {
                              final firebaseUser = FirebaseAuth.instance.currentUser;
                              final token = await firebaseUser?.getIdToken() ?? '';
                              final deleteInput = {
                                'userId': firebaseUser?.uid ?? '',
                              };

                              await http.post(
                                Uri.parse('${AppConst.serverBaseUrl}/api/user/delete-account'),
                                headers: {
                                  'Content-Type': 'application/json',
                                  'Authorization': 'Bearer $token',
                                  'user-id': firebaseUser?.uid ?? '',
                                  'device-id': SplashService.deviceId,
                                },
                                body: jsonEncode({
                                  'payload': SecurityService.encryptPayload(
                                    deleteInput,
                                    userId: firebaseUser?.uid ?? '',
                                    deviceId: SplashService.deviceId,
                                  ),
                                }),
                              );

                              if (!context.mounted) return;
                              await AuthenticationService.signOut(context);

                              if (!context.mounted) return;
                              CustomToast.showToast(context, msg: 'account-deletion-success');
                            } catch (e) {
                              if (!context.mounted) return;
                              CustomToast.showToast(context, msg: 'account-deletion-failed');
                            }
                          }
                        },
                      ),

                      SizedBox(height: 110.h),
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

  // -------------------------------------------------------------
  // SECTION HEADER
  // -------------------------------------------------------------
  Widget _buildSectionHeader({
    required String title,
    required IconData icon,
  }) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(left: 4.w),
        child: Row(
          children: [
            Container(
              width: 24.w,
              height: 24.w,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Color(0xFFFFF0B8),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: const Color(0xFF451010), size: 13.sp),
            ),
            SizedBox(width: 8.w),
            Text(
              title,
              style: GoogleFonts.outfit(
                color: const Color(0xFF451010),
                fontSize: 13.sp,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // MENU ITEM (UNIFIED WARM CREAM CARD MATCHING HOME UI)
  // -------------------------------------------------------------
  Widget _buildModernMenuTile({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: 10.h),
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          height: 58.h,
          padding: EdgeInsets.symmetric(horizontal: 14.w),
          decoration: BoxDecoration(
            color: const Color(0xFFFAF6F0),
            borderRadius: BorderRadius.circular(20.r),
            border: Border.all(
              color: const Color(0xFFEDE6DA),
              width: 1.0,
            ),
          ),
          child: Row(
            children: [
              // Left Soft White Circular Icon Badge
              Container(
                width: 38.w,
                height: 38.w,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(13.r),
                ),
                child: Icon(
                  icon,
                  color: const Color(0xFF451010),
                  size: 19.sp,
                ),
              ),

              SizedBox(width: 14.w),

              // Middle Title
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.outfit(
                    color: const Color(0xFF451010),
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              SizedBox(width: 8.w),

              // Right Dark Circular Chevron Button (Matches Home cards)
              Container(
                width: 28.w,
                height: 28.w,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFF451010),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white,
                  size: 18.sp,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// BADGE MODEL & TIER HELPER (BRONZE, SILVER, GOLD, PLATINUM, DIAMOND)
// -------------------------------------------------------------
class ProfileBadgeInfo {
  final String title;
  final String iconPath;
  final int minRedeems;
  final int nextTarget;
  final String description;
  final Color glowColor;

  const ProfileBadgeInfo({
    required this.title,
    required this.iconPath,
    required this.minRedeems,
    required this.nextTarget,
    required this.description,
    required this.glowColor,
  });
}

class ProfileBadgeHelper {
  static const List<ProfileBadgeInfo> allTiers = [
    ProfileBadgeInfo(
      title: 'Bronze',
      iconPath: 'assets/icons/coin (1).png',
      minRedeems: 0,
      nextTarget: 5,
      description: 'Starting Badge (0 - 4 Redeems)',
      glowColor: Color(0xFFCD7F32),
    ),
    ProfileBadgeInfo(
      title: 'Silver',
      iconPath: 'assets/icons/silver.png',
      minRedeems: 5,
      nextTarget: 10,
      description: 'Active Member (5 - 9 Redeems)',
      glowColor: Color(0xFFCBD5E1),
    ),
    ProfileBadgeInfo(
      title: 'Gold',
      iconPath: 'assets/icons/gold.png',
      minRedeems: 10,
      nextTarget: 20,
      description: 'Pro Member (10 - 19 Redeems)',
      glowColor: Color(0xFFFBBF24),
    ),
    ProfileBadgeInfo(
      title: 'Platinum',
      iconPath: 'assets/icons/platinum.png',
      minRedeems: 20,
      nextTarget: 50,
      description: 'Master Member (20 - 49 Redeems)',
      glowColor: Color(0xFFE2E8F0),
    ),
    ProfileBadgeInfo(
      title: 'Diamond',
      iconPath: 'assets/icons/diamond.png',
      minRedeems: 50,
      nextTarget: 50,
      description: 'Elite Top Tier (50+ Redeems)',
      glowColor: Color(0xFF38BDF8),
    ),
  ];

  static ProfileBadgeInfo getBadge(int redeemCount) {
    if (redeemCount >= 50) {
      return allTiers[4]; // Diamond
    } else if (redeemCount >= 20) {
      return allTiers[3]; // Platinum
    } else if (redeemCount >= 10) {
      return allTiers[2]; // Gold
    } else if (redeemCount >= 5) {
      return allTiers[1]; // Silver
    } else {
      return allTiers[0]; // Bronze
    }
  }
}

// -------------------------------------------------------------
// BADGE TIERS FULL SCREEN (WARM PASTEL ORGANIC THEME)
// -------------------------------------------------------------
class _BadgeTiersScreen extends StatelessWidget {
  final ProfileBadgeInfo currentBadge;
  final int redeemCount;

  const _BadgeTiersScreen({
    required this.currentBadge,
    required this.redeemCount,
  });

  @override
  Widget build(BuildContext context) {
    final bool isMaxTier = currentBadge.title == 'Diamond';
    final int remaining = currentBadge.nextTarget - redeemCount > 0
        ? currentBadge.nextTarget - redeemCount
        : 0;
    final int span = currentBadge.nextTarget - currentBadge.minRedeems;
    final double progress = isMaxTier
        ? 1.0
        : (span > 0
            ? ((redeemCount - currentBadge.minRedeems) / span).clamp(0.0, 1.0)
            : 0.0);

    return Scaffold(
      backgroundColor: const Color(0xFFFAF6F0),
      body: Column(
        children: [
          // Full-bleed butter-yellow hero header
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Color(0xFFFFF8E1),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 34.h),
                child: Column(
                  children: [
                    // Top bar
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            Navigator.of(context).pop();
                          },
                          child: Container(
                            width: 42.w,
                            height: 42.w,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14.r),
                              border: Border.all(
                                color: const Color(0xFFFFCC00),
                                width: 1.2,
                              ),
                            ),
                            alignment: Alignment.center,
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
                              'Badge Tiers',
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

                    // Current badge emblem
                    Container(
                      width: 86.w,
                      height: 86.w,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(color: Colors.white, width: 4),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF451010).withValues(alpha: 0.08),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Image.asset(
                        currentBadge.iconPath,
                        width: 56.w,
                        height: 56.w,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Image.asset(
                          'assets/icons/coin (1).png',
                          width: 56.w,
                          height: 56.w,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    SizedBox(height: 12.h),

                    // Badge title + ACTIVE pill
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${currentBadge.title} Badge',
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF451010),
                            fontSize: 20.sp,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(width: 8.w),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 9.w,
                            vertical: 3.h,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF451010),
                            borderRadius: BorderRadius.circular(20.r),
                          ),
                          child: Text(
                            'ACTIVE',
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFFFFCC00),
                              fontSize: 9.5.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 14.h),

                    // Compact white progress card
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.symmetric(
                        horizontal: 16.w,
                        vertical: 13.h,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18.r),
                        border: Border.all(
                          color: const Color(0xFFFFCC00),
                          width: 1.2,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Successful Redeems',
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF6B6A75),
                                  fontSize: 12.sp,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                isMaxTier
                                    ? '$redeemCount (Max)'
                                    : '$redeemCount / ${currentBadge.nextTarget}',
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF451010),
                                  fontSize: 12.5.sp,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 9.h),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10.r),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 8.h,
                              backgroundColor: const Color(0xFFFAF6F0),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                Color(0xFF451010),
                              ),
                            ),
                          ),
                          SizedBox(height: 7.h),
                          Text(
                            isMaxTier
                                ? 'You have unlocked the highest badge tier.'
                                : '$remaining more successful redeems to unlock next tier',
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF6B6A75),
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w500,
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

          // Overlapping white content sheet with all tiers list
          Expanded(
            child: Transform.translate(
              offset: Offset(0, -18.h),
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(28.r),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(20.w, 22.h, 20.w, 10.h),
                      child: Row(
                        children: [
                          Text(
                            'All Tiers',
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF451010),
                              fontSize: 16.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                          SizedBox(width: 8.w),
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 8.w,
                              vertical: 2.h,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFAF6F0),
                              borderRadius: BorderRadius.circular(10.r),
                              border: Border.all(
                                color: const Color(0xFFEDE6DA),
                                width: 1,
                              ),
                            ),
                            child: Text(
                              '${ProfileBadgeHelper.allTiers.length}',
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFF4B4A52),
                                fontSize: 11.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        padding: EdgeInsets.fromLTRB(20.w, 4.h, 20.w, 24.h),
                        physics: const BouncingScrollPhysics(),
                        itemCount: ProfileBadgeHelper.allTiers.length,
                        itemBuilder: (context, index) {
                          final tier = ProfileBadgeHelper.allTiers[index];
                          final bool isCurrent = tier.title == currentBadge.title;
                          final bool isUnlocked = redeemCount >= tier.minRedeems;

                          return Container(
                            margin: EdgeInsets.only(bottom: 10.h),
                            padding: EdgeInsets.symmetric(
                              horizontal: 14.w,
                              vertical: 13.h,
                            ),
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? const Color(0xFFFFF8E1)
                                  : const Color(0xFFFAF6F0),
                              borderRadius: BorderRadius.circular(18.r),
                              border: Border.all(
                                color: isCurrent
                                    ? const Color(0xFFFFCC00)
                                    : const Color(0xFFEDE6DA),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 48.w,
                                  height: 48.w,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white,
                                    border: Border.all(
                                      color: isCurrent
                                          ? const Color(0xFFFFCC00)
                                          : const Color(0xFFEDE6DA),
                                      width: 1,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Image.asset(
                                    tier.iconPath,
                                    width: 32.w,
                                    height: 32.w,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => Image.asset(
                                      'assets/icons/coin (1).png',
                                      width: 32.w,
                                      height: 32.w,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                                SizedBox(width: 14.w),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            '${tier.title} Badge',
                                            style: GoogleFonts.plusJakartaSans(
                                              color: isUnlocked || isCurrent
                                                  ? const Color(0xFF451010)
                                                  : const Color(0xFF6B6A75),
                                              fontSize: 14.sp,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          if (isCurrent) ...[
                                            SizedBox(width: 6.w),
                                            Container(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: 7.w,
                                                vertical: 2.h,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF451010),
                                                borderRadius: BorderRadius.circular(10.r),
                                              ),
                                              child: Text(
                                                'CURRENT',
                                                style: GoogleFonts.plusJakartaSans(
                                                  color: const Color(0xFFFFCC00),
                                                  fontSize: 8.5.sp,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: 0.4,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      SizedBox(height: 3.h),
                                      Text(
                                        tier.description,
                                        style: GoogleFonts.plusJakartaSans(
                                          color: const Color(0xFF6B6A75),
                                          fontSize: 11.5.sp,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                SizedBox(width: 8.w),
                                Container(
                                  width: 30.w,
                                  height: 30.w,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isCurrent
                                        ? const Color(0xFF451010)
                                        : Colors.white,
                                    border: Border.all(
                                      color: isCurrent
                                          ? const Color(0xFF451010)
                                          : const Color(0xFFEDE6DA),
                                      width: 1,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    isCurrent
                                        ? Icons.check_rounded
                                        : (isUnlocked
                                            ? Icons.lock_open_rounded
                                            : Icons.lock_rounded),
                                    color: isCurrent
                                        ? const Color(0xFFFFCC00)
                                        : (isUnlocked
                                            ? const Color(0xFF4B4A52)
                                            : const Color(0xFF9E9DA8)),
                                    size: 16.sp,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileCardGoldenWavesPainter extends CustomPainter {
  const _ProfileCardGoldenWavesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    // Sweeping golden ribbon wave across top behind avatar
    final Path wavePath = Path()
      ..moveTo(0, h * 0.65)
      ..cubicTo(w * 0.16, h * 0.10, w * 0.34, h * 0.32, w * 0.50, h * 0.42)
      ..cubicTo(w * 0.66, h * 0.52, w * 0.84, h * 0.08, w, h * 0.46)
      ..lineTo(w, 0)
      ..lineTo(0, 0)
      ..close();

    canvas.drawPath(
      wavePath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFE15A),
            Color(0xFFFFCC00),
            Color(0xFFD97706),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // Rich crimson-maroon inner arch overlapping the golden ribbon
    final Path innerArch = Path()
      ..moveTo(0, h * 0.78)
      ..cubicTo(w * 0.18, h * 0.18, w * 0.36, h * 0.44, w * 0.50, h * 0.52)
      ..cubicTo(w * 0.64, h * 0.60, w * 0.82, h * 0.16, w, h * 0.56)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      innerArch,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF8B1E1E),
            Color(0xFF631818),
            Color(0xFF451010),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
