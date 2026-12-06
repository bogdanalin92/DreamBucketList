import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../services/ad_service.dart';

/// A widget to display native ads using platform-specific layouts
class NativeAdWidget extends StatelessWidget {
  final String factoryId;
  final double height;
  final Map<String, Object>? customOptions;

  const NativeAdWidget({
    Key? key,
    required this.factoryId,
    required this.height,
    this.customOptions,
  }) : super(key: key);

  /// Theme colours for the native ad factory (ARGB ints), merged with [extra].
  static Map<String, Object> themeOptions(
    ColorScheme scheme, [
    Map<String, Object>? extra,
  ]) => {
    ...?extra,
    'isDark': scheme.brightness == Brightness.dark,
    'background': scheme.surface.toARGB32(),
    'onBackground': scheme.onSurface.toARGB32(),
    'accent': scheme.primary.toARGB32(),
    'onAccent': scheme.onPrimary.toARGB32(),
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<bool>(
      valueListenable: context.read<AdService>().adsEnabled,
      builder:
          (_, enabled, __) =>
              enabled
                  // Platform view is created once; re-key so a theme change reloads it.
                  ? _NativeAdLoader(
                    key: ValueKey(scheme.brightness),
                    widget: this,
                    options: themeOptions(scheme, customOptions),
                  )
                  : const SizedBox.shrink(),
    );
  }
}

/// Loads the ad; only built once consent has enabled ads.
class _NativeAdLoader extends StatefulWidget {
  const _NativeAdLoader({
    super.key,
    required this.widget,
    required this.options,
  });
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
      return SizedBox(height: _w.height, child: AdWidget(ad: _nativeAd!));
    }

    // Show a placeholder with error message in debug mode
    if (kDebugMode && _errorMessage != null) {
      return Container(
        height: _w.height,
        color: Colors.grey[200],
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.red[700]),
            ),
          ),
        ),
      );
    }

    // Return an empty container when ad is not loaded
    return SizedBox(height: _w.height);
  }
}
