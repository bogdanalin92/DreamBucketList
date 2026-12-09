import 'package:bucketlist/constants/dream_placeholders.dart';
import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/utils/stable_hash.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  BucketListItem dream(String id, {String? image}) =>
      BucketListItem(userId: 'u', id: id, item: 'Dream', image: image);

  test('stableHash is fixed across runs (FNV-1a reference values)', () {
    expect(stableHash(''), 0x811c9dc5);
    expect(stableHash('a'), 0xe40c292c);
  });

  test('a dream with a photo shows its photo', () {
    expect(dreamImageOf(dream('1', image: 'a.png')), 'a.png');
  });

  test('a dream without a photo always gets the same placeholder', () {
    final first = dreamImageOf(dream('1733750000000'));
    expect(dreamPlaceholders, contains(first));
    expect(dreamImageOf(dream('1733750000000')), first);
    expect(dreamImageOf(dream('1733750000000', image: '')), first);
  });

  test('placeholders are spread across dreams', () {
    final used = {
      for (var i = 0; i < 60; i++) dreamImageOf(dream('17337500000$i')),
    };
    expect(used.length, dreamPlaceholders.length);
  });

  test('every placeholder is bundled', () async {
    for (final path in dreamPlaceholders) {
      expect((await rootBundle.load(path)).lengthInBytes, greaterThan(0));
    }
  });
}
