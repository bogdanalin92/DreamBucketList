import 'package:flutter_test/flutter_test.dart';
import 'package:bucketlist/services/auth_service_impl.dart';
import 'package:bucketlist/utils/email.dart';

void main() {
  test('accepts plausible emails', () {
    expect(isPlausibleEmail('a+b@x.de'), isTrue);
    expect(isPlausibleEmail('me@sub.example.co.uk'), isTrue);
    // Gboard adds a trailing space after autocomplete.
    expect(isPlausibleEmail('me@x.de '), isTrue);
  });

  test('rejects malformed emails', () {
    expect(isPlausibleEmail('no-at'), isFalse);
    expect(isPlausibleEmail('a@b'), isFalse);
    expect(isPlausibleEmail('a b@x.de'), isFalse);
  });

  test('auth service has no domain allow-list', () {
    expect(
      () => AuthServiceImpl.validateEmail('me@sub.example.co.uk'),
      returnsNormally,
    );
    expect(() => AuthServiceImpl.validateEmail('a+b@x.de'), returnsNormally);
    expect(() => AuthServiceImpl.validateEmail('a@b'), throwsException);
  });
}
