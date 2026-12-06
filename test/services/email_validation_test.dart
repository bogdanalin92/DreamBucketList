import 'package:flutter_test/flutter_test.dart';
import 'package:bucketlist/utils/email.dart';

void main() {
  test('accepts plausible emails', () {
    expect(isPlausibleEmail('a+b@x.de'), isTrue);
    expect(isPlausibleEmail('me@sub.example.co.uk'), isTrue);
  });

  test('rejects malformed emails', () {
    expect(isPlausibleEmail('no-at'), isFalse);
    expect(isPlausibleEmail('a@b'), isFalse);
    expect(isPlausibleEmail('a b@x.de'), isFalse);
  });
}
