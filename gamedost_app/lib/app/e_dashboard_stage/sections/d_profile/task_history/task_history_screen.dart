// ignore_for_file: depend_on_referenced_packages
import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../utils/helper/helper.dart';
import '../../../../../widgets/screens/loading_screen.dart';
import 'task_history_model.dart';
import 'task_history_provider.dart';

// Filter options for Coin History
enum _CoinFilterType { all, earned, spent }

@RoutePage()
class TaskHistoryScreen extends HookConsumerWidget {
  const TaskHistoryScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useEffect(() {
      Future.microtask(() {
        ref.invalidate(rewardHistoryProvider(userId));
      });
      return null;
    }, [userId]);

    final selectedFilter = useState<_CoinFilterType>(_CoinFilterType.all);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFFAF6F0),
        body: SafeArea(
          child: Column(
            children: [
              // 1. Top Custom Navigation Bar
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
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
                    Text(
                      'Coin History',
                      style: GoogleFonts.outfit(
                        color: const Color(0xFF451010),
                        fontSize: 20.sp,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),

              // 2. Category Filter Tabs (All / Received / Spent)
              Padding(
                padding: EdgeInsets.fromLTRB(16.w, 2.h, 16.w, 10.h),
                child: Row(
                  children: [
                    _buildFilterTab('All', _CoinFilterType.all, selectedFilter),
                    SizedBox(width: 8.w),
                    _buildFilterTab('Received', _CoinFilterType.earned, selectedFilter),
                    SizedBox(width: 8.w),
                    _buildFilterTab('Spent', _CoinFilterType.spent, selectedFilter),
                  ],
                ),
              ),

              // 3. Main Scrollable Body
              Expanded(
                child: RefreshIndicator(
                  color: const Color(0xFFEAB308),
                  backgroundColor: const Color(0xFFFAF6F0),
                  onRefresh: () async {
                    ref.invalidate(rewardHistoryProvider(userId));
                    await ref.read(rewardHistoryProvider(userId).future).catchError((_) => <CoinHistoryModel>[]);
                  },
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      16.w,
                      6.h,
                      16.w,
                      MediaQuery.of(context).padding.bottom + 20.h,
                    ),
                    child: ref.watch(rewardHistoryProvider(userId)).when(
                          data: (List<CoinHistoryModel> historyList) {
                            // Filter items according to the selected chip
                            final filteredList = historyList.where((item) {
                              final isNegative = item.coins < 0 || item.type == CoinHistoryType.withdrawal;
                              final cleanStatus = (item.status ?? '').trim().toLowerCase();
                              final isFailedOrRefund = cleanStatus == 'failed' ||
                                  cleanStatus == 'refund' ||
                                  cleanStatus == 'refunded' ||
                                  cleanStatus == 'rejected';

                              // Exclude any failed or refund withdrawal records completely
                              if (item.type == CoinHistoryType.withdrawal && isFailedOrRefund) {
                                return false;
                              }

                              switch (selectedFilter.value) {
                                case _CoinFilterType.all:
                                  return true;
                                case _CoinFilterType.earned:
                                  return !isNegative;
                                case _CoinFilterType.spent:
                                  return isNegative;
                              }
                            }).toList();

                            double totalReceived = 0;
                            double totalSpent = 0;
                            for (final item in historyList) {
                              final isNeg = item.coins < 0 || item.type == CoinHistoryType.withdrawal;
                              final st = (item.status ?? '').trim().toLowerCase();
                              final isFailed = st == 'failed' ||
                                  st == 'refund' ||
                                  st == 'refunded' ||
                                  st == 'rejected';
                              if (item.type == CoinHistoryType.withdrawal && isFailed) {
                                continue;
                              }
                              if (isNeg) {
                                totalSpent += item.coins.abs();
                              } else {
                                totalReceived += item.coins.abs();
                              }
                            }

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (historyList.isNotEmpty) ...[
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Container(
                                          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFE2F6EC),
                                            borderRadius: BorderRadius.circular(18.r),
                                          ),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Total Received',
                                                style: GoogleFonts.outfit(
                                                  color: const Color(0xFF15803D),
                                                  fontSize: 11.sp,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              SizedBox(height: 3.h),
                                              Row(
                                                children: [
                                                  Image.asset(
                                                    'assets/icons/money.png',
                                                    width: 16.w,
                                                    height: 16.w,
                                                  ),
                                                  SizedBox(width: 5.w),
                                                  Flexible(
                                                    child: Text(
                                                      '+${totalReceived.formatBalance()}',
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: GoogleFonts.outfit(
                                                        color: const Color(0xFF451010),
                                                        fontSize: 16.sp,
                                                        fontWeight: FontWeight.w800,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      SizedBox(width: 10.w),
                                      Expanded(
                                        child: Container(
                                          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFCE2E7),
                                            borderRadius: BorderRadius.circular(18.r),
                                          ),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Total Spent',
                                                style: GoogleFonts.outfit(
                                                  color: const Color(0xFFE11D48),
                                                  fontSize: 11.sp,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              SizedBox(height: 3.h),
                                              Row(
                                                children: [
                                                  Image.asset(
                                                    'assets/icons/money.png',
                                                    width: 16.w,
                                                    height: 16.w,
                                                  ),
                                                  SizedBox(width: 5.w),
                                                  Flexible(
                                                    child: Text(
                                                      '-${totalSpent.formatBalance()}',
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: GoogleFonts.outfit(
                                                        color: const Color(0xFF451010),
                                                        fontSize: 16.sp,
                                                        fontWeight: FontWeight.w800,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: 14.h),
                                ],

                                // List View / Filtered Empty State
                                if (historyList.isEmpty)
                                  _buildEmptyState(
                                    title: 'No Coin History Found',
                                    subtitle: 'Your coin activity and spending history will appear here.',
                                  )
                                else if (filteredList.isEmpty)
                                  _buildEmptyState(
                                    title: 'No Transactions Found',
                                    subtitle: 'No records matching the selected filter.',
                                  )
                                else
                                  ListView.separated(
                                    shrinkWrap: true,
                                    padding: EdgeInsets.only(bottom: 20.h),
                                    physics: const NeverScrollableScrollPhysics(),
                                    itemCount: filteredList.length,
                                    separatorBuilder: (_, __) => SizedBox(height: 10.h),
                                    itemBuilder: (context, index) {
                                      return _CoinHistoryCard(history: filteredList[index]);
                                    },
                                  ),
                              ],
                            );
                          },
                          error: (e, _) => Center(
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 60.h),
                              child: Text(
                                'error-subtitle'.tr(),
                                textAlign: TextAlign.center,
                                style: GoogleFonts.outfit(
                                  color: const Color(0xFFEF4444),
                                  fontSize: 14.sp,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          loading: () => const Center(
                            child: LoadingInfoWidget(color: Color(0xFFEAB308)),
                          ),
                        ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterTab(
    String label,
    _CoinFilterType type,
    ValueNotifier<_CoinFilterType> selectedFilter,
  ) {
    final bool isSelected = selectedFilter.value == type;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          selectedFilter.value = type;
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.symmetric(vertical: 8.5.h),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF451010)
                : const Color(0xFFFFFDF9),
            borderRadius: BorderRadius.circular(20.r),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF451010)
                  : const Color(0xFFEDE6DA),
              width: 1,
            ),
          ),
          child: Text(
            label,
            style: GoogleFonts.outfit(
              color: isSelected ? Colors.white : const Color(0xFF4B4A52),
              fontSize: 12.sp,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  // Empty State Widget
  Widget _buildEmptyState({required String title, required String subtitle}) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 60.h),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 82.w,
              height: 82.w,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFFEDE6DA),
                  width: 1.2,
                ),
              ),
              child: Icon(
                Icons.receipt_long_rounded,
                color: const Color(0xFFD97706),
                size: 36.sp,
              ),
            ),
            SizedBox(height: 16.h),
            Text(
              title,
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                color: const Color(0xFF451010),
                fontSize: 17.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: 6.h),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                color: const Color(0xFF6B6A75),
                fontSize: 12.5.sp,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// COIN HISTORY ITEM CARD (EXECUTIVE CARD DESIGN)
// -------------------------------------------------------------
class _CoinHistoryCard extends StatelessWidget {
  const _CoinHistoryCard({required this.history});

  final CoinHistoryModel history;

  IconData _getLeadingIcon(bool isWithdrawal, bool isNegative) {
    if (isWithdrawal) {
      return Icons.account_balance_wallet_rounded;
    }
    if (isNegative) {
      return Icons.remove_circle_outline_rounded;
    }
    final titleLower = history.title.toLowerCase();
    if (titleLower.contains('super offer') || titleLower.contains('super')) {
      return Icons.local_fire_department_rounded;
    }
    if (titleLower.contains('daily') || titleLower.contains('check-in') || titleLower.contains('streak')) {
      return Icons.calendar_today_rounded;
    }
    if (titleLower.contains('referral') || titleLower.contains('refer') || titleLower.contains('invite')) {
      return Icons.group_rounded;
    }
    if (titleLower.contains('spin')) {
      return Icons.casino_rounded;
    }
    if (titleLower.contains('scratch')) {
      return Icons.auto_awesome_rounded;
    }
    if (titleLower.contains('battle') || titleLower.contains('game')) {
      return Icons.sports_esports_rounded;
    }
    if (titleLower.contains('video') || titleLower.contains('watch')) {
      return Icons.play_circle_fill_rounded;
    }
    return Icons.task_alt_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final isWithdrawal = history.type == CoinHistoryType.withdrawal;
    final isNegative = history.coins < 0 || isWithdrawal;
    final cleanStatus = (history.status ?? '').trim().toLowerCase();

    final String amountPrefix = isNegative ? '-' : '+';
    final String? statusLabel = isWithdrawal
        ? (cleanStatus == 'success' || cleanStatus == 'successful'
            ? 'Successful'
            : 'Pending')
        : null;

    final Color iconBgColor = isNegative
        ? const Color(0xFFFFE4E6)
        : const Color(0xFFDCFCE7);

    final Color iconColor = isNegative
        ? const Color(0xFFE11D48)
        : const Color(0xFF16A34A);

    final Color amountColor = isNegative ? const Color(0xFFE11D48) : const Color(0xFF16A34A);

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 13.w, vertical: 12.h),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF9),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(
          color: const Color(0xFFEDE6DA),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          // 1. Icon Badge
          Container(
            width: 44.w,
            height: 44.w,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14.r),
              border: Border.all(
                color: const Color(0xFFEDE6DA),
                width: 0.8,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              _getLeadingIcon(isWithdrawal, isNegative),
              color: iconColor,
              size: 21.sp,
            ),
          ),
          SizedBox(width: 12.w),

          // 2. Title & Date Column
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  history.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    color: const Color(0xFF451010),
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 3.h),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        history.timestamp.formatTimestamp(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF6B6A75),
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (statusLabel != null) ...[
                      SizedBox(width: 6.w),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: statusLabel == 'Successful'
                              ? const Color(0xFFDCFCE7)
                              : const Color(0xFFFFF8E1),
                          borderRadius: BorderRadius.circular(6.r),
                        ),
                        child: Text(
                          statusLabel,
                          style: GoogleFonts.outfit(
                            color: statusLabel == 'Successful'
                                ? const Color(0xFF16A34A)
                                : const Color(0xFFD97706),
                            fontSize: 9.5.sp,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          SizedBox(width: 8.w),

          // 3. Tinted Coin Pill
          Container(
            padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 5.5.h),
            decoration: BoxDecoration(
              color: iconBgColor,
              borderRadius: BorderRadius.circular(14.r),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$amountPrefix${history.coins.abs().formatBalance()}',
                  style: GoogleFonts.outfit(
                    color: amountColor,
                    fontSize: 12.5.sp,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(width: 4.w),
                Image.asset(
                  'assets/icons/money.png',
                  width: 14.w,
                  height: 14.w,
                  fit: BoxFit.contain,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
