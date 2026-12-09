import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../constants/currencies.dart';
import '../models/bucket_list_item.dart';
import 'cloud_image_service.dart';
import 'interfaces/firebase_service_interface.dart';
import 'local_image_service.dart';

/// Implementation of the Firebase Service Interface
///
/// Provides concrete implementations for all Firebase Firestore operations
/// related to bucket list items. This class handles data persistence, retrieval,
/// updates, and deletion in Firebase Firestore.
///
/// Used by: SyncService, BucketListViewModel, SharedBucketListScreen
class FirebaseServiceImpl implements FirebaseServiceInterface {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final String collectionName;

  /// Creates a FirebaseServiceImpl with optional Firestore and Auth instances for testing
  FirebaseServiceImpl({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    this.collectionName = 'bucket_list_items',
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance;

  @override
  User? get currentUser => _auth.currentUser;

  @override
  bool get isAuthenticated => _auth.currentUser != null;

  @override
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  @override
  Stream<List<BucketListItem>> getBucketListStream() {
    final user = _auth.currentUser;
    if (user == null) {
      return Stream.value([]); // Return empty list for unauthenticated users
    }

    try {
      // Get items for the current user, including anonymous
      return _firestore
          .collection(collectionName)
          .where('userId', isEqualTo: user.uid)
          .where('isDeleted', isEqualTo: false)
          .orderBy('lastModified', descending: true)
          // Errors (permission-denied, App Check) must reach listeners: the
          // shared screen shows Retry and sync's `.first` fails instead of hanging.
          .snapshots()
          .map((snapshot) {
            try {
              return _itemsFromSnapshot(snapshot);
            } catch (e) {
              debugPrint('Error parsing Firestore data: ${e.runtimeType}');
              return [];
            }
          });
    } catch (e) {
      debugPrint('Error setting up Firestore stream: ${e.runtimeType}');
      return Stream.value([]);
    }
  }

  late final CloudImageService _images = CloudImageService.using(_firestore);

  /// Writes [ref]; with [deleteImageOf] the image document goes in the same
  /// batch, so the item and its photo never disagree.
  Future<void> _write(
    DocumentReference<Map<String, dynamic>> ref, {
    Map<String, dynamic>? data,
    String? deleteImageOf,
  }) async {
    if (deleteImageOf == null) {
      await ref.set(data!, SetOptions(merge: true));
      return;
    }
    final batch = _firestore.batch();
    if (data == null) {
      batch.delete(ref);
    } else {
      batch.set(ref, data, SetOptions(merge: true));
    }
    batch.delete(_images.imageRef(deleteImageOf));
    // Before the commit: offline it may only land after an app restart, and a
    // stale record would then skip the re-upload and leave a dangling marker.
    await _images.forgetUploaded(deleteImageOf);
    await batch.commit();
  }

  @override
  Future<void> upsertBucketListItem(BucketListItem item) async {
    if (!isAuthenticated) {
      debugPrint('Cannot upsert item: User is not authenticated');
      throw Exception('User is not authenticated');
    }

    try {
      var image = item.image;
      // A tombstone must not leave its photo readable; a photo the user does
      // not (or no longer) allow in the cloud is removed with the same write.
      // Failures are retried on the next sync.
      var deleteImage = item.isDeleted;
      if (item.isDeleted) {
        image = null;
      } else if (LocalImageService().isLocalPath(image)) {
        // Before the item write: the item never points at a missing image.
        image = await _images.upload(
          itemId: item.id,
          userId: item.userId,
          localPath: image!,
          shareable: item.shareable,
        );
        deleteImage = image == null;
      }
      // The photo was removed or replaced by a link: drop what this device
      // uploaded, or (photo removed) what another device may have uploaded.
      if (!CloudImageService.isCloudImage(image) &&
          ((image == null && item.hasRemoteCopy) ||
              await _images.hasUploaded(item.id))) {
        deleteImage = true;
      }
      // Explicit fields only: local flags (localOnly, hasRemoteCopy,
      // removeFromBackup, isSyncedWithFirebase) never reach Firestore.
      await _write(
        _firestore.collection(collectionName).doc(item.id),
        deleteImageOf: deleteImage ? item.id : null,
        data: {
          'userId': item.userId,
          'item': item.item,
          'price': item.price,
          'details': item.details,
          'complete': item.complete,
          'shareable': item.isDeleted ? false : item.shareable,
          'image': image,
          'isDeleted': item.isDeleted,
          // Client time: the device is the source of truth for edit order.
          'lastModified': Timestamp.fromDate(
            item.lastModified ?? DateTime.now().toUtc(),
          ),
          'timestamp': FieldValue.serverTimestamp(),
          'tags': item.tags,
          // Delete, not null, when unset: the key stays absent, as rules
          // older than Phase G require.
          'completedAt':
              item.completedAt == null
                  ? FieldValue.delete()
                  : Timestamp.fromDate(item.completedAt!),
          // A malformed local value must not make the rules reject every
          // future write of this item.
          'currency':
              isCurrencyCode(item.currency)
                  ? item.currency
                  : FieldValue.delete(),
          // A delete that failed after its marker must not leave the item
          // deletable by 1.0.1+13 once it is backed up again.
          'removing': FieldValue.delete(),
        },
      );
      await publishSharedItems();
    } catch (e) {
      debugPrint('Error upserting bucket list item: ${e.runtimeType}');
      rethrow;
    }
  }

  @override
  Future<List<BucketListItem>> fetchAccountItems() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return [];
    // No isDeleted filter (reconcile needs remote tombstones) and no orderBy
    // (avoids needing a new composite index).
    final snapshot =
        await _firestore
            .collection(collectionName)
            .where('userId', isEqualTo: uid)
            .get();
    return _itemsFromSnapshot(snapshot);
  }

  @override
  Future<void> deleteBucketListItem(String id) async {
    try {
      if (!isAuthenticated) {
        debugPrint('Cannot delete item: User is not authenticated');
        throw Exception('User is not authenticated');
      }

      final ref = _firestore.collection(collectionName).doc(id);
      // Rules deny deleting a live private item unless a separate, earlier
      // write marked it (1.0.1+13 hard-deletes them). A missing, shared or
      // tombstoned doc needs no marker; the delete below fails if one did.
      try {
        await ref.update({'removing': true});
      } on FirebaseException catch (e) {
        debugPrint('Delete marker not written: ${e.code}');
      }
      // Deleting a missing document succeeds, so no existence check is needed.
      await _write(ref, deleteImageOf: id);
      debugPrint('Document successfully deleted from Firestore');
      await publishSharedItems();
    } catch (e) {
      debugPrint('Error deleting bucket list item: ${e.runtimeType}');
      rethrow;
    }
  }

  /// Owners publish the IDs of their shared items here; other users can only
  /// `get` items by ID (Firestore rules block listing shared items).
  DocumentReference<Map<String, dynamic>> _shareDoc(String uid) =>
      _firestore.collection('shares').doc(uid);

  @override
  Future<void> publishSharedItems() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    try {
      final snapshot =
          await _firestore
              .collection(collectionName)
              .where('userId', isEqualTo: uid)
              .where('shareable', isEqualTo: true)
              .where('isDeleted', isEqualTo: false)
              // shortcut: rules cap the list at 500 IDs; page it if users share more
              .limit(500)
              .get();
      await _shareDoc(uid).set({
        'itemIds': snapshot.docs.map((doc) => doc.id).toList(),
        'lastModified': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      // Best effort: the next write or sync republishes the list.
      debugPrint('Error publishing shared items: ${e.runtimeType}');
    }
  }

  @override
  Future<void> removeSharedCopies(List<String> ids) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Not signed in');
    for (final id in ids) {
      final batch =
          _firestore.batch()
            ..delete(_firestore.collection(collectionName).doc(id))
            ..delete(_images.imageRef(id));
      try {
        await batch.commit();
      } on FirebaseException catch (e) {
        // Denied: the cloud copy is not shared (rules let owners delete shared
        // items), so nobody else can read it or its photo.
        if (e.code != 'permission-denied') rethrow;
      }
    }
    await _shareDoc(uid).delete();
  }

  @override
  Stream<List<BucketListItem>> getSharedBucketListByUserId(String userId) {
    if (!isAuthenticated) return Stream.value([]);

    return _shareDoc(userId).snapshots().asyncMap((share) async {
      final ids = List<String>.from(share.data()?['itemIds'] ?? const []);
      final items = await Future.wait(
        ids.map((id) async {
          try {
            final doc =
                await _firestore.collection(collectionName).doc(id).get();
            final data = doc.data();
            return data == null ? null : _itemFromData(doc.id, data);
          } catch (e) {
            // Made private since the list was published: rules deny the read.
            return null;
          }
        }),
      );
      return visibleSharedItems(items.whereType<BucketListItem>(), userId);
    });
  }

  /// Items a viewer may see from [ownerId]'s share list, newest first.
  static List<BucketListItem> visibleSharedItems(
    Iterable<BucketListItem> items,
    String ownerId,
  ) {
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    return items
        .where((i) => i.shareable && !i.isDeleted && i.userId == ownerId)
        .toList()
      ..sort(
        (a, b) => (b.lastModified ?? epoch).compareTo(a.lastModified ?? epoch),
      );
  }

  /// Maps the current user's query results, skipping docs without an owner.
  List<BucketListItem> _itemsFromSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) => [
    for (final doc in snapshot.docs)
      if ((doc.data()['userId'] as String? ?? '').isNotEmpty)
        _itemFromData(doc.id, doc.data()),
  ];

  BucketListItem _itemFromData(String id, Map<String, dynamic> data) {
    return BucketListItem(
      userId: data['userId'] as String? ?? '',
      id: id,
      item: data['item'] as String? ?? '',
      price: (data['price'] as num?)?.toDouble(),
      details: data['details'] as String? ?? '',
      complete: data['complete'] as bool? ?? false,
      shareable: data['shareable'] as bool? ?? false,
      image: data['image'] as String?,
      isDeleted: data['isDeleted'] as bool? ?? false,
      lastModified: (data['lastModified'] as Timestamp?)?.toDate(),
      isSyncedWithFirebase: true,
      tags: List<String>.from(data['tags'] ?? const []),
      completedAt: (data['completedAt'] as Timestamp?)?.toDate().toUtc(),
      currency: data['currency'] as String?,
    );
  }
}
