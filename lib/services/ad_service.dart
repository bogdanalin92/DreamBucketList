import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Wraps Google's User Messaging Platform so consent can be faked in tests.
abstract class ConsentGateway {
  /// Refreshes consent info and shows the consent form if one is required.
  Future<void> gatherConsent();
  Future<bool> canRequestAds();
  Future<bool> privacyOptionsRequired();
  Future<void> showPrivacyOptions();
}

class UmpConsentGateway implements ConsentGateway {
  @override
  Future<void> gatherConsent() async {
    final updated = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(
        // Forces the EEA consent form so it can be tested; never in release.
        consentDebugSettings:
            kDebugMode
                ? ConsentDebugSettings(
                  debugGeography: DebugGeography.debugGeographyEea,
                )
                : null,
      ),
      () => updated.complete(),
      (error) => updated.completeError(StateError('consent update failed')),
    );
    await updated.future;

    final dismissed = Completer<void>();
    await ConsentForm.loadAndShowConsentFormIfRequired((error) {
      if (error == null) {
        dismissed.complete();
      } else {
        dismissed.completeError(StateError('consent form failed'));
      }
    });
    await dismissed.future;
  }

  @override
  Future<bool> canRequestAds() => ConsentInformation.instance.canRequestAds();

  @override
  Future<bool> privacyOptionsRequired() async =>
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;

  @override
  Future<void> showPrivacyOptions() =>
      ConsentForm.showPrivacyOptionsForm((_) {});
}

Future<void> _initializeMobileAds() async {
  await MobileAds.instance.initialize();
  // Request test configuration in debug mode
  if (kDebugMode) {
    await MobileAds.instance.updateRequestConfiguration(
      RequestConfiguration(
        testDeviceIds: ['YOUR_TEST_DEVICE_ID'], // Add your test device IDs
      ),
    );
  }
}

/// Service for managing ads across the app. Ads stay off until UMP consent
/// allows requesting them; a consent or ads failure never blocks the app.
class AdService {
  AdService({ConsentGateway? consent, Future<void> Function()? initializeAds})
    : _consent = consent ?? UmpConsentGateway(),
      _initializeAds = initializeAds ?? _initializeMobileAds;

  // Use test ad unit IDs during development
  static const String _androidNativeAdUnitId =
      'ca-app-pub-3940256099942544/2247696110';
  static const String _iosNativeAdUnitId =
      'ca-app-pub-3940256099942544/3986624511';

  // For production, replace these with your real ad unit IDs
  static const String _androidProdNativeAdUnitId =
      'ca-app-pub-4297483923057424/7344359319';
  static const String _iosProdNativeAdUnitId =
      'ca-app-pub-4297483923057424/XXXXXXXXXXXXX'; // Replace with your iOS production ID

  /// Controls frequency of ads in lists - show an ad every this many items
  static const int adInterval = 5;

  final ConsentGateway _consent;
  final Future<void> Function() _initializeAds;
  final ValueNotifier<bool> _adsEnabled = ValueNotifier(false);
  Future<void>? _initializing;

  /// False until consent allows ads and the Mobile Ads SDK is initialised.
  ValueListenable<bool> get adsEnabled => _adsEnabled;

  /// Idempotent; never throws.
  Future<void> initialize() => _initializing ??= _initialize();

  Future<void> _initialize() async {
    try {
      await _consent.gatherConsent();
      if (!await _consent.canRequestAds()) return;
      await _initializeAds();
      _adsEnabled.value = true;
    } catch (e) {
      debugPrint('Ads unavailable: ${e.runtimeType}');
    }
  }

  Future<bool> privacyOptionsRequired() async {
    try {
      return await _consent.privacyOptionsRequired();
    } catch (_) {
      return false;
    }
  }

  Future<void> showPrivacyOptions() async {
    try {
      await _consent.showPrivacyOptions();
    } catch (e) {
      debugPrint('Privacy options failed: ${e.runtimeType}');
    }
  }

  /// Gets the appropriate native ad unit ID based on platform and environment
  String getNativeAdUnitId() {
    // Use test ads during development, production ads in release builds
    if (kDebugMode) {
      if (Platform.isAndroid) {
        return _androidNativeAdUnitId;
      } else if (Platform.isIOS) {
        return _iosNativeAdUnitId;
      }
    } else {
      // Production mode - use real ad unit IDs
      if (Platform.isAndroid) {
        return _androidProdNativeAdUnitId;
      } else if (Platform.isIOS) {
        // Verify iOS ad unit ID is properly set
        if (_iosProdNativeAdUnitId.contains('XXXXXXXXXXXXX')) {
          debugPrint(
            'Error: Production iOS ad unit ID not properly configured',
          );
          return _iosNativeAdUnitId; // Fallback to test ad in case of misconfiguration
        }
        return _iosProdNativeAdUnitId;
      }
    }

    debugPrint('Warning: Unknown platform, defaulting to Android ad unit ID');
    return _androidNativeAdUnitId;
  }

  /// Determines if an ad should be shown at a specific position in a list
  bool shouldShowAdAtPosition(int position) {
    // Skip the first few positions to avoid showing ads at the very top
    if (position < 2) return false;

    // Show an ad every [adInterval] items
    return (position + 1) % adInterval == 0;
  }
}
