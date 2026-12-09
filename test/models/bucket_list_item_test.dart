import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  BucketListItem base({
    bool localOnly = false,
    bool hasRemoteCopy = false,
    bool removeFromBackup = false,
  }) => BucketListItem(
    userId: 'u1',
    id: 'i1',
    item: 'Dream',
    price: 5,
    image: 'a.png',
    details: 'd',
    localOnly: localOnly,
    hasRemoteCopy: hasRemoteCopy,
    removeFromBackup: removeFromBackup,
  );

  Map<String, dynamic> oldJson() => {
    'id': 'i1',
    'item': 'Dream',
    'userId': 'u1',
  };

  test('copyWith clearImage/clearPrice/clearDetails remove values', () {
    final cleared = base().copyWith(
      clearImage: true,
      clearPrice: true,
      clearDetails: true,
    );
    expect(cleared.image, isNull);
    expect(cleared.price, isNull);
    expect(cleared.details, isNull);
  });

  test('copyWith without clear flags keeps values', () {
    final kept = base().copyWith(item: 'X');
    expect(kept.image, 'a.png');
    expect(kept.price, 5);
    expect(kept.details, 'd');
  });

  test('fromJson without userId becomes legacy-local and localOnly', () {
    final i = BucketListItem.fromJson({'id': 'i1', 'item': 'Dream'});
    expect(i.userId, 'legacy-local');
    expect(i.localOnly, isTrue);
  });

  test('fromJson with empty userId becomes legacy-local and localOnly', () {
    final i = BucketListItem.fromJson({...oldJson(), 'userId': ''});
    expect(i.userId, 'legacy-local');
    expect(i.localOnly, isTrue);
  });

  test('toJson/fromJson round-trips localOnly', () {
    final i = BucketListItem.fromJson(base(localOnly: true).toJson());
    expect(i.localOnly, isTrue);
  });

  test('toJson/fromJson round-trips hasRemoteCopy and removeFromBackup', () {
    final json = base(hasRemoteCopy: true, removeFromBackup: true).toJson();
    expect(json['hasRemoteCopy'], isTrue);
    expect(json['removeFromBackup'], isTrue);
    final i = BucketListItem.fromJson(json);
    expect(i.hasRemoteCopy, isTrue);
    expect(i.removeFromBackup, isTrue);
  });

  test('missing new keys default to false', () {
    final i = BucketListItem.fromJson(oldJson());
    expect(i.localOnly, isFalse);
    expect(i.hasRemoteCopy, isFalse);
    expect(i.removeFromBackup, isFalse);
  });

  group('completedAt and currency', () {
    final reached = DateTime.utc(2026, 5, 3, 10);

    test('round-trip through toJson/fromJson', () {
      final i = BucketListItem.fromJson(
        base().copyWith(completedAt: reached, currency: 'RON').toJson(),
      );
      expect(i.completedAt, reached);
      expect(i.currency, 'RON');
    });

    test('missing keys default to null', () {
      final i = BucketListItem.fromJson(oldJson());
      expect(i.completedAt, isNull);
      expect(i.currency, isNull);
    });

    test('clear flags remove the values', () {
      final i = base()
          .copyWith(completedAt: reached, currency: 'RON')
          .copyWith(clearCompletedAt: true, clearCurrency: true);
      expect(i.completedAt, isNull);
      expect(i.currency, isNull);
    });

    test('withCompletion stamps, keeps and clears the date', () {
      final done = base().withCompletion(true, now: reached);
      expect(done.complete, isTrue);
      expect(done.completedAt, reached);
      // Unchanged state keeps the original date.
      expect(done.withCompletion(true).completedAt, reached);
      final undone = done.withCompletion(false);
      expect(undone.complete, isFalse);
      expect(undone.completedAt, isNull);
    });
  });

  group('hasSameContent', () {
    test('equal copies match', () {
      expect(base().hasSameContent(base()), isTrue);
    });

    test('the same instant in UTC and local time matches', () {
      final t = DateTime.utc(2026, 5, 3, 10);
      expect(
        base()
            .copyWith(completedAt: t)
            .hasSameContent(base().copyWith(completedAt: t.toLocal())),
        isTrue,
      );
    });

    test('tag order, duplicates and each tracked field are compared', () {
      final tagged = base().copyWith(tags: ['a', 'b']);
      expect(tagged.hasSameContent(base().copyWith(tags: ['b', 'a'])), isFalse);
      expect(
        base()
            .copyWith(tags: ['a', 'a', 'b'])
            .hasSameContent(base().copyWith(tags: ['a', 'b', 'b'])),
        isFalse,
      );
      for (final changed in [
        base().copyWith(item: 'Other'),
        base().copyWith(price: 6),
        base().copyWith(complete: true),
        base().copyWith(details: 'x'),
        base().copyWith(shareable: true),
        base().copyWith(localOnly: true),
        base().copyWith(isSyncedWithFirebase: true),
        base().copyWith(image: 'b.png'),
        base().copyWith(currency: 'RON'),
        base().copyWith(completedAt: DateTime.utc(2026)),
      ]) {
        expect(base().hasSameContent(changed), isFalse);
      }
    });
  });
}
