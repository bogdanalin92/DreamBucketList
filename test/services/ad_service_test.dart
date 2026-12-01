import 'package:bucketlist/services/ad_service.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeConsent implements ConsentGateway {
  FakeConsent({this.canRequest = true, this.gatherThrows = false});
  final bool canRequest;
  final bool gatherThrows;

  @override
  Future<void> gatherConsent() async {
    if (gatherThrows) throw StateError('consent down');
  }

  @override
  Future<bool> canRequestAds() async => canRequest;

  @override
  Future<bool> privacyOptionsRequired() async => true;

  @override
  Future<void> showPrivacyOptions() async {}
}

void main() {
  test('ads stay disabled when consent cannot request ads', () async {
    var inits = 0;
    final service = AdService(
      consent: FakeConsent(canRequest: false),
      initializeAds: () async => inits++,
    );
    await service.initialize();
    expect(service.adsEnabled.value, isFalse);
    expect(inits, 0);
  });

  test('ads enable after consent', () async {
    var inits = 0;
    final service = AdService(
      consent: FakeConsent(),
      initializeAds: () async => inits++,
    );
    await service.initialize();
    await service.initialize();
    expect(service.adsEnabled.value, isTrue);
    expect(inits, 1);
  });

  test('consent failure does not throw', () async {
    final service = AdService(
      consent: FakeConsent(gatherThrows: true),
      initializeAds: () async {},
    );
    await service.initialize();
    expect(service.adsEnabled.value, isFalse);
  });
}
