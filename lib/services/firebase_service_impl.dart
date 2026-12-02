import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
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

  /// Value for the Firestore `image` field: local files are uploaded and
  /// replaced by a cloud image marker.
  Future<String?> _cloudImage(BucketListItem item) async {
    final image = item.image;
    if (!LocalImageService().isLocalPath(image)) return image;
    return CloudImageService().upload(
      itemId: item.id,
      userId: item.userId,
      localPath: image!,
    );
  }

  @override
  Future<void> upsertBucketListItem(BucketListItem item) async {
    if (!isAuthenticated) {
      debugPrint('Cannot upsert item: User is not authenticated');
      throw Exception('User is not authenticated');
    }

    try {
      String? image;
      if (item.isDeleted) {
        // Not best effort: a tombstone must not leave its photo readable;
        // a failure here is retried on the next sync.
        await CloudImageService().delete(item.id);
      } else {
        image = await _cloudImage(item);
      }
      // Explicit fields only: local flags (localOnly, hasRemoteCopy,
      // removeFromBackup, isSyncedWithFirebase) never reach Firestore.
      await _firestore.collection(collectionName).doc(item.id).set({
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
      }, SetOptions(merge: true));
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

      // Best effort: a leftover image must not block deleting the item.
      try {
        await CloudImageService().delete(id);
      } catch (e) {
        debugPrint('Error deleting item image: ${e.runtimeType}');
      }

      // Deleting a missing document succeeds, so no existence check is needed.
      await _firestore.collection(collectionName).doc(id).delete();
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
    );
  }
}
