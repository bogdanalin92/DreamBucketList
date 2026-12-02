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
              return snapshot.docs
                  .map((doc) {
                    final data = doc.data();
                    final userId = data['userId'] as String? ?? '';
                    if (userId.isEmpty) {
                      debugPrint('Skipping item ${doc.id} due to empty userId');
                      return null;
                    }

                    // Extract tags from the document
                    List<String> tags = [];
                    if (data['tags'] != null) {
                      tags = List<String>.from(data['tags']);
                    }

                    return BucketListItem(
                      userId: userId,
                      id: doc.id,
                      item: data['item'] as String? ?? '',
                      price: (data['price'] as num?)?.toDouble(),
                      details: data['details'] as String? ?? '',
                      complete: data['complete'] as bool? ?? false,
                      shareable: data['shareable'] as bool? ?? false,
                      image: data['image'] as String?,
                      isDeleted: data['isDeleted'] as bool? ?? false,
                      lastModified:
                          (data['lastModified'] as Timestamp?)?.toDate(),
                      isSyncedWithFirebase: true,
                      tags: tags, // Include tags in the item
                    );
                  })
                  .where((item) => item != null)
                  .cast<BucketListItem>()
                  .toList();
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
  Future<void> addBucketListItem(BucketListItem item) async {
    try {
      if (!isAuthenticated) {
        debugPrint('Cannot add item: User is not authenticated');
        throw Exception('User is not authenticated');
      }

      final image = await _cloudImage(item);
      await _firestore.collection(collectionName).doc(item.id).set({
        'userId': item.userId,
        'item': item.item,
        'price': item.price,
        'details': item.details,
        'complete': item.complete,
        'shareable': item.shareable,
        'image': image,
        'isDeleted': false,
        'lastModified': FieldValue.serverTimestamp(),
        'timestamp': FieldValue.serverTimestamp(),
        'tags': item.tags, // Add tags to Firebase document
      });
      await publishSharedItems();
    } catch (e) {
      debugPrint('Error adding bucket list item: ${e.runtimeType}');
      throw e; // Rethrow to handle in SyncService
    }
  }

  @override
  Future<void> updateBucketListItem(BucketListItem item) async {
    if (!isAuthenticated) {
      debugPrint('Cannot update item: User is not authenticated');
      throw Exception('User is not authenticated');
    }

    final docRef = _firestore.collection(collectionName).doc(item.id);
    try {
      final image = await _cloudImage(item);
      // Use a transaction to ensure atomic update
      await _firestore.runTransaction((transaction) async {
        transaction.set(docRef, {
          'userId': item.userId,
          'item': item.item,
          'price': item.price,
          'details': item.details,
          'complete': item.complete,
          'shareable': item.shareable,
          'image': image,
          'isDeleted': false,
          'lastModified': FieldValue.serverTimestamp(),
          'timestamp': FieldValue.serverTimestamp(),
          'tags': item.tags, // Add tags to Firebase document
        });
      });
      await publishSharedItems();
    } catch (e) {
      debugPrint('Error updating bucket list item: ${e.runtimeType}');
      throw e;
    }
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

      // First check if the document exists
      final doc = await _firestore.collection(collectionName).doc(id).get();
      if (!doc.exists) {
        debugPrint('Document does not exist, possibly already deleted');
        return;
      }

      // Actually delete the document completely from Firestore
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
