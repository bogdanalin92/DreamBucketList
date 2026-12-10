import 'dart:async';
import 'dart:convert';

import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/services/interfaces/firebase_service_interface.dart';
import 'package:bucketlist/services/local_storage_service.dart';
import 'package:bucketlist/services/sync_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User implements User {
  _User(this.uid, {this.isAnonymous = false});
  @override
  final String uid;
  @override
  final bool isAnonymous;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records calls; `remote` mirrors what Firestore would hold.
class FakeFirebase implements FirebaseServiceInterface {
  FakeFirebase(this.user);

  User? user;
  bool offline = false;
  bool failUpserts = false;
  bool holdUpserts = false;
  Completer<void>? fetchGate;
  Completer<void>? authGate;
  final heldUpserts = <Completer<void>>[];
  final upserts = <BucketListItem>[];
  final deletes = <String>[];
  final remote = <String, BucketListItem>{};
  final _auth = StreamController<User?>.broadcast();

  void signIn(User? u) {
    user = u;
    _auth.add(u);
  }

  @override
  User? get currentUser => user;
  @override
  bool get isAuthenticated => user != null;
  @override
  Stream<User?> get authStateChanges => Stream.multi((c) async {
    await authGate?.future; // models slow restoration of the persisted user
    c.add(user); // FirebaseAuth emits the current user on listen.
    final sub = _auth.stream.listen(c.add);
    c.onCancel = sub.cancel;
  });

  @override
  Future<void> upsertBucketListItem(BucketListItem item) async {
    upserts.add(item);
    if (holdUpserts) {
      final c = Completer<void>();
      heldUpserts.add(c);
      await c.future;
    }
    if (offline || failUpserts) throw Exception('offline');
    remote[item.id] = BucketListItem(
      userId: item.userId,
      id: item.id,
      item: item.item,
      shareable: item.isDeleted ? false : item.shareable,
      isDeleted: item.isDeleted,
      lastModified: item.lastModified,
      isSyncedWithFirebase: true,
    );
  }

  @override
  Future<List<BucketListItem>> fetchAccountItems() async {
    await fetchGate?.future;
    if (offline) throw Exception('offline');
    return remote.values.toList();
  }

  @override
  Future<void> deleteBucketListItem(String id) async {
    if (offline) throw Exception('offline');
    deletes.add(id);
    remote.remove(id);
  }

  @override
  Future<void> publishSharedItems() async {}

  int removeSharedFailures = 0;
  final removedShared = <List<String>>[];
  @override
  Future<void> removeSharedCopies(List<String> ids) async {
    removedShared.add(ids);
    if (removeSharedFailures-- > 0) throw Exception('offline');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FlakyStorage extends LocalStorageService {
  FlakyStorage(super.prefs, this.migrationFailures);
  int migrationFailures;

  @override
  Future<bool> migrateIfNeeded({
    required String? currentUid,
    required bool currentIsAnonymous,
  }) async {
    if (migrationFailures-- > 0) throw Exception('disk');
    return super.migrateIfNeeded(
      currentUid: currentUid,
      currentIsAnonymous: currentIsAnonymous,
    );
  }
}

const acc = 'acc-uid';
final _old = DateTime.now().toUtc().subtract(const Duration(days: 60));

BucketListItem dream(
  String id, {
  String userId = acc,
  bool synced = true,
  bool hasRemoteCopy = true,
  bool shareable = false,
  DateTime? lastModified,
}) => BucketListItem(
  userId: userId,
  id: id,
  item: 'dream $id',
  shareable: shareable,
  isSyncedWithFirebase: synced,
  hasRemoteCopy: hasRemoteCopy,
  lastModified: lastModified ?? _old,
);

Future<void> settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

late FakeFirebase fb;
late FlakyStorage storage;
late SyncService sync;
late StreamController<bool> online;

/// [v1] seeds pre-migration storage (no schema version).
Future<void> start(
  User? user, {
  List<BucketListItem> local = const [],
  List<BucketListItem> remote = const [],
  bool v1 = false,
  int migrationFailures = 0,
  Completer<void>? authGate,
  bool awaitReady = true,
}) async {
  SharedPreferences.setMockInitialValues({
    'bucket_list_items': jsonEncode([for (final i in local) i.toJson()]),
    if (!v1) 'storage_schema_version': 2,
  });
  storage = FlakyStorage(
    await SharedPreferences.getInstance(),
    migrationFailures,
  );
  await storage.initialize();
  fb = FakeFirebase(user)..authGate = authGate;
  for (final r in remote) {
    fb.remote[r.id] = r;
  }
  online = StreamController<bool>.broadcast();
  sync = SyncService(
    firebaseService: fb,
    localStorageService: storage,
    onlineChanges: online.stream,
  );
  if (!awaitReady) return;
  await sync.ready;
  await settle();
}

Future<BucketListItem?> stored(String id) async {
  for (final i in await storage.getAllItemsIncludingDeleted()) {
    if (i.id == id) return i;
  }
  return null;
}

void main() {
  tearDown(() => sync.dispose());

  test(
    'photo consent change re-pushes only items with a local photo',
    () async {
      await start(
        _User(acc),
        local: [
          dream('a').copyWith(image: '/data/images/p.jpg'),
          dream('b'),
          dream('c').copyWith(image: '/data/images/q.jpg', localOnly: true),
        ],
        remote: [dream('a'), dream('b')],
      );
      expect(fb.upserts, isEmpty);
      await sync.photoBackupChanged();
      await settle();
      expect(fb.upserts.map((i) => i.id), ['a']);
    },
  );

  test('a finished backup run records when it happened', () async {
    await start(_User(acc), local: [dream('a', synced: false)]);
    final before = DateTime.now().toUtc();
    await sync.syncNow();
    await settle();
    final at = sync.lastBackupAt.value;
    expect(at, isNotNull);
    expect(at!.isBefore(before), isFalse);
  });

  test('a run with a failed upload is not a finished backup', () async {
    await start(_User(acc)); // the start-up run finishes: nothing to upload
    final first = sync.lastBackupAt.value;
    expect(first, isNotNull);
    fb.offline = true;
    await sync.addBucketListItem(dream('a', synced: false));
    await sync.syncNow();
    await settle();
    expect(sync.lastBackupAt.value, first);
    // Fetch works, the upload fails: still not a finished backup.
    fb.offline = false;
    fb.failUpserts = true;
    await sync.syncNow();
    await settle();
    expect(sync.lastBackupAt.value, first);
  });

  test('the last backup time belongs to the signed-in account', () async {
    await start(_User(acc));
    await sync.syncNow();
    await settle();
    expect(sync.lastBackupAt.value, isNotNull);
    fb.offline = true; // the other account never finishes a backup
    fb.signIn(_User('other-uid'));
    await settle();
    expect(sync.lastBackupAt.value, isNull);
    fb.offline = false;
    fb.signIn(_User(acc));
    await settle();
    expect(sync.lastBackupAt.value, isNotNull);
    fb.signIn(null);
    await settle();
    expect(sync.lastBackupAt.value, isNull);
  });

  test('add while offline saves locally immediately', () async {
    await start(_User(acc));
    fb.holdUpserts = true; // upload never completes
    await sync.addBucketListItem(dream('a', synced: false));
    await settle();
    final a = (await stored('a'))!;
    expect(a.isSyncedWithFirebase, isFalse);
    expect(a.localOnly, isFalse);
    expect(a.userId, acc);
    expect(fb.upserts.map((i) => i.id), ['a']);
  });

  test("anonymous user's item is localOnly and never pushed", () async {
    await start(_User('anon', isAnonymous: true));
    await sync.addBucketListItem(dream('a', userId: 'anon', shareable: true));
    await sync.syncNow();
    await settle();
    final a = (await stored('a'))!;
    expect(a.localOnly, isTrue);
    expect(a.userId, 'local');
    expect(a.shareable, isFalse);
    expect(fb.upserts, isEmpty);
  });

  for (final signedIn in ['anon', 'other-uid']) {
    test(
      'item created anonymously stays local-only after account link or sign-in until the user backs it up, and setDeviceOnly(false) rewrites userId and pushes ($signedIn)',
      () async {
        await start(_User('anon', isAnonymous: true));
        await sync.addBucketListItem(dream('a', userId: 'anon'));
        fb.signIn(_User(signedIn)); // same-uid link or different-uid sign-in
        await settle();
        await sync.syncNow();
        expect(fb.upserts, isEmpty);
        expect((await stored('a'))!.localOnly, isTrue);

        await sync.setDeviceOnly((await stored('a'))!, false);
        await settle();
        final a = (await stored('a'))!;
        expect(a.localOnly, isFalse);
        expect(a.userId, signedIn);
        expect(fb.upserts.single.userId, signedIn);
        expect(a.isSyncedWithFirebase, isTrue);
        expect(a.hasRemoteCopy, isTrue);
      },
    );
  }

  test('switching to device-only deletes remote doc and image', () async {
    await start(
      _User(acc),
      local: [dream('a', shareable: true)],
      remote: [dream('a')],
    );
    await sync.setDeviceOnly((await stored('a'))!, true);
    await settle();
    expect(fb.deletes, ['a']); // deleteBucketListItem removes doc + image
    final a = (await stored('a'))!;
    expect(a.localOnly, isTrue);
    expect(a.userId, 'local');
    expect(a.shareable, isFalse);
    expect(a.hasRemoteCopy, isFalse);
    expect(a.removeFromBackup, isFalse);
  });

  test(
    'offline switch to device-only followed by local delete still removes the remote copy on reconnect',
    () async {
      await start(_User(acc), local: [dream('a')], remote: [dream('a')]);
      fb.offline = true;
      await sync.setDeviceOnly((await stored('a'))!, true);
      await sync.deleteBucketListItem('a');
      await settle();
      expect(await storage.getBucketListItems(), isEmpty);
      expect(fb.deletes, isEmpty);

      fb.offline = false;
      online.add(false);
      online.add(true);
      await settle();
      expect(fb.deletes, ['a']);
      expect(fb.remote, isEmpty);
      expect(await stored('a'), isNull);
    },
  );

  test(
    'offline edit of backed-up item then delete still tombstones remote',
    () async {
      await start(_User(acc), local: [dream('a')], remote: [dream('a')]);
      fb.offline = true;
      await sync.updateBucketListItem(dream('a').copyWith(item: 'edited'));
      await sync.deleteBucketListItem('a');
      await settle();
      final t = (await stored('a'))!;
      expect(t.isDeleted, isTrue);
      expect(t.isSyncedWithFirebase, isFalse);

      fb.offline = false;
      await sync.syncNow();
      expect(fb.remote['a']!.isDeleted, isTrue);
      expect(fb.deletes, isEmpty);
    },
  );

  test(
    'restore runs at sign-in on a device with only device-only items',
    () async {
      await start(_User('anon', isAnonymous: true));
      await sync.addBucketListItem(dream('mine', userId: 'anon'));
      fb.remote['r1'] = dream('r1');
      fb.signIn(_User(acc));
      await settle();
      final r1 = (await stored('r1'))!;
      expect(r1.localOnly, isFalse);
      expect(r1.hasRemoteCopy, isTrue);
      expect(r1.isSyncedWithFirebase, isTrue);
      expect((await stored('mine'))!.localOnly, isTrue);
      expect(fb.upserts, isEmpty);
    },
  );

  test(
    'delete of synced item leaves tombstone with shareable=false until remote tombstone succeeds',
    () async {
      await start(
        _User(acc),
        local: [dream('a', shareable: true)],
        remote: [dream('a', shareable: true)],
      );
      fb.offline = true;
      await sync.deleteBucketListItem('a');
      await sync.syncNow();
      await settle();
      var t = (await stored('a'))!;
      expect(t.isDeleted, isTrue);
      expect(t.shareable, isFalse);
      expect(t.isSyncedWithFirebase, isFalse);
      expect(fb.remote['a']!.isDeleted, isFalse);

      fb.offline = false;
      await sync.syncNow();
      expect(fb.remote['a']!.isDeleted, isTrue);
      expect(fb.remote['a']!.shareable, isFalse);
      t = (await stored('a'))!;
      expect(t.isDeleted, isTrue); // purged on a later run
      await sync.syncNow();
      expect(await stored('a'), isNull);
    },
  );

  test(
    'first reconcile after migration does not duplicate already-remote items',
    () async {
      await start(
        _User(acc),
        local: [dream('a', shareable: true, hasRemoteCopy: false)],
        remote: [dream('a', shareable: true)],
        v1: true,
      );
      await sync.syncNow();
      expect(fb.upserts, isEmpty);
      final all = await storage.getAllItemsIncludingDeleted();
      expect(all.map((i) => i.id), ['a']);
      expect(all.single.hasRemoteCopy, isTrue);
      expect(sync.backupNoticePending, isFalse);
    },
  );

  test('nothing is pushed before backup notice is acknowledged', () async {
    await start(
      _User(acc),
      local: [dream('p', synced: false, hasRemoteCopy: false)],
      v1: true,
    );
    expect(sync.backupNoticePending, isTrue);
    expect(sync.canBackup, isFalse);
    await sync.syncNow();
    await sync.addBucketListItem(dream('new', synced: false));
    await settle();
    expect(fb.upserts, isEmpty);

    await sync.acknowledgeBackupNotice(keepPrivateOnDevice: false);
    await settle();
    expect(sync.canBackup, isTrue);
    expect(fb.upserts.map((i) => i.id).toSet(), {'p', 'new'});
  });

  test('notice keep-private option marks unshared items device-only', () async {
    await start(
      _User(acc),
      local: [
        dream('private', synced: false, hasRemoteCopy: false),
        dream('shared', synced: false, hasRemoteCopy: false, shareable: true),
      ],
      v1: true,
    );
    expect(sync.backupNoticePending, isTrue);
    await sync.acknowledgeBackupNotice(keepPrivateOnDevice: true);
    await settle();
    expect((await stored('private'))!.localOnly, isTrue);
    expect((await stored('shared'))!.localOnly, isFalse);
    expect(sync.backupNoticePending, isFalse);
    expect(fb.upserts.map((i) => i.id), ['shared']);
  });

  test('acknowledging the notice does not wait for the network', () async {
    await start(
      _User(acc),
      local: [dream('p', synced: false, hasRemoteCopy: false)],
      v1: true,
    );
    fb.fetchGate = Completer<void>(); // offline: the fetch never answers
    await sync
        .acknowledgeBackupNotice(keepPrivateOnDevice: false)
        .timeout(const Duration(seconds: 1));
    expect(sync.backupNoticePending, isFalse);
    fb.fetchGate!.complete();
    await settle();
  });

  test('a tombstone created now is not swept by the 30-day rule', () async {
    await start(
      _User(acc),
      local: [dream('a', lastModified: _old)],
      remote: [dream('a', lastModified: _old)],
    );
    await sync.deleteBucketListItem('a');
    await settle();
    await sync.syncNow();
    expect(fb.deletes, isEmpty);
    expect(fb.remote['a']!.isDeleted, isTrue);
  });

  test(
    'unsynced edit of a remotely deleted item is kept as device-only',
    () async {
      await start(
        _User(acc),
        local: [dream('a', synced: false)],
        remote: [
          BucketListItem(
            userId: acc,
            id: 'a',
            item: 'x',
            isDeleted: true,
            lastModified: DateTime.now().toUtc(),
          ),
        ],
      );
      await sync.syncNow();
      final a = (await stored('a'))!;
      expect(a.localOnly, isTrue);
      expect(a.userId, 'local');
      expect(a.shareable, isFalse);
      expect(a.hasRemoteCopy, isFalse);
      expect(a.isSyncedWithFirebase, isFalse);
      expect(a.isDeleted, isFalse);
      expect(a.lastModified!.isAfter(_old), isTrue);
      expect(fb.upserts, isEmpty);
    },
  );

  test('push during concurrent edit leaves item unsynced', () async {
    await start(_User(acc));
    fb.holdUpserts = true;
    await sync.addBucketListItem(dream('a', synced: false));
    await settle();
    await sync.updateBucketListItem(
      (await stored('a'))!.copyWith(item: 'edited'),
    );
    fb.heldUpserts.first.complete(); // first upload lands after the edit
    await settle();
    final a = (await stored('a'))!;
    expect(a.item, 'edited');
    expect(a.isSyncedWithFirebase, isFalse);
  });

  test(
    'mutations before start-up finishes wait for migration and the backup notice',
    () async {
      final gate = Completer<void>();
      await start(
        _User(acc),
        local: [
          dream('p', synced: false, hasRemoteCopy: false),
          dream('s', shareable: true, hasRemoteCopy: false),
        ],
        v1: true,
        authGate: gate,
        awaitReady: false,
      );
      final edit = sync.updateBucketListItem(
        dream('p', synced: false).copyWith(item: 'private edit'),
      );
      final delete = sync.deleteBucketListItem('s');
      gate.complete();
      await edit;
      await delete;
      await settle();
      expect(sync.backupNoticePending, isTrue);
      expect(fb.upserts, isEmpty);
      // Migration ran first, so the synced item is known to have a cloud copy.
      expect((await stored('s'))!.isDeleted, isTrue);
    },
  );

  test(
    'failed migration keeps local writes working, never pushes, and retries',
    () async {
      await start(_User(acc), v1: true, migrationFailures: 1000);
      expect(sync.canBackup, isFalse);
      // Shared, so the backup notice does not apply after the migration.
      await sync.addBucketListItem(dream('n', synced: false, shareable: true));
      await settle();
      expect((await stored('n')), isNotNull);
      expect(fb.upserts, isEmpty);

      storage.migrationFailures = 0;
      await sync.syncNow(); // retries the migration, then backs up
      await settle();
      expect(sync.canBackup, isTrue);
      expect(fb.upserts.map((i) => i.id), ['n']);
    },
  );

  test(
    'an edit never overwrites a remote tombstone from another device',
    () async {
      await start(_User(acc), local: [dream('a')]);
      fb.remote['a'] = BucketListItem(
        userId: acc,
        id: 'a',
        item: 'x',
        isDeleted: true,
        lastModified: DateTime.now().toUtc(),
      );
      await sync.updateBucketListItem(dream('a').copyWith(item: 'edited'));
      await settle();
      expect(fb.upserts, isEmpty);
      expect(fb.remote['a']!.isDeleted, isTrue);
      final a = (await stored('a'))!;
      expect(a.localOnly, isTrue);
      expect(a.item, 'edited');
    },
  );

  test(
    'a queued sync pushes the latest stored version, not a stale snapshot',
    () async {
      await start(_User(acc));
      fb.holdUpserts = true;
      await sync.addBucketListItem(dream('a', synced: false));
      await settle();
      await sync.updateBucketListItem(
        (await stored('a'))!.copyWith(item: 'v2'),
      );
      fb.heldUpserts.first.complete();
      await settle();
      fb.heldUpserts.last.complete();
      await settle();
      expect(fb.upserts.last.item, 'v2');
      expect(fb.remote['a']!.item, 'v2');
      final a = (await stored('a'))!;
      expect(a.isSyncedWithFirebase, isTrue);
    },
  );

  test(
    'delete while the first upload is still queued leaves a tombstone',
    () async {
      await start(_User(acc));
      fb.holdUpserts = true; // real Firestore queues set() until reconnect
      await sync.addBucketListItem(dream('a', synced: false));
      await settle();
      expect(fb.upserts.map((i) => i.id), ['a']);
      await sync.deleteBucketListItem('a');
      final t = (await stored('a'))!;
      expect(t.isDeleted, isTrue);
      expect(t.shareable, isFalse);
    },
  );

  test(
    'switching to device-only while the first upload is queued still removes it from backup',
    () async {
      await start(_User(acc));
      fb.holdUpserts = true;
      await sync.addBucketListItem(dream('a', synced: false));
      await settle();
      await sync.setDeviceOnly((await stored('a'))!, true);
      final a = (await stored('a'))!;
      expect(a.localOnly, isTrue);
      expect(a.removeFromBackup, isTrue);
      expect(a.userId, acc);

      fb.holdUpserts = false;
      for (final c in fb.heldUpserts) {
        c.complete();
      }
      await sync.syncNow();
      await settle();
      expect(fb.deletes, contains('a'));
      expect(fb.remote, isEmpty);
      expect((await stored('a'))!.userId, 'local');
    },
  );

  test(
    'items shared by an anonymous 1.0.1+13 user are removed from the cloud, retried next launch until done',
    () async {
      const anonUid = 'anon-uid';
      final anonUser = _User(anonUid, isAnonymous: true);
      Future<void> launch() async {
        storage = FlakyStorage(await SharedPreferences.getInstance(), 0);
        await storage.initialize();
        sync = SyncService(
          firebaseService: fb,
          localStorageService: storage,
          onlineChanges: online.stream,
        );
        await sync.ready;
        await settle();
      }

      SharedPreferences.setMockInitialValues({
        'bucket_list_items': jsonEncode([
          dream('s', userId: anonUid, shareable: true).toJson(),
          dream('p', userId: anonUid).toJson(),
        ]),
      });
      fb = FakeFirebase(anonUser)..removeSharedFailures = 1;
      online = StreamController<bool>.broadcast();
      await launch();
      expect(fb.removedShared, [
        ['s'],
      ]);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('anon_share_cleanup_$anonUid'), ['s']);
      // Local data is never touched.
      expect((await stored('s'))!.item, 'dream s');
      expect((await stored('p'))!.item, 'dream p');

      sync.dispose();
      await launch(); // next launch: already migrated, cleanup retried
      expect(fb.removedShared, hasLength(2));
      expect(prefs.getStringList('anon_share_cleanup_$anonUid'), isNull);

      sync.dispose();
      await launch();
      expect(fb.removedShared, hasLength(2));
    },
  );

  test('migrated Device-only items are no longer shared', () async {
    await start(
      _User('anon', isAnonymous: true),
      local: [dream('s', userId: 'anon', shareable: true)],
      v1: true,
    );
    final s = (await stored('s'))!;
    expect(s.localOnly, isTrue);
    expect(s.shareable, isFalse);
  });

  test('backing up a Device-only item never turns sharing on', () async {
    await start(_User(acc));
    await storage.addBucketListItem(
      dream(
        'x',
        userId: 'local',
        shareable: true,
        hasRemoteCopy: false,
      ).copyWith(localOnly: true),
    );
    final saved = await sync.setDeviceOnly((await stored('x'))!, false);
    expect(saved.localOnly, isFalse);
    expect(saved.shareable, isFalse);
  });
}
