import 'dart:async';
import 'dart:math';

import 'package:auto_route/annotations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:firebase_auth/firebase_auth.dart';
import '../../../../../services/ad_manager.dart';
import '../../../../../services/analytics_service.dart';
import '../../../../../utils/constant/constant.dart';
import '../../../../b_splash_stage/splash_service.dart';
import '../../../provider/dashboard_provider.dart';
import '../../../../../widgets/common/custom_toast.dart';
import 'arrow_wave_provider.dart';
import 'arrow_wave_task_manager.dart';
import 'game_popup.dart';

// ==========================================
// 1. DATA STRUCTURES & PARTICLES
// ==========================================

class _SparkParticle {
  double x;
  double y;
  double vx;
  double vy;
  Color color;
  double life = 1.0;
  double size;

  _SparkParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.color,
    required this.size,
  });
}

class _FloatingScore {
  double x;
  double y;
  final String text;
  final Color color;
  double opacity = 1.0;
  double life = 1.0;

  _FloatingScore({
    required this.x,
    required this.y,
    required this.text,
    required this.color,
  });
}

class _WaveBarObstacle {
  double worldX;
  double y;
  double width;
  double height;
  bool hasRing;
  double ringY;
  bool scored = false;

  _WaveBarObstacle({
    required this.worldX,
    required this.y,
    required this.width,
    required this.height,
    this.hasRing = false,
    this.ringY = 0.0,
  });
}

class _WaveCoin {
  double worldX;
  double y;
  final bool isGem;
  bool collected = false;

  _WaveCoin({required this.worldX, required this.y, this.isGem = false});
}

class _WaveSpikeRamp {
  double worldX;
  double width;
  double height;
  bool isTop;

  _WaveSpikeRamp({
    required this.worldX,
    required this.width,
    required this.height,
    required this.isTop,
  });
}

// ==========================================
// 2. MAIN ARROW WAVE SCREEN
// ==========================================

@RoutePage()
class ArrowWaveScreen extends ConsumerStatefulWidget {
  const ArrowWaveScreen({
    super.key,
    required this.userId,
    required this.gameGems,
    required this.installGems,
    required this.dailyGemsForInstall,
    required this.gemsRequired,
  });

  final String userId;
  final int gameGems;
  final int installGems;
  final int dailyGemsForInstall;
  final int gemsRequired;

  @override
  ConsumerState<ArrowWaveScreen> createState() => _ArrowWaveScreenState();
}

class _ArrowWaveScreenState extends ConsumerState<ArrowWaveScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final Random _random = Random();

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

  // Arrow Wave Palette (Vibrant Pastel Gaming Colors)
  static const List<Color> _towerPalette = [
    Color(0xFFFF7A8A), // Coral Pink
    Color(0xFFFFB347), // Mango Amber
    Color(0xFFFFD84D), // Sunny Gold
    Color(0xFF4AD295), // Mint Emerald
    Color(0xFF4FC3F7), // Sky Blue
    Color(0xFF8C7AE6), // Periwinkle Purple
    Color(0xFFFF8EC7), // Bubblegum Rose
    Color(0xFF2DD4BF), // Aqua Teal
  ];

  // Neon Wave Game State
  static const double _wavePlayerScreenX = 88.0;
  static const double _waveScrollSpeed = 3.8;
  static const double _waveSlopeSpeed = 3.8;
  bool _isHoldingWave = false;
  double _waveY = 220.0;
  double _worldScrollX = 0.0;
  double _nextSpawnWorldX = 320.0;
  int _waveInvulnTicks = 0;
  final List<Offset> _waveTrail = [];
  final List<_WaveBarObstacle> _waveBars = [];
  final List<_WaveCoin> _waveCoins = [];
  final List<_WaveSpikeRamp> _waveRamps = [];
  double _cameraY = 0.0;
  double _boardWidth = 360.0;
  double _boardHeight = 520.0;
  bool _isCountingDown = false;
  int _countdownNumber = 3;

  // Game Progress State (100% preserved flow)
  bool _gameStarted = false;
  bool _isGameOver = false;
  bool _isGameWon = false;
  int _score = 0;
  int _targetScore = 100;
  int _movesLeft = 5;
  int _comboCount = 0;

  // Settings
  final bool _isVibrateOn = true;

  // Visual Effects Lists
  final List<_SparkParticle> _sparks = [];
  final List<_FloatingScore> _floatingScores = [];

  // Animation Controllers
  late AnimationController _gameLoopController;
  late AnimationController _startScreenEntranceController;
  late AnimationController _buttonPulseController;
  late Animation<double> _buttonScaleAnimation;
  late AnimationController _splashFloatController;
  late AnimationController _countdownAnimController;
  late Animation<double> _countdownScaleAnim;

  ArrowWaveTaskManager get _taskMgr => ArrowWaveTaskManager.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    // Pre-fetch daily limits so Redis & server state are ready immediately
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.userId.isNotEmpty) {
        ref.read(arrowWaveVerifierProvider(widget.userId));
        _taskMgr.initUserTask(widget.userId);
      }
    });

    _taskMgr.addListener(_onTaskUpdate);

    _startScreenEntranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..forward();

    _buttonPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..repeat(reverse: true);

    _buttonScaleAnimation = Tween<double>(begin: 1.0, end: 1.04).animate(
      CurvedAnimation(parent: _buttonPulseController, curve: Curves.easeInOut),
    );

    _splashFloatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _countdownAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _countdownScaleAnim = Tween<double>(begin: 0.2, end: 1.0).animate(
      CurvedAnimation(
        parent: _countdownAnimController,
        curve: Curves.elasticOut,
      ),
    );

    _gameLoopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 16),
    )..addListener(_tickGame);
    _gameLoopController.repeat();

    _setupNewGameRound();
  }

  void _onTaskUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (widget.userId.isNotEmpty) {
        if (!_taskMgr.isInstalled && _taskMgr.startTimeMs > 0) {
          _taskMgr.checkInstallStatus();
        } else if (_taskMgr.isInstalled) {
          _taskMgr.pollUsage();
        }
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _taskMgr.removeListener(_onTaskUpdate);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
      ),
    );
    _countdownAnimController.dispose();
    _splashFloatController.dispose();
    _gameLoopController.dispose();
    _startScreenEntranceController.dispose();
    _buttonPulseController.dispose();
    super.dispose();
  }

  // ==========================================
  // 3. GAME INITIALIZATION & SETUP
  // ==========================================

  void _pickRandomTargetScore() {
    final config = SplashService.superOfferConfig;
    final rawTargetScores = config['targetScores'];
    List<int> scoresList = [10, 20, 30];

    if (rawTargetScores is List) {
      scoresList = rawTargetScores
          .map((item) => int.tryParse(item.toString()) ?? 0)
          .where((n) => n > 0)
          .toList();
    } else if (rawTargetScores is String) {
      scoresList = rawTargetScores
          .split(',')
          .map((item) => int.tryParse(item.trim()) ?? 0)
          .where((n) => n > 0)
          .toList();
    }

    if (scoresList.isEmpty) {
      scoresList = [10, 20, 30];
    }

    final chosen = scoresList[_random.nextInt(scoresList.length)];
    _targetScore = chosen > 0 ? chosen : 10;
  }

  Color _colorForLevel(int level) => _towerPalette[level % _towerPalette.length];

  void _setupNewGameRound() {
    _pickRandomTargetScore();
    _movesLeft = 5;
    _score = 0;
    _comboCount = 0;
    _isGameOver = false;
    _isGameWon = false;
    _isHoldingWave = false;
    _waveY = (_boardHeight > 80 ? _boardHeight * 0.5 : 220.0);
    _worldScrollX = 0.0;
    _nextSpawnWorldX = 340.0;
    _waveInvulnTicks = 0;
    _cameraY = 0.0;
    _waveTrail.clear();
    _waveBars.clear();
    _waveCoins.clear();
    _waveRamps.clear();
    _sparks.clear();
    _floatingScores.clear();
  }

  void _spawnWaveSegment() {
    final double safeH = _boardHeight > 180 ? _boardHeight : 480.0;
    final double barW = 135.0 + _random.nextDouble() * 55.0;
    final double barH = 26.0;
    // Place bar in upper, middle, or lower lane leaving generous clearance
    final double minBarY = 58.0;
    final double maxBarY = max(minBarY + 20.0, safeH - 84.0);
    final double barY = minBarY + _random.nextDouble() * (maxBarY - minBarY);

    final bool addRing = _random.nextBool();
    final double ringY = barY > safeH * 0.5
        ? max(44.0, barY - 68.0)
        : min(safeH - 44.0, barY + barH + 68.0);

    _waveBars.add(
      _WaveBarObstacle(
        worldX: _nextSpawnWorldX,
        y: barY,
        width: barW,
        height: barH,
        hasRing: addRing,
        ringY: ringY,
      ),
    );

    // Place golden star coin in a safe reachable lane opposite the bar
    final double coinY = barY > safeH * 0.5
        ? (barY * 0.45).clamp(48.0, safeH - 52.0)
        : ((barY + barH + safeH) * 0.5).clamp(48.0, safeH - 52.0);
    _waveCoins.add(
      _WaveCoin(
        worldX: _nextSpawnWorldX + barW * 0.55,
        y: coinY,
        isGem: _random.nextDouble() < 0.4,
      ),
    );

    // Occasional top or bottom neon ramp
    if (_random.nextDouble() < 0.65) {
      final bool isTop = barY > safeH * 0.5;
      _waveRamps.add(
        _WaveSpikeRamp(
          worldX: _nextSpawnWorldX + 20.0,
          width: 110.0 + _random.nextDouble() * 40.0,
          height: 36.0 + _random.nextDouble() * 14.0,
          isTop: isTop,
        ),
      );
    }

    _nextSpawnWorldX += barW + 175.0 + _random.nextDouble() * 45.0;
  }

  void _startGame() {
    final verifier = ref.read(arrowWaveVerifierProvider(widget.userId)).value;
    if (verifier != null && verifier.gameEligible == false) {
      CustomToast.showToast(
        context,
        msg: 'Today game limit over, come tomorrow!',
      );
      return;
    }
    AnalyticsService.logCustomEvent('arrow_wave_game_started');
    _triggerHaptic(HapticFeedbackType.medium);
    _setupNewGameRound();

    setState(() {
      _gameStarted = true;
      _isCountingDown = true;
      _countdownNumber = 3;
    });

    _countdownAnimController.forward(from: 0.0);

    Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || !_gameStarted) {
        timer.cancel();
        return;
      }

      if (_countdownNumber > 1) {
        setState(() {
          _countdownNumber--;
        });
        _triggerHaptic(HapticFeedbackType.light);
        _countdownAnimController.forward(from: 0.0);
      } else {
        timer.cancel();
        setState(() {
          _isCountingDown = false;
        });
        _triggerHaptic(HapticFeedbackType.heavy);
      }
    });
  }

  void _triggerHaptic(HapticFeedbackType type) {
    if (!_isVibrateOn) return;
    switch (type) {
      case HapticFeedbackType.light:
        HapticFeedback.lightImpact();
        break;
      case HapticFeedbackType.medium:
        HapticFeedback.mediumImpact();
        break;
      case HapticFeedbackType.heavy:
        HapticFeedback.heavyImpact();
        break;
    }
  }

  // ==========================================
  // 4. NEON WAVE INPUT & HIT HANDLERS
  // ==========================================

  void _setWaveHold(bool holding) {
    if (!_gameStarted || _isCountingDown || _isGameOver || _isGameWon) return;
    if (_isHoldingWave != holding) {
      _isHoldingWave = holding;
      if (holding) {
        _triggerHaptic(HapticFeedbackType.light);
      }
    }
  }

  void _awardWavePoints(double screenX, double screenY, {bool isCoin = false}) {
    _score += 10;
    _comboCount++;
    _triggerHaptic(isCoin ? HapticFeedbackType.medium : HapticFeedbackType.light);
    _spawnSparks(
      screenX,
      screenY,
      isCoin ? const Color(0xFFFFCC00) : const Color(0xFFE845FF),
      count: isCoin ? 14 : 8,
    );
    _spawnScoreText(
      screenX,
      screenY - 10,
      isCoin ? '+10 COIN!' : '+10',
      const Color(0xFFFFCC00),
    );

    if (_score >= _targetScore) {
      _isGameWon = true;
      setState(() {});
      _onGameWon();
      return;
    }
    setState(() {});
  }

  void _handleWaveHit() {
    _comboCount = 0;
    _movesLeft--;
    _isHoldingWave = false;
    _triggerHaptic(HapticFeedbackType.heavy);
    _spawnSparks(
      _wavePlayerScreenX,
      _waveY,
      const Color(0xFFEF4444),
      count: 14,
    );
    _spawnScoreText(
      _wavePlayerScreenX + 20,
      _waveY,
      'HIT! -1',
      const Color(0xFFEF4444),
    );

    if (_movesLeft <= 0) {
      _isGameOver = true;
      setState(() {});
      _onGameOver();
      return;
    }

    _waveInvulnTicks = 60;
    _waveY = (_boardHeight > 80 ? _boardHeight * 0.5 : 220.0);
    setState(() {});
  }

  // ==========================================
  // 5. VICTORY & GAME OVER HANDLERS (INTACT FLOW)
  // ==========================================

  void _onGameWon() {
    for (int i = 0; i < 42; i++) {
      final angle = _random.nextDouble() * 2 * pi;
      final speed = 3.0 + _random.nextDouble() * 8.5;
      _sparks.add(
        _SparkParticle(
          x: _boardWidth / 2,
          y: _boardHeight * 0.35,
          vx: cos(angle) * speed,
          vy: sin(angle) * speed - 2.0,
          color: _towerPalette[_random.nextInt(_towerPalette.length)],
          size: 5.5,
        ),
      );
    }
    _showResultPopup(isWin: true);
  }

  void _onGameOver() {
    _showResultPopup(isWin: false);
  }

  void _showResultPopup({required bool isWin}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => GameResultPopup(
        isWin: isWin,
        score: _score,
        stars: isWin ? 3 : 1,
        gameGems: _effectiveGameGems,
        installGems: widget.installGems,
        dailyGems: 0,
        dailyGemsForInstall: widget.dailyGemsForInstall,
        isInstallTask: false,
        onResume: !isWin
            ? () {
                setState(() {
                  _movesLeft = max(_movesLeft, 0) + 5;
                  _isGameOver = false;
                  _gameStarted = true;
                  _isHoldingWave = false;
                  _waveInvulnTicks = 60;
                  _waveY = (_boardHeight > 80 ? _boardHeight * 0.5 : 220.0);
                });
              }
            : null,
        onRestart: () {
          setState(() {
            _setupNewGameRound();
            _gameStarted = false;
          });
        },
        onHome: () {
          if (mounted && Navigator.canPop(context)) {
            Navigator.pop(context);
          }
        },
      ),
    );
  }

  // ==========================================
  // 6. GAME LOOP & PARTICLES
  // ==========================================

  void _spawnSparks(double originX, double originY, Color color, {int count = 10}) {
    if (_sparks.length > 40) return;
    for (int i = 0; i < count; i++) {
      final angle = -pi / 2 + (_random.nextDouble() - 0.5) * 1.8;
      final speed = 2.8 + _random.nextDouble() * 5.8;
      _sparks.add(
        _SparkParticle(
          x: originX,
          y: originY,
          vx: cos(angle) * speed,
          vy: sin(angle) * speed,
          color: color,
          size: 3.5 + _random.nextDouble() * 3.0,
        ),
      );
    }
  }

  void _spawnScoreText(double originX, double originY, String text, Color color) {
    if (_floatingScores.length > 6) {
      _floatingScores.removeAt(0);
    }
    _floatingScores.add(
      _FloatingScore(
        x: originX.clamp(70.0, max(70.0, _boardWidth - 70.0)),
        y: originY.clamp(50.0, max(50.0, _boardHeight - 50.0)),
        text: text,
        color: color,
      ),
    );
  }

  void _tickGame() {
    if (!mounted) return;

    if (_gameStarted && !_isCountingDown && !_isGameOver && !_isGameWon) {
      _worldScrollX += _waveScrollSpeed;
      _waveY += _isHoldingWave ? -_waveSlopeSpeed : _waveSlopeSpeed;

      final double playerWorldX = _worldScrollX + _wavePlayerScreenX;
      _waveTrail.add(Offset(playerWorldX, _waveY));
      _waveTrail.removeWhere((p) => p.dx < _worldScrollX - 40.0);

      while (_nextSpawnWorldX < _worldScrollX + _boardWidth + 240.0) {
        _spawnWaveSegment();
      }
      _waveBars.removeWhere((b) => b.worldX + b.width < _worldScrollX - 80.0);
      _waveCoins.removeWhere((c) => c.collected || c.worldX < _worldScrollX - 80.0);
      _waveRamps.removeWhere((r) => r.worldX + r.width < _worldScrollX - 80.0);

      if (_waveInvulnTicks > 0) {
        _waveInvulnTicks--;
      }

      // Check coin pickups
      for (final coin in _waveCoins) {
        if (!coin.collected) {
          final double dx = coin.worldX - playerWorldX;
          final double dy = coin.y - _waveY;
          if (dx * dx + dy * dy <= 28.0 * 28.0) {
            coin.collected = true;
            _awardWavePoints(_wavePlayerScreenX, _waveY, isCoin: true);
            if (_isGameWon) return;
          }
        }
      }

      // Check obstacle clearance & collisions
      bool hitDetected = false;
      if (_waveY <= 18.0 || _waveY >= _boardHeight - 18.0) {
        hitDetected = true;
      }

      for (final bar in _waveBars) {
        if (!bar.scored && bar.worldX + bar.width < playerWorldX) {
          bar.scored = true;
          _awardWavePoints(_wavePlayerScreenX, _waveY);
          if (_isGameWon) return;
        }
        if (!hitDetected && _waveInvulnTicks == 0) {
          final double hitMargin = 8.0;
          if (playerWorldX + hitMargin > bar.worldX &&
              playerWorldX - hitMargin < bar.worldX + bar.width &&
              _waveY + hitMargin > bar.y &&
              _waveY - hitMargin < bar.y + bar.height) {
            hitDetected = true;
          }
          if (!hitDetected && bar.hasRing) {
            final double ringWorldX = bar.worldX + bar.width * 0.85;
            final double rdx = ringWorldX - playerWorldX;
            final double rdy = bar.ringY - _waveY;
            if (rdx * rdx + rdy * rdy <= 17.0 * 17.0) {
              hitDetected = true;
            }
          }
        }
      }

      if (!hitDetected && _waveInvulnTicks == 0) {
        for (final ramp in _waveRamps) {
          if (playerWorldX + 6.0 > ramp.worldX &&
              playerWorldX - 6.0 < ramp.worldX + ramp.width) {
            final double t = ((playerWorldX - ramp.worldX) / ramp.width).clamp(0.0, 1.0);
            final double tent = t < 0.5 ? t * 2.0 : (1.0 - t) * 2.0;
            final double rampEdge = ramp.height * tent;
            if (ramp.isTop && _waveY - 6.0 < rampEdge) {
              hitDetected = true;
              break;
            } else if (!ramp.isTop && _waveY + 6.0 > _boardHeight - rampEdge) {
              hitDetected = true;
              break;
            }
          }
        }
      }

      if (hitDetected && _waveInvulnTicks == 0) {
        _handleWaveHit();
        return;
      }
    }

    // Update sparks
    for (int i = _sparks.length - 1; i >= 0; i--) {
      final s = _sparks[i];
      s.x += s.vx;
      s.y += s.vy;
      s.vy += 0.24;
      s.life -= 0.042;
      if (s.life <= 0) {
        _sparks.removeAt(i);
      }
    }

    // Update floating score texts
    for (int i = _floatingScores.length - 1; i >= 0; i--) {
      final f = _floatingScores[i];
      f.y -= 1.25;
      f.life -= 0.032;
      f.opacity = (f.life * 1.4).clamp(0.0, 1.0);
      if (f.life <= 0) {
        _floatingScores.removeAt(i);
      }
    }
  }

  // ==========================================
  // 7. BUILD UI
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final String currentUid = widget.userId.isNotEmpty
        ? widget.userId
        : (FirebaseAuth.instance.currentUser?.uid ?? '');
    final userGemsAsync = currentUid.isNotEmpty
        ? ref.watch(DashboardService.userGemsProvider(currentUid))
        : null;
    final int userGems = userGemsAsync?.value ?? widget.gemsRequired;

    return PopScope(
      canPop: !_gameStarted && !_isCountingDown,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _gameStarted && !_isCountingDown) {
          setState(() {
            _gameStarted = false;
          });
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
        child: Scaffold(
          backgroundColor: const Color(0xFFFFF8E1),
          body: Stack(
            children: [
              // Home-Matched Warm Cream & Golden Backdrop
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _gameLoopController,
                  builder: (_, __) => CustomPaint(
                    painter: _SkyBackdropPainter(
                      altitude: (_cameraY / 600.0).clamp(0.0, 1.0),
                      floatValue: _splashFloatController.value,
                    ),
                  ),
                ),
              ),

              // Main Content
              SafeArea(
                child: _gameStarted
                    ? _buildGameBoard()
                    : Column(
                        children: [
                          _buildHeader(userGems),
                          Expanded(child: _buildStartScreen()),
                        ],
                      ),
              ),

              // 3-2-1 Countdown Overlay
              if (_isCountingDown)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {},
                    child: Container(
                      color: const Color(0xFF451010).withValues(alpha: 0.48),
                      child: Center(
                        child: ScaleTransition(
                          scale: _countdownScaleAnim,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Text(
                                '$_countdownNumber',
                                style: GoogleFonts.fredoka(
                                  fontSize: 124.sp,
                                  fontWeight: FontWeight.w900,
                                  foreground: Paint()
                                    ..style = PaintingStyle.stroke
                                    ..strokeWidth = 14
                                    ..color = const Color(0xFF451010),
                                ),
                              ),
                              Text(
                                '$_countdownNumber',
                                style: GoogleFonts.fredoka(
                                  fontSize: 124.sp,
                                  fontWeight: FontWeight.w900,
                                  color: const Color(0xFFFFCC00),
                                ),
                              ),
                            ],
                          ),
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

  Widget _buildHeader(int userGems) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 4.h),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _PopScaleButton(
            onTap: () {
              _triggerHaptic(HapticFeedbackType.light);
              Navigator.of(context).pop();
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
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFFFFCC00),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF451010).withValues(alpha: 0.16),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: 18.sp,
              ),
            ),
          ),

          // User Gems Pill
          Container(
            padding: EdgeInsets.symmetric(horizontal: 13.w, vertical: 7.h),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF631818), Color(0xFF451010)],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(20.r),
              border: Border.all(
                color: const Color(0xFFFFCC00),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF451010).withValues(alpha: 0.16),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/icons/diamond.png',
                  width: 20.w,
                  height: 20.w,
                ),
                SizedBox(width: 6.w),
                Text(
                  '$userGems',
                  style: GoogleFonts.fredoka(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 8. ARROW WAVE SPLASH / START SCREEN
  // ==========================================

  Widget _buildStartScreen() {
    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0.0, 0.06),
        end: Offset.zero,
      ).animate(
        CurvedAnimation(
          parent: _startScreenEntranceController,
          curve: Curves.easeOutCubic,
        ),
      ),
      child: FadeTransition(
        opacity: _startScreenEntranceController,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 24.w),
          child: Column(
            children: [
              const Spacer(flex: 2),

              // Floating Arrow Wave 3D Icon
              AnimatedBuilder(
                animation: _splashFloatController,
                builder: (_, __) => Transform.translate(
                  offset: Offset(
                    0,
                    sin(_splashFloatController.value * pi) * -8,
                  ),
                  child: Container(
                    width: 156.w,
                    height: 156.w,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF631818), Color(0xFF451010)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(34.r),
                      border: Border.all(
                        color: const Color(0xFFFFCC00),
                        width: 3.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF451010).withValues(alpha: 0.28),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(31.r),
                      child: Padding(
                        padding: EdgeInsets.all(14.w),
                        child: Image.asset(
                          'assets/icons/Glossy Golden Arrow Wave Emblem.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              SizedBox(height: 16.h),

              // 3D Arcade Title: ARROW WAVE
              Stack(
                alignment: Alignment.center,
                children: [
                  Text(
                    'ARROW WAVE',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.fredoka(
                      fontSize: 36.sp,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                      height: 1.05,
                      foreground: Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = 7
                        ..color = const Color(0xFF451010),
                    ),
                  ),
                  ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [
                        Color(0xFFFFFFFF),
                        Color(0xFFFFF1A8),
                        Color(0xFFFFCC00),
                        Color(0xFFF59E0B),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.0, 0.35, 0.72, 1.0],
                    ).createShader(bounds),
                    child: Text(
                      'ARROW WAVE',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.fredoka(
                        fontSize: 36.sp,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 1.5,
                        height: 1.05,
                      ),
                    ),
                  ),
                ],
              ),

              SizedBox(height: 10.h),

              // Clean Game Tag Pill
              Container(
                padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 6.h),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF631818), Color(0xFF451010)],
                  ),
                  borderRadius: BorderRadius.circular(18.r),
                  border: Border.all(
                    color: const Color(0xFFFFCC00).withValues(alpha: 0.6),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF451010).withValues(alpha: 0.2),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Text(
                  'HOLD TO FLY • RELEASE TO DIVE • +10',
                  style: GoogleFonts.fredoka(
                    fontSize: 10.5.sp,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFFFFCC00),
                    letterSpacing: 0.8,
                  ),
                ),
              ),

              SizedBox(height: 16.h),

              // Target & Reward Mini Strip (Home Maroon + Gold Card)
              Container(
                padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF631818), Color(0xFF451010)],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: BorderRadius.circular(18.r),
                  border: Border.all(
                    color: const Color(0xFFFFCC00),
                    width: 1.4,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.flag_rounded,
                      color: const Color(0xFFFFCC00),
                      size: 16.sp,
                    ),
                    SizedBox(width: 5.w),
                    Text(
                      'Target: $_targetScore',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5.sp,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    Container(
                      margin: EdgeInsets.symmetric(horizontal: 12.w),
                      width: 1,
                      height: 14.h,
                      color: Colors.white.withValues(alpha: 0.25),
                    ),
                    Image.asset(
                      'assets/icons/diamond.png',
                      width: 16.w,
                      height: 16.w,
                    ),
                    SizedBox(width: 5.w),
                    Text(
                      '+$_effectiveGameGems Gems',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5.sp,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFFFFCC00),
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: 28.h),

              // Big Tactile Golden Yellow PLAY NOW Button
              ScaleTransition(
                scale: _buttonScaleAnimation,
                child: _PopScaleButton(
                  onTap: () {
                    _triggerHaptic(HapticFeedbackType.medium);
                    AdManager().handleButtonClickAd(
                      context: context,
                      isButtonEnabled: AdKeys.isArrowWavePlayBtnClickAdEnabled,
                      onProceed: _startGame,
                    );
                  },
                  child: Container(
                    width: double.infinity,
                    height: 58.h,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFFDD33), Color(0xFFFFCC00)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      borderRadius: BorderRadius.circular(24.r),
                      border: Border.all(
                        color: const Color(0xFF451010),
                        width: 1.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF451010).withValues(alpha: 0.22),
                          blurRadius: 16,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 34.w,
                            height: 34.w,
                            decoration: const BoxDecoration(
                              color: Color(0xFF451010),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.play_arrow_rounded,
                              color: const Color(0xFFFFCC00),
                              size: 22.sp,
                            ),
                          ),
                          SizedBox(width: 12.w),
                          Text(
                            'PLAY NOW',
                            style: GoogleFonts.fredoka(
                              color: const Color(0xFF451010),
                              fontSize: 20.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              const Spacer(flex: 3),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 9. IN-GAME ARROW WAVE BOARD & HUD
  // ==========================================

  Widget _buildGameBoard() {
    final double targetProgress = (_score / _targetScore).clamp(0.0, 1.0);

    return Column(
      children: [
        // Floating Clean Game HUD
        Padding(
          padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 6.h),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF631818), Color(0xFF451010)],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(22.r),
              border: Border.all(
                color: const Color(0xFFFFCC00),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF451010).withValues(alpha: 0.16),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    _PopScaleButton(
                      onTap: () {
                        if (_isCountingDown) return;
                        _triggerHaptic(HapticFeedbackType.light);
                        setState(() {
                          _gameStarted = false;
                        });
                      },
                      child: Container(
                        width: 36.w,
                        height: 36.w,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFFFCC00),
                            width: 1.2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: Colors.white,
                          size: 16.sp,
                        ),
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildHudStat(
                            label: 'SCORE / TARGET',
                            value: '$_score / $_targetScore',
                            iconColor: const Color(0xFFFFCC00),
                            icon: Icons.emoji_events_rounded,
                          ),
                          if (_comboCount >= 2)
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 8.w,
                                vertical: 3.h,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFCC00),
                                borderRadius: BorderRadius.circular(10.r),
                              ),
                              child: Text(
                                '🔥 x$_comboCount',
                                style: GoogleFonts.fredoka(
                                  fontSize: 11.5.sp,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF451010),
                                ),
                              ),
                            ),
                          _buildHudStat(
                            label: 'CHANCES',
                            value: '$_movesLeft',
                            iconColor: _movesLeft <= 2
                                ? const Color(0xFFF87171)
                                : const Color(0xFF4ADE80),
                            icon: Icons.favorite_rounded,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 8.h),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8.r),
                  child: Container(
                    height: 9.h,
                    width: double.infinity,
                    color: Colors.white.withValues(alpha: 0.16),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: AnimatedFractionallySizedBox(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        widthFactor: targetProgress,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFFFFDD33),
                                Color(0xFFFFCC00),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(8.r),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Full-Screen Tap-To-Stack Play Area
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              _boardWidth = constraints.maxWidth;
              _boardHeight = constraints.maxHeight;

              return Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) => _setWaveHold(true),
                onPointerUp: (_) => _setWaveHold(false),
                onPointerCancel: (_) => _setWaveHold(false),
                child: AnimatedBuilder(
                  animation: _gameLoopController,
                  builder: (_, __) {
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: ClipRect(
                            child: CustomPaint(
                              painter: _NeonWavePainter(
                                worldScrollX: _worldScrollX,
                                playerScreenX: _wavePlayerScreenX,
                                playerY: _waveY,
                                isHolding: _isHoldingWave,
                                isInvulnerable: _waveInvulnTicks > 0 && (_waveInvulnTicks % 8 < 4),
                                trail: _waveTrail,
                                bars: _waveBars,
                                coins: _waveCoins,
                                ramps: _waveRamps,
                                sparks: _sparks,
                                floatingScores: _floatingScores,
                              ),
                            ),
                          ),
                        ),

                        // Hold Hint Pill (before first points are scored)
                        if (_score == 0 && !_isCountingDown)
                          Positioned(
                            top: 18.h,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 16.w,
                                  vertical: 7.h,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF262426),
                                  borderRadius: BorderRadius.circular(18.r),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.16),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.touch_app_rounded,
                                      color: const Color(0xFFFFE58F),
                                      size: 15.sp,
                                    ),
                                    SizedBox(width: 6.w),
                                    Text(
                                      'Hold to fly UP, release to go DOWN!',
                                      style: GoogleFonts.fredoka(
                                        fontSize: 12.sp,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHudStat({
    required String label,
    required String value,
    required Color iconColor,
    required IconData icon,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: iconColor, size: 17.sp),
        SizedBox(width: 5.w),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 8.5.sp,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: 0.72),
                letterSpacing: 0.3,
              ),
            ),
            Text(
              value,
              style: GoogleFonts.fredoka(
                fontSize: 14.sp,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ==========================================
// 10. CUSTOM PAINTERS (NEON WAVE GAME + START SKY)
// ==========================================

class _NeonWavePainter extends CustomPainter {
  final double worldScrollX;
  final double playerScreenX;
  final double playerY;
  final bool isHolding;
  final bool isInvulnerable;
  final List<Offset> trail;
  final List<_WaveBarObstacle> bars;
  final List<_WaveCoin> coins;
  final List<_WaveSpikeRamp> ramps;
  final List<_SparkParticle> sparks;
  final List<_FloatingScore> floatingScores;

  _NeonWavePainter({
    required this.worldScrollX,
    required this.playerScreenX,
    required this.playerY,
    required this.isHolding,
    required this.isInvulnerable,
    required this.trail,
    required this.bars,
    required this.coins,
    required this.ramps,
    required this.sparks,
    required this.floatingScores,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    // 1. Dark Purple/Magenta Neon Background
    final Paint bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFF280638),
          Color(0xFF3E0B54),
          Color(0xFF1F042C),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bgPaint);

    // 2. Scrolling Diamond Lattice Grid
    final Paint gridPaint = Paint()
      ..color = const Color(0xFF0F0216).withValues(alpha: 0.72)
      ..strokeWidth = 1.6;
    const double cellW = 36.0;
    const double cellH = 44.0;
    final double offsetX = -(worldScrollX % cellW);
    for (double x = offsetX - cellW; x < w + cellW * 2; x += cellW) {
      canvas.drawLine(Offset(x, 0), Offset(x + h * 0.55, h), gridPaint);
      canvas.drawLine(Offset(x + h * 0.55, 0), Offset(x, h), gridPaint);
    }
    for (double y = 0; y < h; y += cellH) {
      canvas.drawLine(Offset(0, y), Offset(w, y), gridPaint..strokeWidth = 0.8);
    }

    // 3. Top & Bottom Neon Borders + Angled Ramps
    final Paint neonStroke = Paint()
      ..color = const Color(0xFFE845FF)
      ..strokeWidth = 2.6
      ..style = PaintingStyle.stroke;
    final Paint neonGlow = Paint()
      ..color = const Color(0xFFE845FF).withValues(alpha: 0.35)
      ..strokeWidth = 7.0
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    canvas.drawLine(const Offset(0, 6), Offset(w, 6), neonGlow);
    canvas.drawLine(const Offset(0, 6), Offset(w, 6), neonStroke);
    canvas.drawLine(Offset(0, h - 6), Offset(w, h - 6), neonGlow);
    canvas.drawLine(Offset(0, h - 6), Offset(w, h - 6), neonStroke);

    final Paint blackFill = Paint()..color = const Color(0xFF08020C);
    for (final ramp in ramps) {
      final double sx = ramp.worldX - worldScrollX;
      final Path p = Path();
      if (ramp.isTop) {
        p
          ..moveTo(sx, 0)
          ..lineTo(sx + ramp.width * 0.5, ramp.height)
          ..lineTo(sx + ramp.width, 0)
          ..close();
      } else {
        p
          ..moveTo(sx, h)
          ..lineTo(sx + ramp.width * 0.5, h - ramp.height)
          ..lineTo(sx + ramp.width, h)
          ..close();
      }
      canvas.drawPath(p, blackFill);
      canvas.drawPath(p, neonGlow);
      canvas.drawPath(p, neonStroke);
    }

    // 4. Floating Pointed Neon Bars + Hanging White Rings
    for (final bar in bars) {
      final double sx = bar.worldX - worldScrollX;
      final Path barPath = Path()
        ..moveTo(sx - 18, bar.y + bar.height / 2)
        ..lineTo(sx, bar.y)
        ..lineTo(sx + bar.width, bar.y)
        ..lineTo(sx + bar.width, bar.y + bar.height)
        ..lineTo(sx, bar.y + bar.height)
        ..close();

      canvas.drawPath(barPath, blackFill);
      canvas.drawPath(barPath, neonGlow);
      canvas.drawPath(barPath, neonStroke);

      if (bar.hasRing) {
        final double rx = sx + bar.width * 0.85;
        final double ry = bar.ringY;
        final Paint stemPaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.45)
          ..strokeWidth = 1.5;
        canvas.drawLine(
          Offset(rx, ry < bar.y ? 6 : bar.y + bar.height),
          Offset(rx, ry),
          stemPaint,
        );
        canvas.drawCircle(
          Offset(rx, ry),
          9.0,
          Paint()..color = const Color(0xFF1A0524),
        );
        canvas.drawCircle(
          Offset(rx, ry),
          9.0,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.0,
        );
      }
    }

    // 5. Collectible Golden Coins & Diamond Gems
    for (final coin in coins) {
      if (coin.collected) continue;
      final double cx = coin.worldX - worldScrollX;
      final double cy = coin.y;

      if (coin.isGem) {
        // Glowing Faceted Diamond Gem
        canvas.drawCircle(
          Offset(cx, cy),
          19.0,
          Paint()
            ..color = const Color(0xFFFFB800).withValues(alpha: 0.30)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
        );
        final Path gemOuter = Path()
          ..moveTo(cx - 10.0, cy - 11.0)
          ..lineTo(cx + 10.0, cy - 11.0)
          ..lineTo(cx + 15.5, cy - 3.0)
          ..lineTo(cx, cy + 15.0)
          ..lineTo(cx - 15.5, cy - 3.0)
          ..close();
        canvas.drawPath(
          gemOuter,
          Paint()
            ..shader = const LinearGradient(
              colors: [Color(0xFFFFE066), Color(0xFFFF9F1C), Color(0xFFE76F51)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 16)),
        );
        // Top facet highlight
        final Path topFacet = Path()
          ..moveTo(cx - 10.0, cy - 11.0)
          ..lineTo(cx + 10.0, cy - 11.0)
          ..lineTo(cx + 5.5, cy - 3.0)
          ..lineTo(cx - 5.5, cy - 3.0)
          ..close();
        canvas.drawPath(
          topFacet,
          Paint()..color = const Color(0xFFFFF3B0).withValues(alpha: 0.85),
        );
        // Center facet lines
        final Paint facetLine = Paint()
          ..color = const Color(0xFFB45309).withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3;
        canvas.drawPath(gemOuter, facetLine);
        canvas.drawLine(Offset(cx - 15.5, cy - 3.0), Offset(cx + 15.5, cy - 3.0), facetLine);
        canvas.drawLine(Offset(cx - 5.5, cy - 3.0), Offset(cx, cy + 15.0), facetLine);
        canvas.drawLine(Offset(cx + 5.5, cy - 3.0), Offset(cx, cy + 15.0), facetLine);
      } else {
        // Glossy Golden Coin
        canvas.drawCircle(
          Offset(cx, cy),
          18.5,
          Paint()
            ..color = const Color(0xFFFFCC00).withValues(alpha: 0.28)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        );
        canvas.drawCircle(
          Offset(cx, cy),
          15.5,
          Paint()
            ..shader = const LinearGradient(
              colors: [Color(0xFFFFE566), Color(0xFFFFB800)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 15.5)),
        );
        canvas.drawCircle(
          Offset(cx, cy),
          15.5,
          Paint()
            ..color = const Color(0xFFD97706)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0,
        );
        // Inner coin rim
        canvas.drawCircle(
          Offset(cx, cy),
          11.2,
          Paint()
            ..color = const Color(0xFFFFF8E1).withValues(alpha: 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3,
        );
        // Inner coin star/emblem
        final Path star = Path();
        for (int i = 0; i < 10; i++) {
          final double r = i.isEven ? 6.8 : 3.2;
          final double a = -pi / 2 + i * pi / 5;
          final Offset pt = Offset(cx + cos(a) * r, cy + sin(a) * r);
          if (i == 0) {
            star.moveTo(pt.dx, pt.dy);
          } else {
            star.lineTo(pt.dx, pt.dy);
          }
        }
        star.close();
        canvas.drawPath(star, Paint()..color = const Color(0xFFB45309));
      }
    }

    // 6. Glowing White Zig-Zag Trail
    if (trail.length >= 2) {
      final Path trailPath = Path();
      for (int i = 0; i < trail.length; i++) {
        final double sx = trail[i].dx - worldScrollX;
        final double sy = trail[i].dy;
        if (i == 0) {
          trailPath.moveTo(sx, sy);
        } else {
          trailPath.lineTo(sx, sy);
        }
      }
      canvas.drawPath(
        trailPath,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.45)
          ..strokeWidth = 11.0
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawPath(
        trailPath,
        Paint()
          ..color = Colors.white
          ..strokeWidth = 5.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke,
      );
    }

    // 7. Player White Wave Dart/Arrow
    if (!isInvulnerable) {
      canvas.save();
      canvas.translate(playerScreenX, playerY);
      canvas.rotate(isHolding ? -pi / 4 : pi / 4);
      final Path dart = Path()
        ..moveTo(15, 0)
        ..lineTo(-11, -10)
        ..lineTo(-6, 0)
        ..lineTo(-11, 10)
        ..close();
      canvas.drawPath(
        dart,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        dart,
        Paint()
          ..color = const Color(0xFF14031C)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
      canvas.restore();
    }

    // 8. Sparks
    for (final s in sparks) {
      canvas.drawCircle(
        Offset(s.x, s.y),
        s.size * s.life,
        Paint()..color = s.color.withValues(alpha: s.life.clamp(0.0, 1.0)),
      );
    }

    // 9. Floating Score Popups
    for (final f in floatingScores) {
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: f.text,
          style: GoogleFonts.fredoka(
            color: f.color.withValues(alpha: f.opacity),
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(f.x - tp.width / 2, f.y - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _NeonWavePainter oldDelegate) => true;
}

class _SkyBackdropPainter extends CustomPainter {
  final double altitude;
  final double floatValue;

  _SkyBackdropPainter({
    required this.altitude,
    required this.floatValue,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Rect fullRect = Offset.zero & size;
    final Color topColor = const Color(0xFFFFF3C4);
    final Color midColor = const Color(0xFFFFFAEB);

    final Paint bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [topColor, midColor, const Color(0xFFFFFFFF)],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(fullRect);
    canvas.drawRect(fullRect, bgPaint);

    // Subtle arcade grid lines
    final Paint gridPaint = Paint()
      ..color = const Color(0xFF262426).withValues(alpha: 0.03)
      ..strokeWidth = 1;
    const double step = 36;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Soft floating pastel clouds
    final Paint cloudPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.65);
    final double drift = sin(floatValue * 2 * pi) * 14;
    _drawCloud(canvas, Offset(size.width * 0.18 + drift, size.height * 0.18), 1.0, cloudPaint);
    _drawCloud(canvas, Offset(size.width * 0.80 - drift * 0.7, size.height * 0.28), 0.82, cloudPaint);
    _drawCloud(canvas, Offset(size.width * 0.25 - drift * 0.5, size.height * 0.48), 0.7, cloudPaint);
  }

  void _drawCloud(Canvas canvas, Offset center, double scale, Paint paint) {
    canvas.drawCircle(center, 22 * scale, paint);
    canvas.drawCircle(center + Offset(-18 * scale, 6 * scale), 15 * scale, paint);
    canvas.drawCircle(center + Offset(18 * scale, 5 * scale), 16 * scale, paint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: center + Offset(0, 10 * scale),
          width: 56 * scale,
          height: 18 * scale,
        ),
        Radius.circular(10 * scale),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _SkyBackdropPainter oldDelegate) => true;
}

class _SplashTowerPainter extends CustomPainter {
  final double swing;
  _SplashTowerPainter({required this.swing});

  @override
  void paint(Canvas canvas, Size size) {
    final List<Color> colors = [
      const Color(0xFFFF7A8A),
      const Color(0xFFFFB347),
      const Color(0xFFFFD84D),
      const Color(0xFF4AD295),
      const Color(0xFF4FC3F7),
    ];

    // Pedestal base
    final double cx = size.width / 2;
    final double baseY = size.height - 16;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, baseY + 6), width: 170, height: 14),
        const Radius.circular(7),
      ),
      Paint()..color = const Color(0xFF262426).withValues(alpha: 0.12),
    );

    // Stacked blocks
    double w = 136;
    for (int i = 0; i < 4; i++) {
      final double y = baseY - (i + 1) * 26;
      _drawArcadeBlock(canvas, cx - w / 2, y, w, 24, colors[i]);
      w -= 10;
    }

    // Swinging top block
    final double topW = 92;
    final double topX = cx - topW / 2 + swing * 28;
    _drawArcadeBlock(canvas, topX, baseY - 5 * 26 - 14, topW, 24, colors[4]);
  }

  @override
  bool shouldRepaint(covariant _SplashTowerPainter oldDelegate) => true;
}

void _drawArcadeBlock(
  Canvas canvas,
  double x,
  double y,
  double width,
  double height,
  Color baseColor,
) {
  final double alpha = baseColor.a;
  final RRect outer = RRect.fromRectAndRadius(
    Rect.fromLTWH(x, y, width, height),
    const Radius.circular(8),
  );

  // Subtle drop shadow
  canvas.drawRRect(
    outer.shift(const Offset(0, 3)),
    Paint()..color = const Color(0xFF262426).withValues(alpha: 0.14 * alpha),
  );

  // Main face fill
  canvas.drawRRect(outer, Paint()..color = baseColor);

  // Top glossy bevel highlight
  final RRect topHighlight = RRect.fromRectAndRadius(
    Rect.fromLTWH(x + 3, y + 2, max(0, width - 6), height * 0.34),
    const Radius.circular(5),
  );
  canvas.drawRRect(
    topHighlight,
    Paint()..color = Colors.white.withValues(alpha: 0.36 * alpha),
  );

  // Bottom shadow bevel
  final RRect bottomBevel = RRect.fromRectAndRadius(
    Rect.fromLTWH(x + 2, y + height - 6, max(0, width - 4), 5),
    const Radius.circular(4),
  );
  canvas.drawRRect(
    bottomBevel,
    Paint()..color = const Color(0xFF262426).withValues(alpha: 0.16 * alpha),
  );

  // Crisp cartoon outline
  canvas.drawRRect(
    outer,
    Paint()
      ..color = const Color(0xFF262426).withValues(alpha: 0.22 * alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4,
  );
}

class _PopScaleButton extends StatefulWidget {
  const _PopScaleButton({
    required this.onTap,
    required this.child,
  });

  final VoidCallback onTap;
  final Widget child;
  final double scaleDown = 0.92;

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

enum HapticFeedbackType { light, medium, heavy }
