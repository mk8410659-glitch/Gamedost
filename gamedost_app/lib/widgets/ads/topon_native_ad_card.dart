import 'package:flutter/material.dart';
import 'package:topon_ad_plugin/topon_ad_plugin.dart';

import '../../utils/constant/constant.dart';

class ToponNativeAdCard extends StatefulWidget {
  final bool? isEnabled;
  final double? height;
  final EdgeInsetsGeometry? margin;

  // Session-wide static tracker for screen-switch rate limiting
  static int _switchCount = 0;
  static bool _hasLoadedFirst = false;

  /// Determines whether the native ad should load on this screen mount
  static bool _evaluateShouldLoad() {
    final threshold = AdKeys.nativeAdRefreshCount;
    if (threshold <= 1) {
      return true; // Load on every screen switch
    }
    if (!_hasLoadedFirst) {
      _hasLoadedFirst = true;
      _switchCount = 1;
      return true; // First screen of the session always loads
    }
    _switchCount++;
    if (_switchCount >= threshold) {
      _switchCount = 0;
      return true; // Threshold reached, request fresh ad & reset
    }
    return false; // Skip intermediate screen (0 TopOn requests)
  }

  const ToponNativeAdCard({
    super.key,
    this.isEnabled,
    this.height,
    this.margin,
  });

  @override
  State<ToponNativeAdCard> createState() => _ToponNativeAdCardState();
}

class _ToponNativeAdCardState extends State<ToponNativeAdCard> {
  bool _isAdLoaded = false;
  bool _adFailed = false;
  bool _shouldLoad = false;

  @override
  void initState() {
    super.initState();
    final bool enabled = widget.isEnabled ?? true;
    if (AdKeys.isAdsEnabled && enabled && AdKeys.nativeKey.trim().isNotEmpty) {
      _shouldLoad = ToponNativeAdCard._evaluateShouldLoad();
    }
  }

  @override
  void didUpdateWidget(covariant ToponNativeAdCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool enabled = widget.isEnabled ?? true;
    final bool oldEnabled = oldWidget.isEnabled ?? true;
    if (enabled && !oldEnabled && !_shouldLoad && !_isAdLoaded && !_adFailed) {
      if (AdKeys.isAdsEnabled && AdKeys.nativeKey.trim().isNotEmpty) {
        setState(() {
          _shouldLoad = ToponNativeAdCard._evaluateShouldLoad();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.isEnabled ?? true;
    if (!AdKeys.isAdsEnabled || !enabled || AdKeys.nativeKey.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    // Skip intermediate screens based on screen-switch rate limiting or failure
    if (!_shouldLoad || _adFailed) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      margin: widget.margin ?? EdgeInsets.zero,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEDE6DA), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: ToponNativeAdWidget(
        placementId: AdKeys.nativeKey.trim(),
        height: widget.height,
        onAdLoaded: () {
          if (mounted && !_isAdLoaded) {
            setState(() {
              _isAdLoaded = true;
              _adFailed = false;
            });
          }
        },
        onAdFailed: (error) {
          if (mounted) {
            setState(() {
              _adFailed = true;
              _isAdLoaded = false;
            });
          }
        },
      ),
    );
  }
}
