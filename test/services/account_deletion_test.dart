import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/services/account_deletion.dart';
import 'package:bucketlist/services/interfaces/auth_service_interface.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'deleteCloudData removes only the user\'s docs across multiple batches',
    () async {
      final db = FakeFirebaseFirestore();
      for (var i = 0; i < 450; i++) {
        await db.collection('bucket_list_items').doc('own$i').set({
          'userId': 'me',
        });
      }
      await db.collection('bucket_list_items').doc('f1').set({
        'userId': 'other',
      });
      await db.collection('bucket_list_items').doc('f2').set({
        'userId': 'other',
      });
      await db.collection('item_images').doc('own0').set({'userId': 'me'});
      await db.collection('item_images').doc('own1').set({'userId': 'me'});
      await db.collection('item_images').doc('f1').set({'userId': 'other'});
      await db.collection('shares').doc('me').set({'items': []});
      await db.collection('shares').doc('other').set({'items': []});
      await db.collection('users').doc('me').set({'email': 'x'});
      await db.collection('users').doc('other').set({'email': 'y'});

      await deleteCloudData(db, 'me');

      final items = await db.collection('bucket_list_items').get();
      expect(items.docs.map((d) => d.id), unorderedEquals(['f1', 'f2']));
      final images = await db.collection('item_images').get();
      expect(images.docs.map((d) => d.id), ['f1']);
      expect((await db.collection('shares').doc('me').get()).exists, isFalse);
      expect((await db.collection('users').doc('me').get()).exists, isFalse);
      expect((await db.collection('shares').doc('other').get()).exists, isTrue);
      expect((await db.collection('users').doc('other').get()).exists, isTrue);
    },
  );

  test(
    'deleteCloudData marks live private items removing before deleting',
    () async {
      final db = FakeFirebaseFirestore();
      final col = db.collection('bucket_list_items');
      await col.doc('p').set({'userId': 'me', 'shareable': false});
      await col.doc('s').set({'userId': 'me', 'shareable': true});
      await col.doc('t').set({
        'userId': 'me',
        'shareable': false,
        'isDeleted': true,
      });
      final seen = <String, List<Map<String, dynamic>?>>{};
      final subs = [
        for (final id in ['p', 's', 't'])
          col
              .doc(id)
              .snapshots()
              .listen((d) => (seen[id] ??= []).add(d.data())),
      ];
      await Future<void>.delayed(Duration.zero);
      await deleteCloudData(db, 'me');
      await Future<void>.delayed(Duration.zero);
      for (final sub in subs) {
        await sub.cancel();
      }
      expect((await col.get()).docs, isEmpty);
      expect(seen['p']!.any((d) => d?['removing'] == true), isTrue);
      // Shared items and tombstones may be deleted directly.
      expect(seen['s']!.any((d) => d?['removing'] == true), isFalse);
      expect(seen['t']!.any((d) => d?['removing'] == true), isFalse);
    },
  );

  test('deletion keeps cloud photos as local files', () async {
    final items = [
      BucketListItem(
        userId: 'me',
        id: 'a',
        item: 'A',
        image: 'firestore-image:a/v1',
      ),
      BucketListItem(
        userId: 'me',
        id: 'b',
        item: 'B',
        image: 'https://x/y.jpg',
      ),
      BucketListItem(userId: 'me', id: 'c', item: 'C', image: '/data/c.jpg'),
      BucketListItem(userId: 'me', id: 'd', item: 'D'),
    ];

    final result = await localizeCloudImages(
      items,
      (marker) async => '/local/${marker.split(':').last.split('/').first}.jpg',
    );

    expect(result.map((i) => i.image), [
      '/local/a.jpg',
      'https://x/y.jpg',
      '/data/c.jpg',
      null,
    ]);
    expect(result.map((i) => i.id), ['a', 'b', 'c', 'd']);

    await expectLater(
      localizeCloudImages(
        items,
        (_) async => throw FirebaseException(plugin: 'cloud_firestore'),
      ),
      throwsA(isA<FirebaseException>()),
    );
  });

  test('a missing cloud photo does not block localizing the rest', () async {
    final items = [
      BucketListItem(
        userId: 'me',
        id: 'gone',
        item: 'G',
        image: 'firestore-image:gone/v1',
      ),
      BucketListItem(
        userId: 'me',
        id: 'a',
        item: 'A',
        image: 'firestore-image:a/v1',
      ),
    ];

    final result = await localizeCloudImages(items, (marker) async {
      if (marker.contains('gone')) throw StateError('Shared image not found');
      return '/local/a.jpg';
    });

    expect(result.map((i) => i.image), [
      'firestore-image:gone/v1',
      '/local/a.jpg',
    ]);
  });

  group('accountDeletionCode', () {
    test('maps auth codes', () {
      for (final entry
          in {
            'wrong-password': 'wrong-password',
            'invalid-credential': 'wrong-password',
            'requires-recent-login': 'requires-recent-login',
            'network-request-failed': 'network',
            'too-many-requests': 'unknown',
          }.entries) {
        expect(
          accountDeletionCode(
            FirebaseAuthException(code: entry.key),
            cloudDataDeleted: false,
          ),
          entry.value,
        );
      }
    });

    test('never says nothing was deleted once cloud data is gone', () {
      expect(
        accountDeletionCode(
          FirebaseAuthException(code: 'network-request-failed'),
          cloudDataDeleted: true,
        ),
        'unknown',
      );
      expect(
        accountDeletionCode(
          FirebaseAuthException(code: 'requires-recent-login'),
          cloudDataDeleted: true,
        ),
        'requires-recent-login',
      );
      expect(
        accountDeletionCode(Exception('x'), cloudDataDeleted: false),
        'unknown',
      );
    });

    test('exception carries its code', () {
      expect(const AccountDeletionException('network').code, 'network');
    });
  });
}
