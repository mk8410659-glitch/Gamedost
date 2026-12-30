import 'dart:async';
import 'dart:math' as math;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../services/ad_manager.dart';
import '../../../../../services/cloud_functions.dart';
import '../../../../../services/launch_url.dart';
import '../../../../../services/trackmyuser_service.dart';
import '../../../../../widgets/common/custom_toast.dart';
import '../../../provider/dashboard_provider.dart';
import 'arrow_wave_model.dart';
import 'arrow_wave_provider.dart';
import 'arrow_wave_task_manager.dart';
import '../../../../b_splash_stage/splash_service.dart';

enum _PopupState {
  winResult,
  finishToUnlock,
  taskFailed,
  taskSuccess,
}

class GameResultPopup extends ConsumerStatefulWidget {
  const GameResultPopup({
    super.key,
    required this.isWin,
    required this.score,
    required this.stars,
    required this.onRestart,
    required this.onHome,
    required this.gameGems,
    required this.installGems,
    required this.dailyGems,
    required this.dailyGemsForInstall,
    this.isInstallTask = false,
    this.onResume,
  });

  final bool isWin;
  final int score;
  final int stars;
  final VoidCallback onRestart;
  final VoidCallback onHome;
  final VoidCallback? onResume;
  final int gameGems;
  final int installGems;
  final int dailyGems;
  final int dailyGemsForInstall;
  final bool isInstallTask;

  @override
  ConsumerState<GameResultPopup> createState() => _GameResultPopupState();
}

class _GameResultPopupState extends ConsumerState<GameResultPopup>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late AnimationController _starController;
  late Animation<double> _star1Anim;
  late Animation<double> _star2Anim;
  late Animation<double> _star3Anim;

  _PopupState _popupState = _PopupState.winResult;
  bool _isClaimed = false;
  bool _isAdLoading = false;
  bool _isClaiming = false;

  // App Usage Task Tracking State (100% intact logic)
  bool _isInstalled = false;
  String? _targetPackageName;
  String? _targetAppName;
  int _targetSeconds = 120;
  int _usedSeconds = 0;
  int _startTimeMs = 0;
  Timer? _usagePollingTimer;

  int get _effectiveGameGems {
    if (widget.gameGems > 0) return widget.gameGems;
    final configVal =
        (SplashService.superOfferConfig['gameGems'] as num?)?.toInt() ??
            int.tryParse(
              SplashService.superOfferConfig['gameGems']?.toString() ?? '',
            );
    if (configVal != null && configVal > 0) return configVal;
    return 10;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AdManager().preloadRewarded();
    AdManager().preloadInterstitial();

    _starController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _star1Anim = CurvedAnimation(
      parent: _starController,
      curve: const Interval(0.0, 0.5, curve: Curves.elasticOut),
    );
    _star2Anim = CurvedAnimation(
      parent: _starController,
      curve: const Interval(0.25, 0.75, curve: Curves.elasticOut),
    );
    _star3Anim = CurvedAnimation(
      parent: _starController,
      curve: const Interval(0.5, 1.0, curve: Curves.elasticOut),
    );

    Future.delayed(const Duration(milliseconds: 220), () {
      if (mounted) _starController.forward();
    });

    _restoreActiveTask();
  }

  void _restoreActiveTask() {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null) {
      _targetSeconds = ArrowWaveTaskManager.getTargetSeconds(currentUser.uid);
      final saved = ArrowWaveTaskManager.getSavedTask(currentUser.uid);
      if (saved != null && saved['claimed'] != true) {
        _startTimeMs = (saved['startTimeMs'] as num?)?.toInt() ?? 0;
        _isInstalled = saved['isInstalled'] == true;
        _targetPackageName = saved['packageName']?.toString();
        if (saved['targetSeconds'] != null) {
          _targetSeconds =
              (saved['targetSeconds'] as num?)?.toInt() ?? _targetSeconds;
        }

        if (widget.isInstallTask) {
          _popupState = _PopupState.finishToUnlock;
        }

        if (_isInstalled &&
            _targetPackageName != null &&
            _targetPackageName!.isNotEmpty) {
          _resolveAppName();
          _startUsagePolling();
        }
      } else if (widget.isInstallTask) {
        _popupState = _PopupState.finishToUnlock;
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _usagePollingTimer?.cancel();
    _starController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.resumed) {
      if (!_isInstalled && _startTimeMs > 0) {
        await _checkAppInstallStatus();
      }
      if (_isInstalled) {
        await _pollUsage();
      }
    }
  }

  Future<bool> _checkAppInstallStatus() async {
    if (_isInstalled) {
      if (_popupState == _PopupState.taskFailed) {
        _popupState = _PopupState.finishToUnlock;
        if (mounted) setState(() {});
      }
      return true;
    }
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null || _startTimeMs <= 0) return false;

    final recentPkg = await ArrowWaveTaskManager.getRecentlyInstalledPackage(
      _startTimeMs - 5000,
    );
    if (recentPkg != null && recentPkg.isNotEmpty) {
      _targetPackageName = recentPkg;
      _isInstalled = true;
      _popupState = _PopupState.finishToUnlock;
      ArrowWaveTaskManager.saveTask(currentUser.uid, {
        'targetSeconds': _targetSeconds,
        'startTimeMs': _startTimeMs,
        'isInstalled': true,
        'packageName': recentPkg,
        'claimed': false,
      });
      await _resolveAppName();
      _startUsagePolling();
      if (mounted) setState(() {});
      return true;
    }
    return false;
  }

  Future<void> _resolveAppName() async {
    if (_targetPackageName != null && _targetPackageName!.isNotEmpty) {
      final name =
          await ArrowWaveTaskManager.getAppName(_targetPackageName!);
      if (mounted && name != null && name.isNotEmpty) {
        setState(() => _targetAppName = name);
      }
    }
  }

  void _startUsagePolling() {
    _usagePollingTimer?.cancel();
    _pollUsage();
    _usagePollingTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _pollUsage();
    });
  }

  Future<void> _pollUsage() async {
    if (!_isInstalled ||
        _targetPackageName == null ||
        _targetPackageName!.isEmpty ||
        _startTimeMs <= 0) {
      return;
    }
    final sec = await ArrowWaveTaskManager.getUsageDuration(
      _targetPackageName!,
      _startTimeMs,
    );
    if (mounted && sec > _usedSeconds) {
      setState(() {
        _usedSeconds = sec;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isAdLoading,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_isAdLoading) {
          if (_popupState == _PopupState.taskFailed) {
            setState(() => _popupState = _PopupState.finishToUnlock);
          } else if (_popupState != _PopupState.winResult) {
            setState(() => _popupState = _PopupState.winResult);
          }
        }
      },
      child: AbsorbPointer(
        absorbing: _isAdLoading,
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.symmetric(horizontal: 28.w, vertical: 24.h),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              // 3D Hard-Shadow Arcade Card with Maroon + Golden Glossy Double Frame
              Container(
                width: double.infinity,
                margin: EdgeInsets.only(top: 48.h),
                padding: EdgeInsets.all(3.2.w),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF7D141A), Color(0xFF451010)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  borderRadius: BorderRadius.circular(34.r),
                  border: Border.all(
                    color: const Color(0xFFFFD000),
                    width: 2.6,
                  ),
                  boxShadow: [
                    const BoxShadow(
                      color: Color(0xFF451010),
                      offset: Offset(0, 8),
                    ),
                    BoxShadow(
                      color: const Color(0xFFFFB800).withValues(alpha: 0.34),
                      offset: const Offset(0, 16),
                      blurRadius: 28,
                    ),
                  ],
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFDF7),
                    borderRadius: BorderRadius.circular(30.r),
                    border: Border.all(
                      color: const Color(0xFFFFD000),
                      width: 2.2,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    child: _buildCurrentStateBody(widget.isWin),
                  ),
                ),
              ),

              // Floating Top Curved Ribbon Banner + Golden Crown
              Positioned(
                top: 0,
                child: _buildTopRibbon(),
              ),

              // Chunky Top-Right Circular Red Close (X) Button
              Positioned(
                top: 32.h,
                right: 2.w,
                child: _PopScaleButton(
                  onTap: _isAdLoading
                      ? () {}
                      : () {
                          HapticFeedback.lightImpact();
                          Navigator.pop(context);
                          widget.onRestart();
                        },
                  child: Container(
                    width: 38.w,
                    height: 38.w,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFF6B6B), Color(0xFFE11D48)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF451010),
                        width: 2.4,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0xFF451010),
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.close_rounded,
                      color: Colors.white,
                      size: 20.sp,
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

  Widget _buildTopRibbon() {
    String label;
    Color bg;
    Color textColor;
    final bool showCrown = _popupState == _PopupState.winResult && widget.isWin;

    switch (_popupState) {
      case _PopupState.winResult:
        if (widget.isWin) {
          label = 'VICTORY!';
          bg = const Color(0xFF650D12);
          textColor = const Color(0xFFFFD000);
        } else {
          label = 'GAME OVER';
          bg = const Color(0xFF451010);
          textColor = const Color(0xFFFFCC00);
        }
        break;
      case _PopupState.finishToUnlock:
        label = _isInstalled ? 'LIVE TRACKER' : 'UNLOCK REWARD';
        bg = const Color(0xFFFFCC00);
        textColor = const Color(0xFF451010);
        break;
      case _PopupState.taskFailed:
        label = 'TASK FAILED';
        bg = const Color(0xFF451010);
        textColor = const Color(0xFFFFCC00);
        break;
      case _PopupState.taskSuccess:
        label = 'WELL DONE!';
        bg = const Color(0xFFFFCC00);
        textColor = const Color(0xFF451010);
        break;
    }

    if (showCrown) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 56.w,
            height: 32.h,
            child: CustomPaint(painter: _CrownPainter()),
          ),
          Transform.translate(
            offset: Offset(0, -4.h),
            child: _FoldedRibbonBanner(
              width: 224.w,
              height: 46.h,
              topColor: const Color(0xFF7D141A),
              bottomColor: const Color(0xFF451010),
              borderColor: const Color(0xFFFFD000),
              child: Text(
                label,
                style: GoogleFonts.fredoka(
                  color: textColor,
                  fontSize: 22.sp,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.4,
                  shadows: const [
                    Shadow(
                      color: Color(0xFF451010),
                      offset: Offset(0, 2.5),
                      blurRadius: 1,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(height: 22.h),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 28.w, vertical: 8.h),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20.r),
            border: Border.all(
              color: const Color(0xFF451010),
              width: 2.5,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0xFF451010),
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Text(
            label,
            style: GoogleFonts.fredoka(
              color: textColor,
              fontSize: 17.sp,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCurrentStateBody(bool isWin) {
    switch (_popupState) {
      case _PopupState.winResult:
        return _buildWinResultBody(isWin);
      case _PopupState.finishToUnlock:
        return _buildFinishToUnlockBody();
      case _PopupState.taskFailed:
        return _buildTaskFailedBody();
      case _PopupState.taskSuccess:
        return _buildTaskSuccessBody();
    }
  }

  // ---------------------------------------------------------------------------
  // VIEW 1: WIN / GAME OVER POPUP (3D CARTOON GAMING UI IN APP COLORS)
  // ---------------------------------------------------------------------------
  Widget _buildWinResultBody(bool isWin) {
    final int rewardGems = _effectiveGameGems;
    final Color rayColor =
        isWin ? const Color(0xFFFFD000) : const Color(0xFF631818);

    return Container(
      key: const ValueKey('winResultView'),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isWin
              ? const [Color(0xFFFFFDF7), Color(0xFFFFFAF0), Color(0xFFFFFFFF)]
              : const [Color(0xFFFDE8E8), Color(0xFFFFFDF7)],
          stops: isWin ? const [0.0, 0.5, 1.0] : const [0.0, 0.5],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Stack(
        children: [
          if (!isWin)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 230.h,
              child: CustomPaint(
                painter: _SunburstPainter(
                  color: rayColor.withValues(alpha: 0.28),
                ),
              ),
            ),
          if (isWin)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 220.h,
              child: CustomPaint(
                painter: _ConfettiPainter(),
              ),
            ),
          if (isWin)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 110.h,
              child: CustomPaint(
                painter: _BottomCornerDecorPainter(),
              ),
            ),

          Padding(
            padding: EdgeInsets.fromLTRB(14.w, 28.h, 14.w, 14.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isWin) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ScaleTransition(
                        scale: _star1Anim,
                        child: _ArcadeStar(size: 28.sp),
                      ),
                      SizedBox(width: 4.w),
                      ScaleTransition(
                        scale: _star2Anim,
                        child: Padding(
                          padding: EdgeInsets.only(bottom: 8.h),
                          child: _ArcadeStar(size: 40.sp),
                        ),
                      ),
                      SizedBox(width: 4.w),
                      ScaleTransition(
                        scale: _star3Anim,
                        child: _ArcadeStar(size: 28.sp),
                      ),
                    ],
                  ),
                  SizedBox(height: 4.h),
                ],

                // Centerpiece: Golden Angel Wings + Glowing Elliptical Ring + Diamond Gem
                if (isWin)
                  SizedBox(
                    width: 190.w,
                    height: 86.h,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _GoldenWingsRingPainter(),
                          ),
                        ),
                        Image.asset(
                          'assets/icons/diamond.png',
                          width: 56.w,
                          height: 56.w,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    width: 74.w,
                    height: 74.w,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF451010),
                        width: 2.2,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0xFF451010),
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.heart_broken_rounded,
                      color: const Color(0xFFFF4D4F),
                      size: 38.sp,
                    ),
                  ),

                SizedBox(height: 8.h),

                Text(
                  isWin
                      ? 'Target reached! Collect your gems right now.'
                      : 'Watch an ad to keep stacking or play again.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF451010).withValues(alpha: 0.78),
                    fontSize: 11.5.sp,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),

                SizedBox(height: 4.h),
                Icon(
                  Icons.star_rounded,
                  color: const Color(0xFF650D12),
                  size: 14.sp,
                ),
                SizedBox(height: 8.h),

                // Two Horizontal Cards: Left Icon + Right Label & Value
                Row(
                  children: [
                    Expanded(
                      child: _HorizontalStatCard(
                        label: 'SCORE',
                        value: '${widget.score}',
                        bgColor: const Color(0xFFFFF8E1),
                        borderColor: const Color(0xFFFFB800),
                        shadowColor: const Color(0xFFD97706),
                        labelColor: const Color(0xFFB45309),
                        valueColor: const Color(0xFF451010),
                        iconWidget: Icon(
                          Icons.emoji_events_rounded,
                          color: const Color(0xFFFFB800),
                          size: 32.sp,
                        ),
                      ),
                    ),
                    if (isWin) ...[
                      SizedBox(width: 10.w),
                      Expanded(
                        child: _HorizontalStatCard(
                          label: 'REWARD',
                          value: '+$rewardGems',
                          bgColor: const Color(0xFFECFDF5),
                          borderColor: const Color(0xFF16A34A),
                          shadowColor: const Color(0xFF15803D),
                          labelColor: const Color(0xFF15803D),
                          valueColor: const Color(0xFF14532D),
                          iconWidget: Image.asset(
                            'assets/icons/diamond.png',
                            width: 30.w,
                            height: 30.w,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),

                SizedBox(height: 14.h),

                // Glossy 3D Primary Button with Golden Side Sparks
                Row(
                  children: [
                    if (isWin) _SideSparks(isLeft: true),
                    Expanded(
                      child: isWin
                          ? _ArcadeButton(
                              title: _isClaimed
                                  ? 'CLAIMED!'
                                  : 'COLLECT $rewardGems GEMS',
                              isLoading: _isAdLoading,
                              bgColor: _isClaimed
                                  ? const Color(0xFFFFD000)
                                  : const Color(0xFF16A34A),
                              gradientColors: _isClaimed
                                  ? const [Color(0xFFFFE566), Color(0xFFFFB800)]
                                  : const [Color(0xFF22C55E), Color(0xFF15803D)],
                              borderColor: _isClaimed
                                  ? const Color(0xFF451010)
                                  : const Color(0xFF14532D),
                              shadowColor: _isClaimed
                                  ? const Color(0xFF451010)
                                  : const Color(0xFF14532D),
                              textColor: _isClaimed
                                  ? const Color(0xFF451010)
                                  : Colors.white,
                              borderRadius: 28,
                              showAdBadge: !_isClaimed,
                              prefix: _isClaimed
                                  ? Icon(
                                      Icons.check_circle_rounded,
                                      color: const Color(0xFF451010),
                                      size: 20.sp,
                                    )
                                  : Image.asset(
                                      'assets/icons/diamond.png',
                                      width: 22.w,
                                      height: 22.w,
                                    ),
                              onTap: _isClaimed || _isAdLoading
                                  ? () {}
                                  : _handleClaimGems,
                            )
                          : _ArcadeButton(
                              title: 'RESUME GAME',
                              isLoading: _isAdLoading,
                              bgColor: const Color(0xFF650D12),
                              gradientColors: const [
                                Color(0xFF7D141A),
                                Color(0xFF451010),
                              ],
                              textColor: Colors.white,
                              borderRadius: 28,
                              showAdBadge: true,
                              prefix: Icon(
                                Icons.play_circle_fill_rounded,
                                color: const Color(0xFFFFD000),
                                size: 21.sp,
                              ),
                              onTap: _isAdLoading ? () {} : _handleResumeGame,
                            ),
                    ),
                    if (isWin) _SideSparks(isLeft: false),
                  ],
                ),

                SizedBox(height: 11.h),

                // Secondary White/Cream Pill Button ("PLAY AGAIN")
                SizedBox(
                  width: 210.w,
                  child: _ArcadeButton(
                    title: 'PLAY AGAIN',
                    height: 44,
                    borderRadius: 26,
                    bgColor: Colors.white,
                    gradientColors: const [Color(0xFFFFFFFF), Color(0xFFFFF3D1)],
                    textColor: const Color(0xFF451010),
                    prefix: Icon(
                      Icons.replay_rounded,
                      color: const Color(0xFF650D12),
                      size: 19.sp,
                    ),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      Navigator.pop(context);
                      widget.onRestart();
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // VIEW 2A: APP USAGE TRACKING (AFTER INSTALL)
  // ---------------------------------------------------------------------------
  Widget _buildAppUsageTrackingBody() {
    final double progress = (_targetSeconds > 0)
        ? (_usedSeconds / _targetSeconds).clamp(0.0, 1.0)
        : 0.0;
    final bool isCompleted = _usedSeconds >= _targetSeconds;
    final int remainingSec =
        (_targetSeconds - _usedSeconds).clamp(0, _targetSeconds);
    final int normalGems = _effectiveGameGems;

    return Column(
      key: const ValueKey('appUsageTrackingView'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          height: 132.h,
          decoration: BoxDecoration(
            color: isCompleted
                ? const Color(0xFFD1FAE5)
                : const Color(0xFFFFF3B0),
            border: const Border(
              bottom: BorderSide(color: Color(0xFF451010), width: 2.4),
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _SunburstPainter(
                    color: (isCompleted
                            ? const Color(0xFF10B981)
                            : const Color(0xFFFFC107))
                        .withValues(alpha: 0.22),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(top: 18.h),
                child: Container(
                  width: 68.w,
                  height: 68.w,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF451010),
                      width: 2.4,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0xFF451010),
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    isCompleted
                        ? Icons.check_circle_rounded
                        : Icons.timer_rounded,
                    color: isCompleted
                        ? const Color(0xFF15803D)
                        : const Color(0xFF451010),
                    size: 34.sp,
                  ),
                ),
              ),
            ],
          ),
        ),

        Padding(
          padding: EdgeInsets.fromLTRB(18.w, 16.h, 18.w, 18.h),
          child: Column(
            children: [
              Text(
                _targetAppName ?? 'App Installed!',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.fredoka(
                  color: const Color(0xFF451010),
                  fontSize: 22.sp,
                  fontWeight: FontWeight.w900,
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                isCompleted
                    ? 'Requirement completed! Claim your reward now.'
                    : 'Open and use the app for $remainingSec more seconds',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.sp,
                  color: isCompleted
                      ? const Color(0xFF15803D)
                      : const Color(0xFF5A5965),
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),

              if (!isCompleted) ...[
                SizedBox(height: 8.h),
                Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF6D6),
                    borderRadius: BorderRadius.circular(10.r),
                    border: Border.all(
                      color: const Color(0xFF451010),
                      width: 1.4,
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'If Game: Play 2-3 levels • If App: Sign up & explore',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10.5.sp,
                          color: const Color(0xFF451010),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 3.h),
                      Text(
                        '⚠️ Do not uninstall for 24 hours — reward gems may be deducted.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10.sp,
                          color: const Color(0xFFB91C1C),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              SizedBox(height: 14.h),

              Container(
                width: double.infinity,
                padding: EdgeInsets.all(13.w),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAF6F0),
                  borderRadius: BorderRadius.circular(16.r),
                  border: Border.all(
                    color: const Color(0xFF451010),
                    width: 2,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'App Usage Progress',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.sp,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF451010),
                          ),
                        ),
                        Text(
                          '${_usedSeconds}s / ${_targetSeconds}s',
                          style: GoogleFonts.fredoka(
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w800,
                            color: isCompleted
                                ? const Color(0xFF15803D)
                                : const Color(0xFF451010),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 8.h),
                    Container(
                      height: 12.h,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8.r),
                        border: Border.all(
                          color: const Color(0xFF451010),
                          width: 1.5,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6.r),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: progress,
                            child: Container(
                              color: isCompleted
                                  ? const Color(0xFF34D399)
                                  : const Color(0xFFFFC83D),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: 16.h),

              if (isCompleted)
                _ArcadeButton(
                  title: 'CLAIM $normalGems GEMS',
                  isLoading: _isClaiming,
                  bgColor: const Color(0xFF34D399),
                  textColor: const Color(0xFF451010),
                  prefix: Image.asset(
                    'assets/icons/diamond.png',
                    width: 20.w,
                    height: 20.w,
                  ),
                  onTap: _executeInstallTaskClaim,
                )
              else
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: _ArcadeButton(
                        title: 'REFRESH',
                        bgColor: Colors.white,
                        textColor: const Color(0xFF451010),
                        prefix: Icon(
                          Icons.refresh_rounded,
                          color: const Color(0xFF451010),
                          size: 16.sp,
                        ),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          _pollUsage();
                        },
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      flex: 3,
                      child: _ArcadeButton(
                        title: 'OPEN APP',
                        bgColor: const Color(0xFFFFC83D),
                        textColor: const Color(0xFF451010),
                        prefix: Icon(
                          Icons.launch_rounded,
                          color: const Color(0xFF451010),
                          size: 18.sp,
                        ),
                        onTap: () async {
                          if (_targetPackageName != null &&
                              _targetPackageName!.isNotEmpty) {
                            await ArrowWaveTaskManager.launchApp(
                              _targetPackageName!,
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // VIEW 2B: INSTALL TASK POPUP (FINISH TO UNLOCK)
  // ---------------------------------------------------------------------------
  Widget _buildFinishToUnlockBody() {
    if (_isInstalled) {
      return _buildAppUsageTrackingBody();
    }

    return Column(
      key: const ValueKey('finishToUnlockView'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          height: 124.h,
          decoration: const BoxDecoration(
            color: Color(0xFFFFF3B0),
            border: Border(
              bottom: BorderSide(color: Color(0xFF451010), width: 2.4),
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _SunburstPainter(
                    color: const Color(0xFFFFC107).withValues(alpha: 0.24),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(top: 18.h),
                child: Container(
                  width: 64.w,
                  height: 64.w,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF451010),
                      width: 2.4,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0xFF451010),
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.lock_open_rounded,
                    color: const Color(0xFF451010),
                    size: 30.sp,
                  ),
                ),
              ),
            ],
          ),
        ),

        Padding(
          padding: EdgeInsets.fromLTRB(18.w, 14.h, 18.w, 18.h),
          child: Column(
            children: [
              Text(
                'Finish To Unlock',
                textAlign: TextAlign.center,
                style: GoogleFonts.fredoka(
                  color: const Color(0xFF451010),
                  fontSize: 22.sp,
                  fontWeight: FontWeight.w900,
                ),
              ),
              SizedBox(height: 3.h),
              Text(
                'ad-description'.tr(),
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11.5.sp,
                  color: const Color(0xFF5A5965),
                  fontWeight: FontWeight.w600,
                  height: 1.38,
                ),
              ),
              SizedBox(height: 12.h),

              _buildStepCard('1', 'step-1'.tr()),
              _buildStepCard('2', 'step-2'.tr()),
              _buildStepCard('3', 'step-3'.tr()),
              _buildStepCard('4', 'step-4'.tr()),

              SizedBox(height: 12.h),

              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: _ArcadeButton(
                      title: 'HOW TO?',
                      bgColor: Colors.white,
                      textColor: const Color(0xFF451010),
                      prefix: Icon(
                        Icons.help_outline_rounded,
                        color: const Color(0xFF451010),
                        size: 16.sp,
                      ),
                      onTap: () {
                        final tutorialUrl = SplashService
                                .superOfferConfig['tutorialUrl']
                                ?.toString() ??
                            '';
                        if (tutorialUrl.isNotEmpty) {
                          LaunchUrl.inWeb(url: tutorialUrl, context: context);
                        } else {
                          _showHowToPlayDialog();
                        }
                      },
                    ),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    flex: 3,
                    child: _ArcadeButton(
                      title: 'WATCH AD',
                      isLoading: _isAdLoading,
                      bgColor: const Color(0xFFFFC83D),
                      textColor: const Color(0xFF451010),
                      showAdBadge: true,
                      prefix: Icon(
                        Icons.play_circle_fill_rounded,
                        color: const Color(0xFF451010),
                        size: 19.sp,
                      ),
                      onTap: _isAdLoading ? () {} : _handleWatchAdInInstallTask,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // VIEW 3: TASK FAILED POPUP
  // ---------------------------------------------------------------------------
  Widget _buildTaskFailedBody() {
    return Column(
      key: const ValueKey('taskFailedView'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          height: 134.h,
          decoration: const BoxDecoration(
            color: Color(0xFFFFE0E0),
            border: Border(
              bottom: BorderSide(color: Color(0xFF451010), width: 2.4),
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _SunburstPainter(
                    color: const Color(0xFFFF6B6B).withValues(alpha: 0.22),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(top: 18.h),
                child: Container(
                  width: 70.w,
                  height: 70.w,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF451010),
                      width: 2.4,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0xFF451010),
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.close_rounded,
                    color: const Color(0xFFFF4D4F),
                    size: 38.sp,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(18.w, 16.h, 18.w, 18.h),
          child: Column(
            children: [
              Text(
                'Oops! Not Done',
                textAlign: TextAlign.center,
                style: GoogleFonts.fredoka(
                  color: const Color(0xFF451010),
                  fontSize: 23.sp,
                  fontWeight: FontWeight.w900,
                ),
              ),
              SizedBox(height: 6.h),
              Text(
                'App not installed or requirements not completed. Please install the promoted app and try again!',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF5A5965),
                  fontSize: 12.5.sp,
                  fontWeight: FontWeight.w600,
                  height: 1.45,
                ),
              ),
              SizedBox(height: 18.h),
              _ArcadeButton(
                title: 'TRY AGAIN',
                bgColor: const Color(0xFF451010),
                textColor: Colors.white,
                prefix: Icon(
                  Icons.replay_rounded,
                  color: const Color(0xFFFFCC00),
                  size: 19.sp,
                ),
                onTap: () async {
                  HapticFeedback.lightImpact();
                  setState(() {
                    _isAdLoading = false;
                    _popupState = _PopupState.finishToUnlock;
                  });
                  if (!_isInstalled && _startTimeMs > 0) {
                    await _checkAppInstallStatus();
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // VIEW 4: TASK SUCCESS POPUP
  // ---------------------------------------------------------------------------
  Widget _buildTaskSuccessBody() {
    final int gemsEarned = widget.installGems > 0 ? widget.installGems : 5;

    return Column(
      key: const ValueKey('taskSuccessView'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          height: 138.h,
          decoration: const BoxDecoration(
            color: Color(0xFFFFE58F),
            border: Border(
              bottom: BorderSide(color: Color(0xFF451010), width: 2.4),
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _SunburstPainter(
                    color: const Color(0xFFFFCC00).withValues(alpha: 0.35),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(top: 18.h),
                child: Container(
                  width: 72.w,
                  height: 72.w,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF451010),
                      width: 2.4,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0xFF451010),
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Image.asset(
                    'assets/icons/diamond.png',
                    width: 40.w,
                    height: 40.w,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(18.w, 16.h, 18.w, 18.h),
          child: Column(
            children: [
              Text(
                '+$gemsEarned Gems!',
                textAlign: TextAlign.center,
                style: GoogleFonts.fredoka(
                  color: const Color(0xFF451010),
                  fontSize: 26.sp,
                  fontWeight: FontWeight.w900,
                ),
              ),
              SizedBox(height: 6.h),
              Text(
                'You\'ve successfully completed Arrow Wave and earned gems—keep going!',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF5A5965),
                  fontSize: 12.5.sp,
                  fontWeight: FontWeight.w600,
                  height: 1.45,
                ),
              ),
              SizedBox(height: 18.h),
              _ArcadeButton(
                title: 'CONTINUE',
                bgColor: const Color(0xFF451010),
                textColor: Colors.white,
                onTap: () {
                  HapticFeedback.lightImpact();
                  setState(() => _popupState = _PopupState.winResult);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStepCard(String index, String title) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 8.5.h),
      margin: EdgeInsets.only(bottom: 7.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color: const Color(0xFF451010),
          width: 1.6,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0xFF451010),
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 24.w,
            height: 24.w,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFFFD84D),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF451010), width: 1.6),
            ),
            child: Text(
              index,
              style: GoogleFonts.fredoka(
                color: const Color(0xFF451010),
                fontSize: 11.5.sp,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Text(
              title,
              style: GoogleFonts.plusJakartaSans(
                color: const Color(0xFF451010),
                fontSize: 12.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // CLAIM HANDLERS (100% INTACT WORKING FLOW)
  // ---------------------------------------------------------------------------
  Future<void> _handleClaimGems() async {
    if (_isClaimed || _isAdLoading) return;

    setState(() => _isAdLoading = true);

    try {
      ArrowWaveSet? verifier;
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        try {
          verifier = await ref.read(
            arrowWaveVerifierProvider(currentUser.uid).future,
          );
          if (verifier != null && verifier.gameEligible == false) {
            CustomToast.showToast(
              context,
              msg: 'Today game limit over, come tomorrow!',
            );
            if (mounted) setState(() => _isAdLoading = false);
            return;
          }
        } catch (_) {}
      }

      final bool hasSavedInstallTask = currentUser != null &&
          ArrowWaveTaskManager.getSavedTask(currentUser.uid) != null;

      final bool isInstallFlow = (verifier?.gameInstallTask == true) ||
          widget.isInstallTask ||
          hasSavedInstallTask;

      if (isInstallFlow) {
        if (mounted) {
          setState(() {
            _isAdLoading = false;
            _popupState = _PopupState.finishToUnlock;
          });
        }
        return;
      }

      if (!mounted || !context.mounted) return;
      bool rewardGranted = false;

      Future<void> executeGemClaim() async {
        if (rewardGranted) return;
        rewardGranted = true;

        final int gemsToClaim = _effectiveGameGems;

        try {
          await CloudFunctions.claimGems(gemsToClaim, false);
          TrackMyUserService.triggerDynamicEvent(
            screen: 'arrow_wave',
            action: 'collect_gem_success',
          );
        } catch (_) {}

        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          ref.invalidate(DashboardService.userDataProvider(user.uid));
          ref.invalidate(DashboardService.superOfferDataProvider(user.uid));
          ref.invalidate(arrowWaveVerifierProvider(user.uid));
        }
        if (!mounted) return;
        setState(() {
          _isClaimed = true;
          _isAdLoading = false;
        });

        CustomToast.showToast(
          context,
          msg: 'Gems Claimed Successfully!',
        );
      }

      final String adType = SplashService.superOfferConfig['adType']
              ?.toString()
              .toLowerCase() ??
          'rewarded';

      if (adType == 'interstitial') {
        await AdManager().showInterstitialAd(
          onClosed: () async {
            await executeGemClaim();
            if (mounted) {
              setState(() => _isAdLoading = false);
            }
          },
        );
      } else {
        await AdManager().showRewardedAd(
          context: context,
          onAdClicked: () async {},
          onReward: () async {
            await executeGemClaim();
          },
          onAdClosed: (_) {
            if (mounted) {
              setState(() => _isAdLoading = false);
            }
          },
          onAdFailed: () {
            if (mounted) {
              setState(() => _isAdLoading = false);
            }
          },
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isAdLoading = false);
      }
    }
  }

  Future<void> _handleWatchAdInInstallTask() async {
    if (_isAdLoading) return;
    HapticFeedback.lightImpact();

    final hasPerm = await ArrowWaveTaskManager.checkPermission();
    if (!hasPerm) {
      if (!mounted) return;
      await _showGameUsagePermissionPopup(
        context: context,
        onAllow: () async {
          await ArrowWaveTaskManager.openSettings();
        },
      );
      return;
    }

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _startTimeMs = nowMs;
    _targetSeconds = ArrowWaveTaskManager.getTargetSeconds(currentUser.uid);

    ArrowWaveTaskManager.startTask(
      userId: currentUser.uid,
      startTimeMs: nowMs,
    );

    setState(() => _isAdLoading = true);

    try {
      final adType = SplashService.superOfferConfig['adType']
              ?.toString()
              .toLowerCase() ??
          'rewarded';

      Future<void> onAdDismissed() async {
        if (!mounted) return;
        setState(() => _isAdLoading = true);

        bool installed = _isInstalled;
        if (!installed) {
          installed = await _checkAppInstallStatus();
        }
        if (!installed) {
          await Future.delayed(const Duration(milliseconds: 700));
          if (mounted) {
            installed = await _checkAppInstallStatus();
          }
        }

        if (mounted) {
          setState(() {
            _isAdLoading = false;
            if (installed || _isInstalled) {
              _popupState = _PopupState.finishToUnlock;
            } else {
              _popupState = _PopupState.taskFailed;
            }
          });
        }
      }

      if (adType == 'interstitial') {
        await AdManager().showInterstitialAd(
          onClosed: () async {
            await onAdDismissed();
          },
        );
      } else {
        await AdManager().showRewardedAd(
          context: context,
          onReward: () async {},
          onAdClicked: () async {},
          onAdClosed: (_) async {
            await onAdDismissed();
          },
          onAdFailed: () {
            if (mounted && context.mounted) {
              setState(() => _isAdLoading = false);
              CustomToast.showToast(
                context,
                msg: 'Ad failed to load. Please check internet and try again.',
              );
            }
          },
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isAdLoading = false);
      }
    }
  }

  Future<void> _executeInstallTaskClaim() async {
    if (_isClaiming || _isClaimed) return;
    if (!_isInstalled || _usedSeconds < _targetSeconds) {
      await _showGameFailedPopup(
        context: context,
        title: 'Task Incomplete!',
        message:
            'Please open and use the installed app for at least ${_targetSeconds}s before claiming. (If game: play 2-3 levels, if app: sign up & explore)',
      );
      return;
    }

    setState(() => _isClaiming = true);
    HapticFeedback.heavyImpact();

    try {
      final int gemsToClaim = _effectiveGameGems;
      await CloudFunctions.claimGems(gemsToClaim, true);
      TrackMyUserService.triggerDynamicEvent(
        screen: 'arrow_wave',
        action: 'collect_gem_success',
      );

      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        ArrowWaveTaskManager.clearTask(currentUser.uid);
        ref.invalidate(DashboardService.userDataProvider(currentUser.uid));
        ref.invalidate(DashboardService.superOfferDataProvider(currentUser.uid));
        ref.invalidate(arrowWaveVerifierProvider(currentUser.uid));
      }

      if (mounted) {
        _usagePollingTimer?.cancel();
        setState(() {
          _isClaimed = true;
          _isClaiming = false;
          _popupState = _PopupState.winResult;
        });
        CustomToast.showToast(
          context,
          msg: '+$gemsToClaim Gems Claimed Successfully!',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isClaiming = false);
        CustomToast.showToast(context, msg: 'Failed to claim reward: $e');
      }
    }
  }

  Future<void> _handleResumeGame() async {
    if (_isAdLoading) return;
    HapticFeedback.lightImpact();
    setState(() => _isAdLoading = true);

    try {
      final adType = SplashService.superOfferConfig['adType']
              ?.toString()
              .toLowerCase() ??
          'rewarded';

      if (adType == 'interstitial') {
        await AdManager().showInterstitialAd(
          onClosed: () {
            if (mounted) {
              Navigator.pop(context);
              widget.onResume?.call();
            }
          },
        );
      } else {
        await AdManager().showRewardedAd(
          context: context,
          onReward: () async {},
          onAdClicked: () async {},
          onAdClosed: (_) {
            if (mounted) {
              Navigator.pop(context);
              widget.onResume?.call();
            }
          },
          onAdFailed: () {
            if (mounted) {
              setState(() => _isAdLoading = false);
              Navigator.pop(context);
              widget.onResume?.call();
            }
          },
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isAdLoading = false);
        Navigator.pop(context);
        widget.onResume?.call();
      }
    }
  }

  void _showHowToPlayDialog() {
    _showArcadeInfoDialog(
      context: context,
      ribbon: 'GUIDE',
      ribbonColor: const Color(0xFFFFD84D),
      heroBg: const Color(0xFFFFF3B0),
      icon: Icons.help_center_rounded,
      iconColor: const Color(0xFF451010),
      title: 'How To Complete?',
      message:
          '1. Tap "WATCH AD".\n2. When the ad plays, tap to open Play Store.\n3. Install the promoted app.\n4. Use the app for at least 30 seconds.\n5. Come back and claim your gems!',
      primaryTitle: 'GOT IT!',
      primaryBg: const Color(0xFFFFC83D),
      primaryText: const Color(0xFF451010),
    );
  }
}

// ---------------------------------------------------------------------------
// 3D ARCADE HELPER POPUPS (PERMISSION / FAILED / GUIDE)
// ---------------------------------------------------------------------------

Future<void> _showGameUsagePermissionPopup({
  required BuildContext context,
  required VoidCallback onAllow,
}) {
  return _showArcadeInfoDialog(
    context: context,
    ribbon: 'PERMISSION',
    ribbonColor: const Color(0xFFFFD84D),
    heroBg: const Color(0xFFFFF3B0),
    icon: Icons.verified_user_rounded,
    iconColor: const Color(0xFF451010),
    title: 'Usage Access Needed',
    message:
        'Allow Usage Access permission so we can verify your app time and credit your gems automatically.',
    primaryTitle: 'ALLOW NOW',
    primaryBg: const Color(0xFFFFC83D),
    primaryText: const Color(0xFF451010),
    secondaryTitle: 'NOT NOW',
    onPrimary: onAllow,
  );
}

Future<void> _showGameFailedPopup({
  required BuildContext context,
  required String title,
  required String message,
}) {
  return _showArcadeInfoDialog(
    context: context,
    ribbon: 'WAIT!',
    ribbonColor: const Color(0xFFFF5A5F),
    ribbonText: Colors.white,
    heroBg: const Color(0xFFFFE0E0),
    icon: Icons.hourglass_top_rounded,
    iconColor: const Color(0xFFFF4D4F),
    title: title,
    message: message,
    primaryTitle: 'OK, GOT IT',
    primaryBg: const Color(0xFFFF5A5F),
    primaryText: Colors.white,
  );
}

Future<void> _showArcadeInfoDialog({
  required BuildContext context,
  required String ribbon,
  required Color ribbonColor,
  Color ribbonText = const Color(0xFF451010),
  required Color heroBg,
  required IconData icon,
  required Color iconColor,
  required String title,
  required String message,
  required String primaryTitle,
  required Color primaryBg,
  required Color primaryText,
  String? secondaryTitle,
  VoidCallback? onPrimary,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: const Color(0xFF451010).withValues(alpha: 0.45),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(horizontal: 22.w),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Container(
            width: double.infinity,
            margin: EdgeInsets.only(top: 20.h),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFDF7),
              borderRadius: BorderRadius.circular(28.r),
              border: Border.all(color: const Color(0xFF451010), width: 2.6),
              boxShadow: const [
                BoxShadow(color: Color(0xFF451010), offset: Offset(0, 7)),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: double.infinity,
                  height: 112.h,
                  decoration: BoxDecoration(
                    color: heroBg,
                    border: const Border(
                      bottom: BorderSide(color: Color(0xFF451010), width: 2.4),
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _SunburstPainter(
                            color: ribbonColor.withValues(alpha: 0.22),
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.only(top: 16.h),
                        child: Container(
                          width: 60.w,
                          height: 60.w,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFF451010),
                              width: 2.2,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0xFF451010),
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Icon(icon, color: iconColor, size: 30.sp),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(18.w, 16.h, 18.w, 18.h),
                  child: Column(
                    children: [
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.fredoka(
                          color: const Color(0xFF451010),
                          fontSize: 21.sp,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      SizedBox(height: 8.h),
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(12.w),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14.r),
                          border: Border.all(
                            color: const Color(0xFF451010),
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          message,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF4B4A52),
                            fontSize: 12.sp,
                            fontWeight: FontWeight.w600,
                            height: 1.48,
                          ),
                        ),
                      ),
                      SizedBox(height: 16.h),
                      Row(
                        children: [
                          if (secondaryTitle != null) ...[
                            Expanded(
                              child: _ArcadeButton(
                                title: secondaryTitle,
                                bgColor: Colors.white,
                                textColor: const Color(0xFF451010),
                                onTap: () => Navigator.of(ctx).pop(),
                              ),
                            ),
                            SizedBox(width: 10.w),
                          ],
                          Expanded(
                            child: _ArcadeButton(
                              title: primaryTitle,
                              bgColor: primaryBg,
                              textColor: primaryText,
                              onTap: () {
                                Navigator.of(ctx).pop();
                                onPrimary?.call();
                              },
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
          Positioned(
            top: 0,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 22.w, vertical: 7.h),
              decoration: BoxDecoration(
                color: ribbonColor,
                borderRadius: BorderRadius.circular(16.r),
                border: Border.all(color: const Color(0xFF451010), width: 2.2),
                boxShadow: const [
                  BoxShadow(color: Color(0xFF451010), offset: Offset(0, 3)),
                ],
              ),
              child: Text(
                ribbon,
                style: GoogleFonts.fredoka(
                  color: ribbonText,
                  fontSize: 14.5.sp,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// 3D ARCADE UI BUILDING BLOCKS
// ---------------------------------------------------------------------------

class _ScoreTile extends StatelessWidget {
  const _ScoreTile({
    required this.label,
    required this.labelColor,
    required this.bgColor,
    required this.child,
    this.borderColor = const Color(0xFF451010),
  });

  final String label;
  final Color labelColor;
  final Color bgColor;
  final Widget child;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(vertical: 9.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: borderColor, width: 2.2),
        boxShadow: const [
          BoxShadow(color: Color(0xFF451010), offset: Offset(0, 3)),
        ],
      ),
      child: Column(
        children: [
          Text(
            label,
            style: GoogleFonts.fredoka(
              color: labelColor,
              fontSize: 10.sp,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
          SizedBox(height: 2.h),
          child,
        ],
      ),
    );
  }
}

class _ArcadeStar extends StatelessWidget {
  const _ArcadeStar({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Icon(Icons.star_rounded, color: const Color(0xFF451010), size: size + 8),
        Icon(Icons.star_rounded, color: const Color(0xFFFFC107), size: size),
      ],
    );
  }
}

class _SunburstPainter extends CustomPainter {
  final Color color;
  _SunburstPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height * 0.56);
    final double radius = size.width * 0.9;
    final Paint paint = Paint()..color = color;
    const int rays = 12;
    for (int i = 0; i < rays; i++) {
      final double start = (i * 2 * math.pi) / rays;
      final Path path = Path()
        ..moveTo(center.dx, center.dy)
        ..arcTo(
          Rect.fromCircle(center: center, radius: radius),
          start,
          math.pi / rays,
          false,
        )
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SunburstPainter oldDelegate) => false;
}

class _ArcadeButton extends StatelessWidget {
  final String title;
  final VoidCallback onTap;
  final Color bgColor;
  final List<Color>? gradientColors;
  final Color borderColor;
  final Color shadowColor;
  final Color textColor;
  final Widget? prefix;
  final bool isLoading;
  final bool showAdBadge;
  final double height;
  final double borderRadius;

  const _ArcadeButton({
    required this.title,
    required this.onTap,
    required this.bgColor,
    this.gradientColors,
    this.borderColor = const Color(0xFF451010),
    this.shadowColor = const Color(0xFF451010),
    required this.textColor,
    this.prefix,
    this.isLoading = false,
    this.showAdBadge = false,
    this.height = 46,
    this.borderRadius = 18,
  });

  @override
  Widget build(BuildContext context) {
    return _PopScaleButton(
      enablePulse: showAdBadge && !isLoading,
      onTap: isLoading ? () {} : onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: double.infinity,
            height: height.h,
            decoration: BoxDecoration(
              color: gradientColors == null ? bgColor : null,
              gradient: gradientColors != null
                  ? LinearGradient(
                      colors: gradientColors!,
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    )
                  : null,
              borderRadius: BorderRadius.circular(borderRadius.r),
              border: Border.all(
                color: borderColor,
                width: 2.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: shadowColor,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: isLoading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      valueColor: AlwaysStoppedAnimation<Color>(textColor),
                    ),
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (prefix != null) ...[
                          prefix!,
                          SizedBox(width: 7.w),
                        ],
                        Text(
                          title,
                          maxLines: 1,
                          style: GoogleFonts.fredoka(
                            color: textColor,
                            fontSize: 15.sp,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          if (showAdBadge)
            Positioned(
              top: -8.h,
              right: 8.w,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.5.h),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFD84D),
                  borderRadius: BorderRadius.circular(10.r),
                  border: Border.all(
                    color: const Color(0xFF451010),
                    width: 1.8,
                  ),
                ),
                child: Text(
                  'AD',
                  style: GoogleFonts.fredoka(
                    color: const Color(0xFF451010),
                    fontSize: 8.5.sp,
                    fontWeight: FontWeight.w900,
                    height: 1.0,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PopScaleButton extends StatefulWidget {
  const _PopScaleButton({
    required this.onTap,
    required this.child,
    this.enablePulse = false,
  });

  final VoidCallback onTap;
  final Widget child;
  final bool enablePulse;

  @override
  State<_PopScaleButton> createState() => _PopScaleButtonState();
}

class _PopScaleButtonState extends State<_PopScaleButton>
    with TickerProviderStateMixin {
  late final AnimationController _pressController;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _pressOffsetAnimation;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 110),
      reverseDuration: const Duration(milliseconds: 160),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.92).animate(
      CurvedAnimation(
        parent: _pressController,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeOutBack,
      ),
    );
    _pressOffsetAnimation = Tween<double>(begin: 0.0, end: 3.0).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeOutCubic),
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.03).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    if (widget.enablePulse) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _PopScaleButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enablePulse && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!widget.enablePulse && _pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.value = 0.0;
    }
  }

  @override
  void dispose() {
    _pressController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        HapticFeedback.lightImpact();
        _pressController.forward();
      },
      onTapUp: (_) {
        _pressController.reverse();
        widget.onTap();
      },
      onTapCancel: () => _pressController.reverse(),
      child: AnimatedBuilder(
        animation: Listenable.merge([_pressController, _pulseController]),
        builder: (context, child) {
          final double combinedScale =
              _scaleAnimation.value * (widget.enablePulse ? _pulseAnimation.value : 1.0);
          return Transform.translate(
            offset: Offset(0, _pressOffsetAnimation.value),
            child: Transform.scale(
              scale: combinedScale,
              child: child,
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}


class _CrownPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    // Green laurel leaves flanking the royal crown
    final Paint leafPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF4ADE80), Color(0xFF15803D)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    final Path leftLeaf = Path()
      ..moveTo(w * 0.12, h * 0.86)
      ..quadraticBezierTo(-w * 0.04, h * 0.62, w * 0.02, h * 0.42)
      ..quadraticBezierTo(w * 0.14, h * 0.52, w * 0.16, h * 0.86)
      ..close();
    final Path rightLeaf = Path()
      ..moveTo(w * 0.88, h * 0.86)
      ..quadraticBezierTo(w * 1.04, h * 0.62, w * 0.98, h * 0.42)
      ..quadraticBezierTo(w * 0.86, h * 0.52, w * 0.84, h * 0.86)
      ..close();
    canvas.drawPath(leftLeaf, leafPaint);
    canvas.drawPath(rightLeaf, leafPaint);
    final Paint leafStroke = Paint()
      ..color = const Color(0xFF14532D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawPath(leftLeaf, leafStroke);
    canvas.drawPath(rightLeaf, leafStroke);

    final Path crown = Path()
      ..moveTo(w * 0.10, h * 0.88)
      ..lineTo(w * 0.06, h * 0.28)
      ..lineTo(w * 0.29, h * 0.56)
      ..lineTo(w * 0.50, h * 0.10)
      ..lineTo(w * 0.71, h * 0.56)
      ..lineTo(w * 0.94, h * 0.28)
      ..lineTo(w * 0.90, h * 0.88)
      ..close();

    canvas.drawPath(
      crown,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFE566), Color(0xFFFFB800)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    canvas.drawPath(
      crown,
      Paint()
        ..color = const Color(0xFF451010)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeJoin = StrokeJoin.round,
    );

    // Royal jewels & golden crown tips
    canvas.drawCircle(Offset(w * 0.50, h * 0.62), 3.0, Paint()..color = const Color(0xFFE11D48));
    canvas.drawCircle(Offset(w * 0.28, h * 0.68), 2.0, Paint()..color = const Color(0xFF10B981));
    canvas.drawCircle(Offset(w * 0.72, h * 0.68), 2.0, Paint()..color = const Color(0xFF10B981));
    canvas.drawCircle(Offset(w * 0.50, h * 0.10), 2.6, Paint()..color = const Color(0xFFFFE566));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ConfettiPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    final List<Offset> positions = [
      Offset(w * 0.10, h * 0.22),
      Offset(w * 0.22, h * 0.14),
      Offset(w * 0.88, h * 0.24),
      Offset(w * 0.78, h * 0.14),
      Offset(w * 0.14, h * 0.72),
      Offset(w * 0.85, h * 0.74),
      Offset(w * 0.26, h * 0.84),
      Offset(w * 0.72, h * 0.86),
    ];
    final List<Color> colors = [
      const Color(0xFFFF5A5F),
      const Color(0xFF10B981),
      const Color(0xFF650D12),
      const Color(0xFFFFB800),
      const Color(0xFF3B82F6),
      const Color(0xFF10B981),
      const Color(0xFFFF5A5F),
      const Color(0xFF650D12),
    ];

    for (int i = 0; i < positions.length; i++) {
      final Paint p = Paint()..color = colors[i].withValues(alpha: 0.75);
      if (i.isEven) {
        canvas.drawCircle(positions[i], 3.2, p);
      } else {
        canvas.save();
        canvas.translate(positions[i].dx, positions[i].dy);
        canvas.rotate(0.5 * i);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-4, -2, 8, 4),
            const Radius.circular(1.5),
          ),
          p,
        );
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}


class _FoldedRibbonBanner extends StatelessWidget {
  const _FoldedRibbonBanner({
    required this.width,
    required this.height,
    required this.topColor,
    required this.bottomColor,
    required this.borderColor,
    required this.child,
  });

  final double width;
  final double height;
  final Color topColor;
  final Color bottomColor;
  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _RibbonPainter(
                topColor: topColor,
                bottomColor: bottomColor,
                borderColor: borderColor,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: 3.h),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  const _RibbonPainter({
    required this.topColor,
    required this.bottomColor,
    required this.borderColor,
  });

  final Color topColor;
  final Color bottomColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Left & right folded ribbon tails
    final Paint tailPaint = Paint()..color = bottomColor;
    final Path leftTail = Path()
      ..moveTo(w * 0.14, h * 0.28)
      ..lineTo(0, h * 0.28)
      ..lineTo(w * 0.05, h * 0.56)
      ..lineTo(0, h * 0.86)
      ..lineTo(w * 0.14, h * 0.86)
      ..close();
    final Path rightTail = Path()
      ..moveTo(w * 0.86, h * 0.28)
      ..lineTo(w, h * 0.28)
      ..lineTo(w * 0.95, h * 0.56)
      ..lineTo(w, h * 0.86)
      ..lineTo(w * 0.86, h * 0.86)
      ..close();
    canvas.drawPath(leftTail, tailPaint);
    canvas.drawPath(rightTail, tailPaint);

    // Tail stroke
    final Paint strokePaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(leftTail, strokePaint);
    canvas.drawPath(rightTail, strokePaint);

    // Main curved center banner
    final RRect body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.08, 0, w * 0.84, h * 0.82),
      Radius.circular(h * 0.35),
    );
    canvas.drawRRect(
      body.shift(const Offset(0, 3)),
      Paint()..color = const Color(0xFF451010),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = LinearGradient(
          colors: [topColor, bottomColor],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(w * 0.08, 0, w * 0.84, h * 0.82)),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _RibbonPainter oldDelegate) => false;
}

class _HorizontalStatCard extends StatelessWidget {
  const _HorizontalStatCard({
    required this.label,
    required this.value,
    required this.bgColor,
    required this.borderColor,
    required this.shadowColor,
    required this.labelColor,
    required this.valueColor,
    required this.iconWidget,
  });

  final String label;
  final String value;
  final Color bgColor;
  final Color borderColor;
  final Color shadowColor;
  final Color labelColor;
  final Color valueColor;
  final Widget iconWidget;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 9.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: borderColor, width: 2.2),
        boxShadow: [
          BoxShadow(color: shadowColor, offset: const Offset(0, 3.5)),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          iconWidget,
          SizedBox(width: 7.w),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: GoogleFonts.fredoka(
                    color: labelColor,
                    fontSize: 10.sp,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    height: 1.0,
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.fredoka(
                    color: valueColor,
                    fontSize: 21.sp,
                    fontWeight: FontWeight.w900,
                    height: 1.05,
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

class _SideSparks extends StatelessWidget {
  const _SideSparks({required this.isLeft});
  final bool isLeft;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 4.w),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.rotate(
            angle: isLeft ? 0.35 : -0.35,
            child: Container(
              width: 10.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: const Color(0xFFFFD000),
                borderRadius: BorderRadius.circular(4.r),
              ),
            ),
          ),
          SizedBox(height: 5.h),
          Transform.rotate(
            angle: isLeft ? -0.25 : 0.25,
            child: Container(
              width: 12.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: const Color(0xFFFFB800),
                borderRadius: BorderRadius.circular(4.r),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


class _BottomCornerDecorPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    // Mini golden coins in bottom-left & bottom-right corners
    void drawMiniCoin(Offset center, double r) {
      canvas.drawCircle(center, r, Paint()..color = const Color(0xFFFFD000));
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = const Color(0xFFB45309)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      canvas.drawCircle(center, r * 0.55, Paint()..color = const Color(0xFFFFF3B0));
    }

    // Mini blue/gold crystals
    void drawMiniCrystal(Offset center, Color fill) {
      final Path p = Path()
        ..moveTo(center.dx, center.dy - 6)
        ..lineTo(center.dx + 4.5, center.dy)
        ..lineTo(center.dx, center.dy + 6)
        ..lineTo(center.dx - 4.5, center.dy)
        ..close();
      canvas.drawPath(p, Paint()..color = fill);
    }

    drawMiniCoin(Offset(w * 0.08, h * 0.80), 6.5);
    drawMiniCoin(Offset(w * 0.92, h * 0.78), 6.5);
    drawMiniCrystal(Offset(w * 0.14, h * 0.66), const Color(0xFF38BDF8));
    drawMiniCrystal(Offset(w * 0.86, h * 0.64), const Color(0xFF38BDF8));
    drawMiniCrystal(Offset(w * 0.05, h * 0.55), const Color(0xFFFFB800));
    drawMiniCrystal(Offset(w * 0.95, h * 0.54), const Color(0xFFFF5A5F));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}


class _GoldenWingsRingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final Offset center = Offset(w / 2, h / 2);

    // 1. Blue-purple magical radial glow behind the diamond
    canvas.drawCircle(
      center,
      h * 0.48,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF8B5CF6).withValues(alpha: 0.35),
            const Color(0xFF38BDF8).withValues(alpha: 0.22),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: h * 0.52)),
    );

    // 2. Golden angel wings on left and right
    void drawWing({required bool isLeft}) {
      final double dir = isLeft ? -1.0 : 1.0;
      final Path wing = Path()
        ..moveTo(center.dx + dir * 24, center.dy + 6)
        ..cubicTo(
          center.dx + dir * 48,
          center.dy - 26,
          center.dx + dir * 90,
          center.dy - 36,
          center.dx + dir * 98,
          center.dy - 14,
        )
        ..cubicTo(
          center.dx + dir * 82,
          center.dy - 4,
          center.dx + dir * 92,
          center.dy + 4,
          center.dx + dir * 80,
          center.dy + 12,
        )
        ..cubicTo(
          center.dx + dir * 68,
          center.dy + 14,
          center.dx + dir * 72,
          center.dy + 22,
          center.dx + dir * 56,
          center.dy + 22,
        )
        ..quadraticBezierTo(
          center.dx + dir * 36,
          center.dy + 22,
          center.dx + dir * 22,
          center.dy + 12,
        )
        ..close();

      canvas.drawPath(
        wing,
        Paint()
          ..shader = LinearGradient(
            colors: const [Color(0xFFFFF3B0), Color(0xFFFFD000), Color(0xFFD97706)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ).createShader(Rect.fromCenter(center: center, width: w, height: h)),
      );
      canvas.drawPath(
        wing,
        Paint()
          ..color = const Color(0xFF92400E)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round,
      );
    }

    drawWing(isLeft: true);
    drawWing(isLeft: false);

    // 3. Thin glowing golden elliptical ring around the diamond
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-0.16);
    final Rect oval = Rect.fromCenter(center: Offset.zero, width: 108, height: 54);
    canvas.drawOval(
      oval,
      Paint()
        ..color = const Color(0xFFFFD000).withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawOval(
      oval,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFF3B0), Color(0xFFFFD000), Color(0xFFFFB800)],
        ).createShader(oval)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );
    canvas.restore();

    // 4. Magical sparkles around ring
    void drawSpark(Offset pt, Color color, double r) {
      final Path p = Path()
        ..moveTo(pt.dx, pt.dy - r)
        ..lineTo(pt.dx + r * 0.35, pt.dy - r * 0.35)
        ..lineTo(pt.dx + r, pt.dy)
        ..lineTo(pt.dx + r * 0.35, pt.dy + r * 0.35)
        ..lineTo(pt.dx, pt.dy + r)
        ..lineTo(pt.dx - r * 0.35, pt.dy + r * 0.35)
        ..lineTo(pt.dx - r, pt.dy)
        ..lineTo(pt.dx - r * 0.35, pt.dy - r * 0.35)
        ..close();
      canvas.drawPath(p, Paint()..color = color);
    }

    drawSpark(Offset(center.dx - 44, center.dy - 26), const Color(0xFF38BDF8), 5.5);
    drawSpark(Offset(center.dx + 46, center.dy - 24), const Color(0xFFFFD000), 6.0);
    drawSpark(Offset(center.dx - 38, center.dy + 26), const Color(0xFFFFD000), 4.5);
    drawSpark(Offset(center.dx + 42, center.dy + 25), const Color(0xFFA78BFA), 5.0);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
