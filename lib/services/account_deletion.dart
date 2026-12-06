import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/bucket_list_item.dart';
import 'cloud_image_service.dart';

/// Replaces every `firestore-image:` marker with a local copy made by
/// [saveLocally], so photos survive deletion of the cloud data. Throws on any
/// failure except a photo that no longer exists in the cloud.
Future<List<BucketListItem>> localizeCloudImages(
  List<BucketListItem> items,
  Future<String> Function(String marker) saveLocally,
) async {
  final result = <BucketListItem>[];
  for (final item in items) {
    if (!CloudImageService.isCloudImage(item.image)) {
      result.add(item);
      continue;
    }
    try {
      result.add(item.copyWith(image: await saveLocally(item.image!)));
    } on StateError {
      // The photo is already gone (CloudImageService: 'Shared image not
      // found'); keep the dangling marker rather than block deletion.
      result.add(item);
    }
  }
  return result;
}

/// Deletes every Firestore document owned by [uid]: their items and item
/// images, their share list and their user profile.
Future<void> deleteCloudData(FirebaseFirestore db, String uid) async {
  const server = GetOptions(source: Source.server);
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> owned(
    String collection,
  ) async =>
      (await db
          .collection(collection)
          .where('userId', isEqualTo: uid)
          .get(server)).docs;
  final items = await owned('bucket_list_items');
  // Rules deny deleting a live private item until a separate, earlier write
  // marks it `removing` (protection against 1.0.1+13 clients).
  await _inBatches(db, [
    for (final d in items)
      if (d.data()['shareable'] != true && d.data()['isDeleted'] != true)
        d.reference,
  ], (batch, ref) => batch.update(ref, {'removing': true}));
  await _inBatches(
    db,
    [
      for (final d in items) d.reference,
      for (final d in await owned(CloudImageService.collection)) d.reference,
      db.collection('shares').doc(uid),
      db.collection('users').doc(uid),
    ],
    (batch, ref) => batch.delete(ref),
    size: 20,
  );
}

/// Firestore allows 500 writes per batch; stay well below. Deletes use 20:
/// each photo delete can cost one rules lookup (photoInUse), and a request
/// may make at most 20.
Future<void> _inBatches(
  FirebaseFirestore db,
  List<DocumentReference> refs,
  void Function(WriteBatch batch, DocumentReference ref) write, {
  int size = 400,
}) async {
  for (var i = 0; i < refs.length; i += size) {
    final batch = db.batch();
    for (final ref in refs.skip(i).take(size)) {
      write(batch, ref);
    }
    await batch.commit();
  }
}

/// Maps a failure during account deletion to an [AccountDeletionException]
/// code. 'network' promises the user nothing was deleted, so it is only used
/// before any cloud data is gone.
String accountDeletionCode(Object error, {required bool cloudDataDeleted}) {
  if (error is! FirebaseAuthException) return 'unknown';
  switch (error.code) {
    case 'wrong-password':
    case 'invalid-credential':
      return 'wrong-password';
    case 'requires-recent-login':
      return 'requires-recent-login';
    case 'network-request-failed':
      return cloudDataDeleted ? 'unknown' : 'network';
    default:
      return 'unknown';
  }
}
