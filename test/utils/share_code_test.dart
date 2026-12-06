import 'package:bucketlist/utils/share_code.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isValidShareCode', () {
    test('accepts a 28-char Firebase uid', () {
      expect(isValidShareCode('aB3dE5gH7jK9mN1pQ3sT5vW7yZ12'), isTrue);
    });

    test('accepts a code with surrounding whitespace', () {
      expect(isValidShareCode('  aB3dE5gH7jK9mN1pQ3sT5vW7yZ12\n'), isTrue);
    });

    test('rejects a URL', () {
      expect(isValidShareCode('https://evil.example'), isFalse);
    });

    test('rejects null, empty and whitespace-only', () {
      expect(isValidShareCode(null), isFalse);
      expect(isValidShareCode(''), isFalse);
      expect(isValidShareCode('   '), isFalse);
    });

    test('rejects 2 KB of text and too-short codes', () {
      expect(isValidShareCode('a' * 2048), isFalse);
      expect(isValidShareCode('a' * 19), isFalse);
    });
  });
}
