import 'package:bucketlist/models/bucket_list_item.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:bucketlist/services/cloud_image_service.dart';
import 'package:bucketlist/services/firebase_service_impl.dart';
import 'package:bucketlist/services/preferences_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeUser implements User {
  @override
  String get uid => 'owner';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuth implements FirebaseAuth {
  @override
  User? get currentUser => _FakeUser();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A batch whose commit never completes (offline, app killed before it lands).
class _HangingBatch implements WriteBatch {
  @override
  void set<T>(DocumentReference<T> d, T data, [SetOptions? options]) {}
  @override
  WriteBatch delete(DocumentReference document) => this;
  @override
  Future<void> commit() => Completer<void>().future;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingFirestore extends FakeFirebaseFirestore {
  int batches = 0;
  bool hang = false;
  @override
  WriteBatch batch() {
    batches++;
    return hang ? _HangingBatch() : super.batch();
  }
}

void main() {
  late Directory dir;
  late PreferencesService prefs;
  late _CountingFirestore firestore;
  late FirebaseServiceImpl service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await PreferencesService.getInstance();
    await prefs.setPhotoConsent(false);
    await prefs.setPhotoBackupConsent(false);
    await prefs.setUploadedImageVersion('a', null);
    dir = await Directory.current.createTemp('img_test_');
    firestore = _CountingFirestore();
    service = FirebaseServiceImpl(firestore: firestore, auth: _FakeAuth());
  });

  tearDown(() => dir.delete(recursive: true));

  Future<String> photo({int size = 10, String name = 'v1'}) async {
    final f = File('${dir.path}/$name.jpg')..writeAsBytesSync(Uint8List(size));
    // isLocalPath needs a leading slash: drop a Windows drive letter.
    return f.path.replaceAll(r'\', '/').replaceFirst(RegExp(r'^[A-Za-z]:'), '');
  }

  BucketListItem dream(
    String? image, {
    bool shareable = false,
    String t = 'T',
  }) => BucketListItem(
    userId: 'owner',
    id: 'a',
    item: t,
    shareable: shareable,
    image: image,
    lastModified: DateTime.utc(2026),
  );

  Future<Map<String, dynamic>?> imageDoc() async =>
      (await firestore.collection('item_images').doc('a').get()).data();
  Future<Object?> remoteImage() async =>
      (await firestore.collection('bucket_list_items').doc('a').get())
          .data()!['image'];

  test('upsert writes client lastModified', () async {
    final firestore = FakeFirebaseFirestore();
    final service = FirebaseServiceImpl(
      firestore: firestore,
      auth: _FakeAuth(),
    );
    final edited = DateTime.utc(2026, 1, 2, 3, 4, 5);

    await service.upsertBucketListItem(
      BucketListItem(
        userId: 'owner',
        id: 'a',
        item: 'Dream',
        shareable: true,
        lastModified: edited,
        localOnly: true,
        hasRemoteCopy: true,
      ),
    );

    final data =
        (await firestore.collection('bucket_list_items').doc('a').get())
            .data()!;
    expect((data['lastModified'] as Timestamp).toDate().toUtc(), edited);
    expect(data['isDeleted'], false);
    expect(data['shareable'], true);
    expect(data.keys, isNot(contains('localOnly')));
    expect(data.keys, isNot(contains('hasRemoteCopy')));
    expect(data.keys, isNot(contains('removeFromBackup')));
    expect(data.keys, isNot(contains('isSyncedWithFirebase')));

    final fetched = await service.fetchAccountItems();
    expect(fetched.single.id, 'a');
    expect(fetched.single.lastModified!.toUtc(), edited);
  });

  test(
    'upsert writes completedAt and currency, and omits them when unset',
    () async {
      final ref = firestore.collection('bucket_list_items').doc('a');
      final reached = DateTime.utc(2026, 5, 3);
      await service.upsertBucketListItem(
        dream(
          null,
        ).copyWith(complete: true, completedAt: reached, currency: 'RON'),
      );
      var data = (await ref.get()).data()!;
      expect((data['completedAt'] as Timestamp).toDate().toUtc(), reached);
      expect(data['currency'], 'RON');
      final fetched = (await service.fetchAccountItems()).single;
      expect(fetched.completedAt, reached);
      expect(fetched.currency, 'RON');

      // Keys stay absent, so rules older than Phase G accept the write.
      await service.upsertBucketListItem(dream(null));
      data = (await ref.get()).data()!;
      expect(data.containsKey('completedAt'), isFalse);
      expect(data.containsKey('currency'), isFalse);
    },
  );

  test(
    'a malformed currency is left out, so the write still passes rules',
    () async {
      await service.upsertBucketListItem(
        dream(null).copyWith(currency: 'euro'),
      );
      final data =
          (await firestore.collection('bucket_list_items').doc('a').get())
              .data()!;
      expect(data.containsKey('currency'), isFalse);
    },
  );

  group('photo backup', () {
    test('upload stores blob with owner', () async {
      await prefs.setPhotoBackupConsent(true);
      await service.upsertBucketListItem(dream(await photo()));
      final doc = await imageDoc();
      expect(doc!['userId'], 'owner');
      expect((doc['data'] as Blob).bytes.length, 10);
      expect(doc.keys.toSet(), {'userId', 'data', 'updatedAt'});
      expect(await remoteImage(), CloudImageService.markerFor('a', 'v1'));
    });

    test('oversize photo syncs the item without it, writes nothing', () async {
      await prefs.setPhotoBackupConsent(true);
      final path = await photo(size: CloudImageService.maxBytes + 1);
      await service.upsertBucketListItem(dream(path));
      expect(await imageDoc(), isNull);
      expect(await remoteImage(), isNull);
    });

    test('legacy consent uploads shared but not private photos', () async {
      await prefs.setPhotoConsent(true);
      await service.upsertBucketListItem(dream(await photo()));
      expect(await imageDoc(), isNull);
      expect(await remoteImage(), isNull);
      await service.upsertBucketListItem(dream(await photo(), shareable: true));
      expect(await imageDoc(), isNotNull);
    });

    test('no consent never uploads', () async {
      await service.upsertBucketListItem(dream(await photo(), shareable: true));
      expect(await imageDoc(), isNull);
    });

    test('unchanged photo is not re-uploaded on item edit', () async {
      await prefs.setPhotoBackupConsent(true);
      final path = await photo();
      await service.upsertBucketListItem(dream(path));
      await firestore.collection('item_images').doc('a').set({
        'userId': 'owner',
        'data': Blob(Uint8List.fromList([9])),
        'updatedAt': Timestamp.now(),
      });
      await service.upsertBucketListItem(dream(path, t: 'renamed'));
      expect((((await imageDoc())!['data']) as Blob).bytes, [9]);
      expect(await remoteImage(), CloudImageService.markerFor('a', 'v1'));
    });

    test('a replaced photo is uploaded again', () async {
      await prefs.setPhotoBackupConsent(true);
      await service.upsertBucketListItem(dream(await photo()));
      await service.upsertBucketListItem(
        dream(await photo(size: 20, name: 'v2')),
      );
      expect(((await imageDoc())!['data'] as Blob).bytes.length, 20);
      expect(await remoteImage(), CloudImageService.markerFor('a', 'v2'));
    });

    test(
      'gate-off upsert nulls image and deletes the doc in one batch',
      () async {
        await prefs.setPhotoBackupConsent(true);
        final path = await photo();
        await service.upsertBucketListItem(dream(path));
        expect(await imageDoc(), isNotNull);
        await prefs.setPhotoBackupConsent(false);
        firestore.batches = 0;
        await service.upsertBucketListItem(dream(path));
        expect(firestore.batches, 1);
        expect(await imageDoc(), isNull);
        expect(await remoteImage(), isNull);
        // re-enabling uploads again (the version record was cleared)
        await prefs.setPhotoBackupConsent(true);
        await service.upsertBucketListItem(dream(path));
        expect(await imageDoc(), isNotNull);
      },
    );

    test('removing the photo deletes the uploaded image', () async {
      await prefs.setPhotoBackupConsent(true);
      await service.upsertBucketListItem(dream(await photo()));
      await service.upsertBucketListItem(dream(null));
      expect(await imageDoc(), isNull);
      expect(await remoteImage(), isNull);
    });

    test('upload record is cleared even if the delete never commits', () async {
      await prefs.setPhotoBackupConsent(true);
      await service.upsertBucketListItem(dream(await photo()));
      expect(prefs.getUploadedImageVersion('a'), 'v1');
      firestore.hang = true;
      unawaited(service.deleteBucketListItem('a'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(prefs.getUploadedImageVersion('a'), isNull);
    });

    test('item without a photo issues no image delete batch', () async {
      firestore.batches = 0;
      await service.upsertBucketListItem(dream(null));
      expect(firestore.batches, 0);
    });

    test('tombstone deletes the item image in one batch', () async {
      await prefs.setPhotoBackupConsent(true);
      await service.upsertBucketListItem(dream(await photo()));
      firestore.batches = 0;
      await service.upsertBucketListItem(dream(null).copyWith(isDeleted: true));
      expect(firestore.batches, 1);
      expect(await imageDoc(), isNull);
    });

    test('deleteBucketListItem removes item and image in one batch', () async {
      await prefs.setPhotoBackupConsent(true);
      await service.upsertBucketListItem(dream(await photo()));
      firestore.batches = 0;
      await service.deleteBucketListItem('a');
      expect(firestore.batches, 1);
      expect(await imageDoc(), isNull);
      expect(
        (await firestore.collection('bucket_list_items').doc('a').get()).exists,
        isFalse,
      );
    });
  });

  group('remote delete order (1.0.1+13 protection)', () {
    test(
      'deleteBucketListItem marks the doc removing before deleting it',
      () async {
        final ref = firestore.collection('bucket_list_items').doc('a');
        await ref.set({'userId': 'owner', 'item': 'T', 'shareable': false});
        final states = <Map<String, dynamic>?>[];
        final sub = ref.snapshots().listen((d) => states.add(d.data()));
        await Future<void>.delayed(Duration.zero);
        await service.deleteBucketListItem('a');
        await Future<void>.delayed(Duration.zero);
        await sub.cancel();
        expect(states.last, isNull);
        final marked = states.indexWhere((d) => d?['removing'] == true);
        expect(marked, greaterThan(0));
        expect(marked, states.length - 2);
      },
    );

    test('deleting a missing doc still succeeds', () async {
      await service.deleteBucketListItem('nope');
    });

    test('upsert clears a leftover removing marker', () async {
      await firestore.collection('bucket_list_items').doc('a').set({
        'userId': 'owner',
        'removing': true,
      });
      await service.upsertBucketListItem(dream(null));
      final data =
          (await firestore.collection('bucket_list_items').doc('a').get())
              .data()!;
      expect(data.containsKey('removing'), isFalse);
    });

    test(
      'removing the photo of a backed-up item deletes an image this device did not upload',
      () async {
        await firestore.collection('item_images').doc('a').set({
          'userId': 'owner',
          'data': Blob(Uint8List.fromList([1])),
        });
        firestore.batches = 0;
        await service.upsertBucketListItem(
          dream(null).copyWith(hasRemoteCopy: true),
        );
        expect(firestore.batches, 1);
        expect(await imageDoc(), isNull);
      },
    );

    test(
      'removeSharedCopies deletes items, images and the share list',
      () async {
        for (final id in ['s1', 's2', 'keep']) {
          await firestore.collection('bucket_list_items').doc(id).set({
            'userId': 'owner',
            'shareable': true,
          });
          await firestore.collection('item_images').doc(id).set({
            'userId': 'owner',
          });
        }
        await firestore.collection('shares').doc('owner').set({
          'itemIds': ['s1', 's2', 'keep'],
        });
        await service.removeSharedCopies(['s1', 's2']);
        final items = await firestore.collection('bucket_list_items').get();
        expect(items.docs.map((d) => d.id), ['keep']);
        final images = await firestore.collection('item_images').get();
        expect(images.docs.map((d) => d.id), ['keep']);
        expect(
          (await firestore.collection('shares').doc('owner').get()).exists,
          isFalse,
        );
      },
    );
  });
}
