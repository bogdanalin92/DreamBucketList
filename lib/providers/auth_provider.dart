import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import '../services/sync_service.dart';
import '../services/interfaces/firebase_service_interface.dart';
import '../services/interfaces/auth_service_interface.dart';
import '../services/interfaces/local_storage_service_interface.dart';
import '../services/account_deletion.dart';
import '../services/cloud_image_service.dart';
import '../services/local_image_service.dart';
import '../models/user_model.dart';

/// Provider for authentication state and operations
///
/// This class provides authentication state to the widget tree and
/// handles authentication-related operations. It uses the AuthServiceInterface
/// and FirebaseServiceInterface to perform actual operations.
class AuthProvider extends ChangeNotifier {
  final AuthServiceInterface _authService;
  final FirebaseServiceInterface _firestoreService;
  final FirebaseFirestore _firestore;
  final LocalStorageServiceInterface? _localStorage;
  final SyncService? _syncService;
  final Future<void> Function() _deleteDeviceImages;
  final Future<String> Function(String marker) _saveCloudImageLocally;
  User? _user;
  UserModel? _userModel;
  bool _isLoading = false;
  bool _isAdmin = false;

  /// Creates a new AuthProvider with the provided services
  AuthProvider({
    required AuthServiceInterface authService,
    required FirebaseServiceInterface firestoreService,
    FirebaseFirestore? firestore,
    LocalStorageServiceInterface? localStorage,
    SyncService? syncService,
    Future<void> Function()? deleteDeviceImages,
    Future<String> Function(String marker)? saveCloudImageLocally,
  }) : _deleteDeviceImages = deleteDeviceImages ?? _deleteAllDeviceImages,
       _saveCloudImageLocally =
           saveCloudImageLocally ?? CloudImageService().saveLocally,
       _authService = authService,
       _syncService = syncService,
       _firestoreService = firestoreService,
       _localStorage = localStorage,
       _firestore = firestore ?? FirebaseFirestore.instance {
    _initializeUser();
  }

  // Getters
  User? get user => _user;
  bool get isAuthenticated => _user != null;
  bool get isAnonymous => _user?.isAnonymous ?? true;
  bool get isLoading => _isLoading;
  bool get isAdmin => _isAdmin;
  String get userId => _user?.uid ?? '';
  String get userEmail => _user?.email ?? '';
  User? get currentUser => _user;
  String? get displayName => _user?.displayName;
  UserModel? get userModel => _userModel;

  void _initializeUser() {
    _authService.authStateChanges.listen((User? user) async {
      _user = user;
      if (user != null) {
        try {
          // Fetch or create user model when user signs in
          final userDoc =
              await _firestore.collection('users').doc(user.uid).get();

          if (userDoc.exists) {
            _userModel = UserModel.fromMap(userDoc.data()!);
          } else {
            // Create new user model and save it to Firestore
            _userModel = UserModel.fromFirebaseUser(user);
            await _firestore
                .collection('users')
                .doc(user.uid)
                .set(_userModel!.toMap());
          }
        } catch (e) {
          debugPrint('Error fetching user document: ${e.runtimeType}');
          // Fallback to creating user model from Firebase Auth
          _userModel = UserModel.fromFirebaseUser(user);
          try {
            // Identity fields only, merged: the read failed, so the stored
            // privacy consent is unknown and must not be overwritten.
            await _firestore
                .collection('users')
                .doc(user.uid)
                .set(_userModel!.identityMap(), SetOptions(merge: true));
          } catch (saveError) {
            debugPrint('Error saving user document: ${saveError.runtimeType}');
            // Continue with the user model even if save fails
          }
        }

        if (!user.isAnonymous) {
          await _checkAdminStatus();
        } else {
          _isAdmin = false;
        }
      } else {
        _isAdmin = false;
        _userModel = null;
      }
      notifyListeners();
    });
  }

  /// Linking an anonymous account to email (or signing in as the same user)
  /// keeps the same uid, so authStateChanges does not fire. Re-read the user.
  Future<void> _refreshUser() async {
    _user = _authService.currentUser;
    if (_user != null && !_user!.isAnonymous) {
      await _checkAdminStatus();
    } else {
      _isAdmin = false;
    }
  }

  Future<void> _checkAdminStatus() async {
    try {
      if (_user == null || _user!.isAnonymous) {
        _isAdmin = false;
        return;
      }

      final docRef =
          await _firestore.collection('admins').doc(_user!.uid).get();

      _isAdmin = docRef.exists;
      notifyListeners();
    } catch (e) {
      debugPrint('Error checking admin status: ${e.runtimeType}');
      _isAdmin = false;
    }
  }

  Future<void> signInWithEmailPassword(String email, String password) async {
    try {
      _isLoading = true;
      notifyListeners();

      // Try to sign in - Firebase will throw an error if user doesn't exist
      try {
        await _authService.signInWithEmailPassword(email, password);
        await _refreshUser();
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found') {
          throw FirebaseAuthException(
            code: 'user-not-found',
            message: 'No user found with this email address.',
          );
        }
        rethrow;
      }
    } on FirebaseAuthException catch (e) {
      debugPrint('Firebase Auth Error: ${e.code}');
      rethrow;
    } catch (e) {
      debugPrint('Error signing in with email and password: ${e.runtimeType}');
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signUpWithEmailPassword(String email, String password) async {
    try {
      _isLoading = true;
      notifyListeners();

      // Try to create user - Firebase will throw an error if email is already in use
      try {
        await _authService.signUpWithEmailPassword(email, password);
        await _refreshUser();
      } on FirebaseAuthException catch (e) {
        if (e.code == 'email-already-in-use') {
          throw FirebaseAuthException(
            code: 'email-already-in-use',
            message: 'An account already exists with this email address.',
          );
        }
        rethrow;
      }
    } on FirebaseAuthException catch (e) {
      debugPrint('Firebase Auth Error: ${e.code}');
      rethrow;
    } catch (e) {
      debugPrint('Error signing up with email and password: ${e.runtimeType}');
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signInAnonymously() async {
    try {
      _isLoading = true;
      notifyListeners();

      await _authService.signInAnonymously();
    } catch (e) {
      debugPrint('Error signing in anonymously: ${e.runtimeType}');
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Signs out without losing local data. Items the cloud has not received
  /// become new Device-only copies (the cloud keeps its last backed-up
  /// version; nothing remote is deleted), then the account's items leave the
  /// device. Returns how many such copies were made.
  Future<int> signOut() async {
    final storage = _localStorage;
    final copied = <String>[];
    try {
      _isLoading = true;
      notifyListeners();

      // Offline Firestore writes never acknowledge: never wait on them long.
      try {
        await _syncService?.syncNow().timeout(const Duration(seconds: 5));
      } catch (e) {
        debugPrint('Sync before sign-out skipped: ${e.runtimeType}');
      }

      if (storage != null) copied.addAll(await _keepPendingOnDevice(storage));

      await _authService.signOut();
      // Only once signed out: a failed sign-out must keep the user's pending
      // "remove from backup" request intact.
      if (storage != null) await _detachPendingSwitches(storage);
      await storage?.removeAccountItems();
      return copied.length;
    } catch (e) {
      debugPrint('Error signing out: ${e.runtimeType}');
      // Still signed in: drop the extra copies so nothing shows twice.
      for (final id in copied) {
        try {
          await storage?.modifyItem(id, (_) => null);
        } catch (_) {}
      }
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Copies unsynced account items to Device-only items. Returns the new ids.
  Future<List<String>> _keepPendingOnDevice(
    LocalStorageServiceInterface storage,
  ) async {
    final ids = <String>[];
    for (final item in await storage.getAllItemsIncludingDeleted()) {
      if (!item.localOnly && !item.isDeleted && !item.isSyncedWithFirebase) {
        final latest = await storage.getBucketListItem(item.id) ?? item;
        final copy = latest.copyWith(
          id: const Uuid().v4(),
          userId: 'local',
          localOnly: true,
          shareable: false,
          hasRemoteCopy: false,
          removeFromBackup: false,
          isSyncedWithFirebase: false,
          lastModified: DateTime.now().toUtc(),
        );
        await storage.addBucketListItem(copy);
        ids.add(copy.id);
      }
    }
    return ids;
  }

  /// Device-only switches whose cloud delete has not happened: the cloud copy
  /// stays (sign-out never deletes remote data); the item becomes plain
  /// Device-only.
  Future<void> _detachPendingSwitches(
    LocalStorageServiceInterface storage,
  ) async {
    for (final item in await storage.getAllItemsIncludingDeleted()) {
      if (!item.localOnly || !item.removeFromBackup) continue;
      await storage.modifyItem(
        item.id,
        (c) =>
            c.localOnly && c.removeFromBackup
                ? c.copyWith(
                  userId: 'local',
                  removeFromBackup: false,
                  hasRemoteCopy: false,
                )
                : c,
      );
    }
  }

  Future<void> updateDisplayName(String name) async {
    try {
      _isLoading = true;
      notifyListeners();

      await _authService.updateProfile(displayName: name);

      // Update Firestore user document
      await _firestore.collection('users').doc(_user!.uid).update({
        'displayName': name,
        'lastUpdated': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error updating display name: ${e.runtimeType}');
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updatePrivacyConsent(PrivacyConsent newConsent) async {
    try {
      _isLoading = true;
      notifyListeners();

      if (_user == null || _user!.isAnonymous) {
        throw Exception('User must be signed in to update privacy preferences');
      }

      // Update or create Firestore user document with new consent using set with merge
      await _firestore.collection('users').doc(_user!.uid).set({
        'privacyConsent': newConsent.toMap(),
        'lastUpdated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Update local user model
      if (_userModel != null) {
        _userModel = _userModel!.copyWith(privacyConsent: newConsent);
      }
    } catch (e) {
      debugPrint('Error updating privacy consent: ${e.runtimeType}');
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  static Future<void> _deleteAllDeviceImages() async {
    await LocalImageService().deleteAllLocalImages();
    await CloudImageService().clearCache();
  }

  /// Deletes the signed-in email account and its cloud data. Dreams stay on
  /// this phone as private items of the new anonymous user, or are removed
  /// with their photos when [deleteLocal] is set. Throws
  /// [AccountDeletionException]; on failure no local item is removed.
  Future<void> deleteAccount({
    required String password,
    bool deleteLocal = false,
  }) async {
    final storage = _localStorage;
    if (storage == null) throw const AccountDeletionException('unknown');

    // Cloud photos become local files first; harmless if a later step fails.
    // Pointless when everything on the device is about to be deleted.
    try {
      if (!deleteLocal) {
        final cloud = [
          for (final i in await storage.getBucketListItems())
            if (CloudImageService.isCloudImage(i.image)) i,
        ];
        final local = await localizeCloudImages(cloud, _saveCloudImageLocally);
        // Per item and image only: a full overwrite would drop tombstones.
        for (var i = 0; i < cloud.length; i++) {
          final marker = cloud[i].image;
          if (local[i].image == marker) continue; // photo already gone
          await storage.modifyItem(
            cloud[i].id,
            (c) => c.image == marker ? c.copyWith(image: local[i].image) : c,
          );
        }
      }
    } catch (e) {
      debugPrint('Error saving cloud photos locally: ${e.runtimeType}');
      throw AccountDeletionException(
        e is FirebaseException ? 'network' : 'unknown',
      );
    }

    final oldUid = _authService.currentUser?.uid;
    try {
      await _authService.deleteAccount(password: password);
    } finally {
      // Once the account is gone, never leave items shared under its uid,
      // even if the anonymous sign-in afterwards failed.
      final current = _authService.currentUser;
      if (current?.uid != oldUid) {
        if (deleteLocal) {
          await _deleteDeviceData(storage);
        } else {
          await storage.detachAllItems();
        }
        await _refreshUser();
        notifyListeners();
      }
    }
  }

  /// The user chose to wipe the device; the account is already gone, so
  /// nothing here may throw past the caller as a failed deletion.
  Future<void> _deleteDeviceData(LocalStorageServiceInterface storage) async {
    try {
      await storage.clearBucketList();
    } catch (e) {
      debugPrint('Error clearing local dreams: ${e.runtimeType}');
      await storage.detachAllItems(); // never leave items under the dead uid
    }
    try {
      await _deleteDeviceImages();
    } catch (e) {
      debugPrint('Error deleting local photos: ${e.runtimeType}');
    }
  }

  bool canShareWithThirdParties() {
    return _userModel?.privacyConsent.thirdPartyShareConsent ?? false;
  }

  bool canCollectAnalytics() {
    return _userModel?.privacyConsent.analyticsConsent ?? false;
  }

  bool canPerformAdminOperation() {
    return _isAdmin && !isAnonymous;
  }

  Future<void> deleteItem(String itemId) async {
    try {
      await _firestoreService.deleteBucketListItem(itemId);
      notifyListeners();
    } catch (error) {
      throw error;
    }
  }
}
