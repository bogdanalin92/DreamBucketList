import 'package:firebase_auth/firebase_auth.dart';
import '../../models/bucket_list_item.dart';

/// Interface for Firebase services that defines the contract for all Firebase operations.
///
/// This interface is implemented by concrete Firebase service classes and allows for:
/// - Authentication operations
/// - Bucket list item CRUD operations
/// - Data synchronization
///
/// Used by: SyncService, BucketListViewModel, AuthViewModel, SharedBucketListScreen
abstract class FirebaseServiceInterface {
  /// Get the current authenticated user or null if not authenticated
  User? get currentUser;

  /// Get the authentication state changes stream
  Stream<User?> get authStateChanges;

  /// Check if there is an authenticated user
  bool get isAuthenticated;

  /// Get bucket list items for the current user as a stream
  Stream<List<BucketListItem>> getBucketListStream();

  /// Create or overwrite (merge) an item in Firestore. A deleted item is
  /// written as a tombstone (`isDeleted: true`, `shareable: false`).
  Future<void> upsertBucketListItem(BucketListItem item);

  /// One-shot fetch of all the current user's items, tombstones included.
  /// Throws on Firestore errors; returns [] when not authenticated.
  Future<List<BucketListItem>> fetchAccountItems();

  /// Delete a bucket list item from Firestore by its ID
  Future<void> deleteBucketListItem(String id);

  /// Get shared bucket list items from a specific user by their user ID
  Stream<List<BucketListItem>> getSharedBucketListByUserId(String userId);

  /// Publish the current user's shared item IDs to `shares/{uid}` so others
  /// can fetch them by ID. Best effort; never throws.
  Future<void> publishSharedItems();

  /// Deletes the cloud copies (item and photo) of [ids] and the current
  /// user's share list. For items 1.0.1+13 shared while anonymous; throws
  /// if anything may be left, so the caller retries.
  Future<void> removeSharedCopies(List<String> ids);
}
