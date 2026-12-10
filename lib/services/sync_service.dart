import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/bucket_list_item.dart';
import 'cloud_image_service.dart';
import 'interfaces/firebase_service_interface.dart';
import 'interfaces/local_storage_service_interface.dart';
import 'local_image_service.dart';
import 'sync/reconcile.dart';

/// Local-first, one-way per-item backup (docs/adr/0001-one-way-per-item-backup.md).
///
/// Every change is saved on the device first; uploads run in the background
/// and a failed one only leaves the item `isSyncedWithFirebase: false` for the
/// next [syncNow]. Nothing here deletes a local item because a remote call
/// failed.
///
/// Used by: BucketListViewModel, ProfileScreen
class SyncService {
  final FirebaseServiceInterface _firebase;
  final LocalStorageServiceInterface _local;
  SharedPreferences? _prefs;
  final _subs = <StreamSubscription<Object?>>[];
  Future<void>? _running;
  bool _runAgain = false;
  bool _migrated = false;
  bool _disposed = false;
  DateTime _lastStamp = DateTime.fromMicrosecondsSinceEpoch(0, isUtc: true);

  /// Completes once migration has run and the listeners are attached.
  late final Future<void> ready;

  /// When the signed-in account last finished a backup run (every upload
  /// and removal done); null for none, or without an account. Kept on this
  /// device only.
  final lastBackupAt = ValueNotifier<DateTime?>(null);

  SyncService({
    required FirebaseServiceInterface firebaseService,
    required LocalStorageServiceInterface localStorageService,
    Stream<bool>? onlineChanges,
  }) : _firebase = firebaseService,
       _local = localStorageService {
    ready = _init(onlineChanges ?? _connectivityOnline());
  }

  static Stream<bool> _connectivityOnline() => Connectivity()
      .onConnectivityChanged
      .map((results) => results.any((r) => r != ConnectivityResult.none));

  Future<void> _init(Stream<bool> onlineChanges) async {
    try {
      _prefs = await SharedPreferences.getInstance();
      // The first event is the persisted sign-in, restored from disk.
      final user = await _firebase.authStateChanges.first.timeout(
        const Duration(seconds: 10),
        onTimeout: () => _firebase.currentUser,
      );
      await _migrate(user);
      unawaited(_removeAnonymousShares());
    } catch (e) {
      debugPrint('Sync start-up failed: ${e.runtimeType}');
    }
    // FirebaseAuth emits the current user on listen, so this also runs the
    // start-up restore and sync.
    _subs.add(_firebase.authStateChanges.listen(_onAuthChanged));
    _subs.add(
      onlineChanges.distinct().where((online) => online).listen((_) {
        unawaited(syncNow());
      }),
    );
  }

  /// Nothing uploads until this succeeds; a failure is retried by [syncNow].
  Future<void> _migrate(User? user) async {
    try {
      // Read before migrating: migration makes them Device-only and unshared.
      final anonShared =
          user != null && user.isAnonymous
              ? [
                for (final i in await _local.getAllItemsIncludingDeleted())
                  if (i.userId == user.uid && i.shareable && !i.localOnly) i.id,
              ]
              : const <String>[];
      final migrated = await _local.migrateIfNeeded(
        currentUid: user?.uid,
        currentIsAnonymous: user?.isAnonymous ?? true,
      );
      if (migrated && anonShared.isNotEmpty) {
        await _prefs!.setStringList(_anonCleanupKey(user!.uid), anonShared);
      }
      if (migrated && user != null && !user.isAnonymous) {
        final items = await _local.getBucketListItems();
        if (items.any(
          (i) => i.userId == user.uid && !i.localOnly && !i.shareable,
        )) {
          await _prefs!.setBool(_pendingKey(user.uid), true);
        }
      }
      _migrated = true;
    } catch (e) {
      debugPrint('Storage migration failed: ${e.runtimeType}');
    }
  }

  void dispose() {
    _disposed = true;
    for (final sub in _subs) {
      sub.cancel();
    }
    lastBackupAt.dispose();
  }

  static String _pendingKey(String uid) => 'backup_notice_pending_$uid';
  static String _lastBackupKey(String uid) => 'last_backup_at_$uid';

  void _showLastBackup() {
    if (_disposed) return; // a run can finish after dispose
    final uid = _account?.uid;
    final stored = uid == null ? null : _prefs?.getString(_lastBackupKey(uid));
    lastBackupAt.value = stored == null ? null : DateTime.tryParse(stored);
  }

  static String _anonCleanupKey(String uid) => 'anon_share_cleanup_$uid';

  /// Items 1.0.1+13 shared while the user was anonymous are Device-only now:
  /// their public cloud copies go. Best effort, retried every launch until
  /// done; local data is never touched.
  Future<void> _removeAnonymousShares() async {
    final uid = _firebase.currentUser?.uid;
    final prefs = _prefs;
    if (uid == null || prefs == null) return;
    final ids = prefs.getStringList(_anonCleanupKey(uid));
    if (ids == null) return;
    try {
      await _firebase.removeSharedCopies(ids);
      await prefs.remove(_anonCleanupKey(uid));
    } catch (e) {
      debugPrint('Removing old shared copies failed: ${e.runtimeType}');
    }
  }

  static String _shownKey(String uid) => 'backup_notice_shown_$uid';

  User? get _account {
    final user = _firebase.currentUser;
    return user == null || user.isAnonymous ? null : user;
  }

  /// The one-time backup notice is waiting for the user's choice.
  bool get backupNoticePending {
    final user = _account;
    final prefs = _prefs;
    if (user == null || prefs == null) return false;
    return prefs.getBool(_pendingKey(user.uid)) == true &&
        prefs.getBool(_shownKey(user.uid)) != true;
  }

  /// Signed in to a real account, and nothing private uploads before the
  /// backup notice is answered.
  bool get canBackup =>
      _migrated && _prefs != null && _account != null && !backupNoticePending;

  /// Strictly increasing UTC time, so an edit never shares a stamp with the
  /// version being uploaded.
  DateTime _now() {
    var now = DateTime.now().toUtc();
    if (!now.isAfter(_lastStamp)) {
      now = _lastStamp.add(const Duration(microseconds: 1));
    }
    return _lastStamp = now;
  }

  BucketListItem _deviceOnly(BucketListItem item) => item.copyWith(
    localOnly: true,
    userId: 'local',
    shareable: false,
    hasRemoteCopy: false,
    removeFromBackup: false,
    isSyncedWithFirebase: false,
    lastModified: _now(),
  );

  /// Device items, tombstones excluded, exactly as stored.
  Stream<List<BucketListItem>> getBucketListStream() =>
      _local.getBucketListStream();

  Future<void> addBucketListItem(BucketListItem item) async {
    await ready;
    final account = _account;
    final saved =
        account == null || item.localOnly
            ? _deviceOnly(item)
            : item.copyWith(
              userId: account.uid,
              localOnly: false,
              hasRemoteCopy: false,
              removeFromBackup: false,
              isSyncedWithFirebase: false,
              lastModified: _now(),
            );
    await _local.addBucketListItem(saved);
    _afterLocalWrite(saved);
  }

  /// Saves [item]'s content; ownership and backup flags stay as stored
  /// ([setDeviceOnly] is the only way to change them).
  Future<void> updateBucketListItem(BucketListItem item) async {
    await ready;
    final noAccount = _account == null;
    final saved = await _local.modifyItem(item.id, (current) {
      if (current.isDeleted) return current;
      if (noAccount && !current.localOnly) return _deviceOnly(item);
      return item.copyWith(
        userId: current.userId,
        localOnly: current.localOnly,
        shareable: current.localOnly ? false : null,
        hasRemoteCopy: current.hasRemoteCopy,
        removeFromBackup: current.removeFromBackup,
        isDeleted: false,
        isSyncedWithFirebase: false,
        lastModified: _now(),
      );
    });
    if (saved == null) throw StateError('Item ${item.id} not found');
    if (!saved.isDeleted) _afterLocalWrite(saved);
  }

  /// Items with a cloud copy become tombstones that the backup hides
  /// remotely; everything else is removed from the device.
  Future<void> deleteBucketListItem(String id) async {
    await ready;
    final saved = await _local.modifyItem(id, (current) {
      if (current.isDeleted) return current;
      // Unmigrated data has no reliable hasRemoteCopy: tombstone to be safe
      // (a tombstone without a cloud doc is purged on the next sync).
      final remoteCopy =
          _migrated
              ? current.hasRemoteCopy &&
                  (!current.localOnly || current.removeFromBackup)
              : !current.localOnly;
      if (!remoteCopy) return null;
      return current.copyWith(
        isDeleted: true,
        shareable: false,
        isSyncedWithFirebase: false,
        lastModified: _now(),
      );
    });
    if (saved != null && saved.isDeleted) _afterLocalWrite(saved);
  }

  /// Switches an item between backed up and Device-only. Going Device-only
  /// asks the next sync to delete its cloud copy and image; switching back
  /// before that happens cancels the request.
  /// Returns the item as stored afterwards (its image may now be local).
  Future<BucketListItem> setDeviceOnly(
    BucketListItem item,
    bool deviceOnly,
  ) async {
    await ready;
    if (!_migrated) throw StateError('Storage is not ready yet');
    final current = await _local.getBucketListItem(item.id);
    if (current == null) throw StateError('Item ${item.id} not found');
    final BucketListItem? saved;
    if (deviceOnly) {
      if (current.localOnly) return current;
      final marker = current.image;
      // The cloud image goes with the cloud copy: keep it on the device
      // first, or abort (rethrow) so nothing is lost.
      final localImage =
          CloudImageService.isCloudImage(marker)
              ? await CloudImageService().saveLocally(marker!)
              : null;
      saved = await _local.modifyItem(item.id, (c) {
        if (c.isDeleted || c.localOnly) return c;
        final image =
            localImage != null && c.image == marker ? localImage : c.image;
        if (!c.hasRemoteCopy) return _deviceOnly(c).copyWith(image: image);
        // Keeps the account uid until the remote copy is gone: reconcile
        // only handles the account's own items.
        return c.copyWith(
          localOnly: true,
          shareable: false,
          removeFromBackup: true,
          isSyncedWithFirebase: false,
          image: image,
          lastModified: _now(),
        );
      });
    } else {
      final account = _account;
      if (account == null) throw StateError('Sign in to back up dreams');
      if (!current.localOnly) return current;
      saved = await _local.modifyItem(
        item.id,
        (c) =>
            c.isDeleted || !c.localOnly
                ? c
                : c.copyWith(
                  localOnly: false,
                  removeFromBackup: false,
                  // Sharing is only ever the user's explicit choice.
                  shareable: false,
                  userId: account.uid,
                  isSyncedWithFirebase: false,
                  lastModified: _now(),
                ),
      );
    }
    if (saved != null) _afterLocalWrite(saved);
    return saved ?? current;
  }

  /// Starts a backup run without making the caller wait for the network.
  /// Uploads always go through [syncNow] so they respect remote tombstones.
  void _afterLocalWrite(BucketListItem item) {
    if (canBackup && (item.removeFromBackup || !item.localOnly)) {
      unawaited(syncNow());
    }
  }

  /// Uploads the item as stored now, not a snapshot. hasRemoteCopy is set
  /// before the upload is issued: Firestore may queue it and land it later.
  /// True when the item is backed up (or needs no upload).
  Future<bool> _push(String id, String uid) async {
    bool needsPush(BucketListItem c) =>
        !c.localOnly && !c.isSyncedWithFirebase && c.userId == uid;
    final item = await _local.modifyItem(
      id,
      (c) =>
          needsPush(c) && !c.hasRemoteCopy
              ? c.copyWith(hasRemoteCopy: true)
              : c,
    );
    if (item == null || !needsPush(item)) return true;
    if (!await _attempt(() => _firebase.upsertBucketListItem(item))) {
      return false;
    }
    await _markSynced(item);
    return true;
  }

  /// Marks [pushed] synced only if the user has not edited it since.
  Future<void> _markSynced(BucketListItem pushed) => _local.modifyItem(
    pushed.id,
    (c) =>
        c.lastModified == pushed.lastModified
            ? c.copyWith(isSyncedWithFirebase: true, hasRemoteCopy: true)
            : c,
  );

  Future<bool> _attempt(Future<void> Function() op) async {
    try {
      await op();
      return true;
    } catch (e) {
      debugPrint('Backup step failed: ${e.runtimeType}');
      return false;
    }
  }

  /// Uploads pending changes and applies the reconcile plan. Never throws;
  /// one run at a time, and a request during a run queues one more run.
  Future<void> syncNow() {
    final running = _running;
    if (running != null) {
      _runAgain = true;
      return running;
    }
    return _running = _syncLoop().whenComplete(() => _running = null);
  }

  Future<void> _syncLoop() async {
    await ready;
    do {
      _runAgain = false;
      try {
        await _syncOnce();
      } catch (e) {
        debugPrint('Sync failed: ${e.runtimeType}');
      }
    } while (_runAgain);
  }

  Future<void> _syncOnce() async {
    if (!_migrated) await _migrate(_firebase.currentUser);
    final account = _account;
    if (account == null || !canBackup) return;
    final List<BucketListItem> remote;
    try {
      remote = await _firebase.fetchAccountItems();
    } catch (e) {
      debugPrint('Backup fetch failed: ${e.runtimeType}');
      return;
    }
    // Never reconcile against another account's (or a signed-out) fetch.
    if (_account?.uid != account.uid) return;

    final local = await _local.getAllItemsIncludingDeleted();
    final byId = {for (final item in local) item.id: item};
    final plan = reconcile(
      local: local,
      remote: remote,
      accountUid: account.uid,
      now: DateTime.now().toUtc(),
    );

    // Remote steps first; each one that fails is retried on the next run.
    final removedRemotely = <String>[];
    var finished = true;
    for (final id in plan.deleteRemote) {
      if (await _attempt(() => _firebase.deleteBucketListItem(id))) {
        removedRemotely.add(id);
      } else {
        finished = false;
      }
    }
    for (final id in [...plan.tombstoneRemote, ...plan.push.map((i) => i.id)]) {
      if (!await _push(id, account.uid)) finished = false;
    }

    for (final id in removedRemotely) {
      await _local.modifyItem(id, (c) {
        if (!c.removeFromBackup) return c;
        if (c.isDeleted) return null;
        return c.copyWith(
          removeFromBackup: false,
          hasRemoteCopy: false,
          userId: 'local',
          lastModified: _now(),
        );
      });
    }
    for (final id in plan.purgeLocally) {
      final planned = byId[id]!.lastModified;
      // An edit made during this run is kept.
      await _local.modifyItem(id, (c) => c.lastModified == planned ? null : c);
    }
    for (final id in plan.keepAsDeviceOnly) {
      await _local.modifyItem(id, (c) => c.localOnly ? c : _deviceOnly(c));
    }
    await _attempt(_firebase.publishSharedItems);
    if (finished && _account?.uid == account.uid) {
      await _prefs?.setString(
        _lastBackupKey(account.uid),
        DateTime.now().toUtc().toIso8601String(),
      );
      _showLastBackup();
    }
  }

  void _onAuthChanged(User? user) {
    _showLastBackup();
    if (user == null || user.isAnonymous) return;
    unawaited(_restoreThenSync());
  }

  Future<void> _restoreThenSync() async {
    try {
      await _restore(manual: false);
    } catch (e) {
      debugPrint('Automatic restore failed: ${e.runtimeType}');
    }
    await syncNow();
  }

  /// Copies backed-up items the device lacks; never overwrites. Returns the
  /// number added. Throws if the backup cannot be read.
  Future<int> restoreFromBackup() => _restore(manual: true);

  Future<int> _restore({required bool manual}) async {
    final account = _account;
    if (account == null) return 0;
    if (!_migrated) throw StateError('Storage is not ready yet');
    final remote = await _firebase.fetchAccountItems();
    if (_account?.uid != account.uid) return 0;
    final local = await _local.getAllItemsIncludingDeleted();
    var added = 0;
    for (final item in restorePlan(
      local: local,
      remote: remote,
      accountUid: account.uid,
      manual: manual,
    )) {
      try {
        await _local.addBucketListItem(
          item.copyWith(
            localOnly: false,
            hasRemoteCopy: true,
            removeFromBackup: false,
            isSyncedWithFirebase: true,
          ),
        );
        added++;
      } catch (e) {
        debugPrint('Restore skipped an item: ${e.runtimeType}');
      }
    }
    return added;
  }

  /// Answers the one-time backup notice. With [keepPrivateOnDevice], every
  /// unshared account item becomes Device-only before anything uploads.
  Future<void> acknowledgeBackupNotice({
    required bool keepPrivateOnDevice,
  }) async {
    final account = _account;
    final prefs = _prefs;
    if (account == null || prefs == null) return;
    if (keepPrivateOnDevice) {
      for (final item in await _local.getBucketListItems()) {
        if (item.userId == account.uid && !item.localOnly && !item.shareable) {
          await setDeviceOnly(item, true);
        }
      }
    }
    await prefs.setBool(_shownKey(account.uid), true);
    // Firestore writes do not acknowledge offline: never make the UI wait.
    unawaited(syncNow());
  }

  /// The photo backup consent changed: queue every backed-up item with a local
  /// photo so the next sync uploads it, or removes it from the cloud.
  /// Returns at once; never awaits the network.
  Future<void> photoBackupChanged() async {
    await ready;
    final account = _account;
    if (account == null) return;
    for (final item in await _local.getBucketListItems()) {
      if (item.userId != account.uid ||
          item.localOnly ||
          !LocalImageService().isLocalPath(item.image)) {
        continue;
      }
      await _local.modifyItem(
        item.id,
        (c) =>
            c.isDeleted || c.localOnly || c.isSyncedWithFirebase == false
                ? c
                : c.copyWith(isSyncedWithFirebase: false),
      );
    }
    unawaited(syncNow());
  }

  /// Backed-up items with changes the cloud has not received yet.
  Future<int> unsyncedAccountItemCount() async =>
      (await _local.getBucketListItems())
          .where((i) => !i.localOnly && !i.isSyncedWithFirebase)
          .length;

  /// Removes the account's backed-up items from the device (sign-out).
  Future<void> clearAccountData() => _local.removeAccountItems();
}
