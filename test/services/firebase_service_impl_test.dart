import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/services/firebase_service_impl.dart';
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

void main() {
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
}
