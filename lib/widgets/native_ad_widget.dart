import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../services/ad_service.dart';
import '../utils/theme.dart';

/// A widget to display native ads using platform-specific layouts
class NativeAdWidget extends StatelessWidget {
  final String factoryId;
  final double height;
  final Map<String, Object>? customOptions;

  /// Space around the ad card; collapses with it when no ad loads.
  final EdgeInsetsGeometry margin;

  const NativeAdWidget({
    Key? key,
    required this.factoryId,
    required this.height,
    this.customOptions,
    this.margin = EdgeInsets.zero,
  }) : super(key: key);

  /// Horizon ad-card colours for the native ad factory (ARGB ints), merged
  /// with [extra].
  static Map<String, Object> themeOptions(
    ThemeData theme, [
    Map<String, Object>? extra,
  ]) {
    final p =
        theme.extension<DreamPalette>() ??
        (theme.brightness == Brightness.dark
            ? DreamPalette.dark
            : DreamPalette.light);
    return {
      ...?extra,
      'isDark': theme.brightness == Brightness.dark,
      'background': p.adCard.toARGB32(),
      'onBackground': p.ink.toARGB32(),
      'muted': p.mutedInk.toARGB32(),
      'accent': p.lakeFill.toARGB32(),
      'onAccent': Colors.white.toARGB32(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: context.read<AdService>().adsEnabled,
      builder:
          (_, enabled, __) =>
              enabled
                  // Colours are fixed when the ad loads. A theme change keeps
                  // them until the next load instead of reloading every ad.
                  ? _NativeAdLoader(
                    widget: this,
                    options: themeOptions(Theme.of(context), customOptions),
                  )
                  : const SizedBox.shrink(),
    );
  }
}

/// Loads the ad; only built once consent has enabled ads.
class _NativeAdLoader extends StatefulWidget {
  const _NativeAdLoader({required this.widget, required this.options});
  final NativeAdWidget widget;
  final Map<String, Object> options;

  @override
  State<_NativeAdLoader> createState() => _NativeAdWidgetState();
}

class _NativeAdWidgetState extends State<_NativeAdLoader> {
  NativeAdWidget get _w => widget.widget;

  NativeAd? _nativeAd;
  bool _isAdLoaded = false;
  String? _errorMessage;
  bool _isRetrying = false;
  int _retryAttempt = 0;
  static const int maxRetries = 3;

  @override
  void initState() {
    super.initState();
    _loadAd();
  }

  @override
  void dispose() {
    _nativeAd?.dispose();
    super.dispose();
  }

  Future<void> _loadAd() async {
    if (_isRetrying) return;

    try {
      final adService = context.read<AdService>();

      final adUnitId = adService.getNativeAdUnitId();
      debugPrint('Loading native ad with unit ID: $adUnitId');

      _nativeAd = NativeAd(
        adUnitId: adUnitId,
        factoryId: _w.factoryId,
        customOptions: widget.options,
        listener: NativeAdListener(
          onAdLoaded: (ad) {
            debugPrint('Native ad loaded successfully: ${ad.adUnitId}');
            if (!mounted) {
              // Loaded after the slot left the screen.
              ad.dispose();
              _nativeAd = null;
              return;
            }
            setState(() {
              _isAdLoaded = true;
              _errorMessage = null;
              _retryAttempt = 0;
            });
          },
          onAdFailedToLoad: (ad, error) {
            debugPrint(
              'Native ad failed to load: ${error.message}. Code: ${error.code}',
            );
            ad.dispose();
            _nativeAd = null; // so dispose() does not free it twice

            if (_retryAttempt < maxRetries) {
              _retryAttempt++;
              _isRetrying = true;
              debugPrint(
                'Retrying ad load (attempt $_retryAttempt of $maxRetries)...',
              );

              Future.delayed(Duration(seconds: _retryAttempt * 2), () {
                if (mounted) {
                  _isRetrying = false;
                  _loadAd();
                }
              });
            } else {
              if (mounted) {
                setState(() {
                  _errorMessage = 'Ad load failed after $maxRetries attempts';
                  _isAdLoaded = false;
                });
              }
            }
          },
          onAdOpened: (ad) => debugPrint('Native ad opened'),
          onAdClosed: (ad) => debugPrint('Native ad closed'),
          onAdClicked: (ad) => debugPrint('Native ad clicked'),
          onAdImpression: (ad) => debugPrint('Native ad impression'),
        ),
        request: const AdRequest(),
      );

      await _nativeAd?.load();
    } catch (e) {
      debugPrint('Error creating/loading native ad: ${e.runtimeType}');
      if (mounted) {
        setState(() {
          _errorMessage = 'Error loading ad: $e';
          _isAdLoaded = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isAdLoaded && _nativeAd != null) {
      return Padding(
        padding: _w.margin,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          child: SizedBox(height: _w.height, child: AdWidget(ad: _nativeAd!)),
        ),
      );
    }

    // Show a placeholder with error message in debug mode
    if (kDebugMode && _errorMessage != null) {
      final scheme = Theme.of(context).colorScheme;
      return Container(
        height: _w.height,
        color: scheme.errorContainer,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ),
      );
    }

    // No fill: collapse the slot instead of leaving an empty frame.
    if (_errorMessage != null) return const SizedBox.shrink();
    return Padding(padding: _w.margin, child: SizedBox(height: _w.height));
  }
}
