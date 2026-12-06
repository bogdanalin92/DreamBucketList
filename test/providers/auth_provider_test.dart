// ignore_for_file: subtype_of_sealed_class
// Reason: the fakes below hand-implement sealed Firestore types (test-only) to
// make a profile read fail; fake_cloud_firestore cannot inject a failing get.

import 'dart:async';
import 'dart:io' show FileSystemException;

import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/providers/auth_provider.dart';
import 'package:bucketlist/providers/user_provider.dart';
import 'package:bucketlist/services/interfaces/auth_service_interface.dart';
import 'package:bucketlist/services/interfaces/firebase_service_interface.dart';
import 'package:bucketlist/services/local_storage_service.dart';
import 'package:bucketlist/services/sync_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User implements User {
  _User(this.uid, {this.isAnonymous = false});
  @override
  final String uid;
  @override
  final bool isAnonymous;
  @override
  String? get email => null;
  @override
  String? get displayName => null;
  @override
  String? get photoURL => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth implements AuthServiceInterface {
  _Auth(this.user);
  User? user;
  bool failSignOut = false;
  bool failDelete = false;
  final changes = StreamController<User?>.broadcast();
  @override
  User? get currentUser => user;
  @override
  Stream<User?> get authStateChanges => changes.stream;
  @override
  Future<void> signOut() async {
    if (failSignOut) throw Exception('boom');
    user = _User('anon', isAnonymous: true);
  }

  @override
  Future<void> deleteAccount({required String password}) async {
    if (failDelete) throw const AccountDeletionException('wrong-password');
    user = _User('anon', isAnonymous: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Fb implements FirebaseServiceInterface {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Stands in for SyncService; only the calls signOut makes.
class _Sync implements SyncService {
  _Sync(this.storage, {this.hang = false, this.fail = false});
  final LocalStorageService storage;
  final bool hang;
  final bool fail;
  @override
  Future<void> syncNow() {
    if (hang) return Completer<void>().future;
    if (fail) throw Exception('offline');
    return Future.value();
  }

  @override
  Future<void> clearAccountData() => storage.removeAccountItems();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Firestore whose reads fail and whose writes are recorded.
class _FailingFirestore implements FirebaseFirestore {
  final sets = <(Map<String, dynamic>, SetOptions?)>[];
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Col(this);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Col implements CollectionReference<Map<String, dynamic>> {
  _Col(this.fs);
  final _FailingFirestore fs;
  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) => _Doc(fs);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Doc implements DocumentReference<Map<String, dynamic>> {
  _Doc(this.fs);
  final _FailingFirestore fs;
  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      Future.error(FirebaseException(plugin: 'x', code: 'unavailable'));
  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    fs.sets.add((data, options));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFirebaseAuth implements FirebaseAuth {
  _FakeFirebaseAuth(this.currentUser);
  @override
  final User? currentUser;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const acc = 'acc-uid';

BucketListItem dream(
  String id, {
  String userId = acc,
  bool synced = true,
  bool localOnly = false,
  bool removeFromBackup = false,
  bool hasRemoteCopy = true,
  bool isDeleted = false,
  bool shareable = true,
}) => BucketListItem(
  userId: userId,
  id: id,
  item: 'dream $id',
  price: 12.5,
  details: 'd',
  tags: const ['a'],
  complete: true,
  shareable: shareable,
  isSyncedWithFirebase: synced,
  localOnly: localOnly,
  hasRemoteCopy: hasRemoteCopy,
  removeFromBackup: removeFromBackup,
  isDeleted: isDeleted,
  lastModified: DateTime.utc(2026, 1, 1),
);

void main() {
  late LocalStorageService storage;
  late _Auth auth;

  Future<AuthProvider> make({
    bool hang = false,
    bool failSync = false,
    List<BucketListItem> items = const [],
    Future<void> Function()? deleteImages,
    Future<String> Function(String marker)? saveCloudImage,
  }) async {
    SharedPreferences.setMockInitialValues({});
    storage = await LocalStorageService.create();
    for (final i in items) {
      await storage.addBucketListItem(i);
    }
    auth = _Auth(_User(acc));
    return AuthProvider(
      authService: auth,
      firestoreService: _Fb(),
      firestore: FakeFirebaseFirestore(),
      localStorage: storage,
      syncService: _Sync(storage, hang: hang, fail: failSync),
      deleteDeviceImages: deleteImages ?? () async {},
      saveCloudImageLocally: saveCloudImage ?? (m) async => '/local/$m.jpg',
    );
  }

  test('signOut turns pending items into device-only and unshared', () async {
    final p = await make(
      items: [
        dream('p', synced: false),
        dream('ok'),
        dream('gone', synced: false, isDeleted: true),
      ],
    );
    final copies = await p.signOut();
    expect(copies, 1);
    final all = await storage.getAllItemsIncludingDeleted();
    expect(all, hasLength(1));
    final c = all.single;
    expect(c.localOnly, isTrue);
    expect(c.id, isNot('p'));
    expect(c.userId, 'local');
    expect(c.shareable, isFalse);
    expect(c.hasRemoteCopy, isFalse);
    expect(c.removeFromBackup, isFalse);
    expect(c.isSyncedWithFirebase, isFalse);
    expect(
      [c.item, c.price, c.details, c.tags, c.complete],
      [
        'dream p',
        12.5,
        'd',
        ['a'],
        true,
      ],
    );
  });

  test('signOut clears backed-up items but keeps device-only items', () async {
    final p = await make(
      items: [
        dream('ok'),
        dream('dev', userId: 'local', localOnly: true, hasRemoteCopy: false),
      ],
    );
    expect(await p.signOut(), 0);
    final all = await storage.getAllItemsIncludingDeleted();
    expect(all.map((i) => i.id), ['dev']);
  });

  test(
    'signOut offline still converts pending items and clears account items',
    () async {
      for (final mode in ['hang', 'throw']) {
        final p = await make(
          hang: mode == 'hang',
          failSync: mode == 'throw',
          items: [dream('p', synced: false), dream('ok')],
        );
        expect(await p.signOut(), 1);
        final all = await storage.getAllItemsIncludingDeleted();
        expect(all, hasLength(1));
        expect(all.single.localOnly, isTrue);
        expect(all.single.item, 'dream p');
      }
    },
  );

  test(
    'signOut keeps a pending device-only switch as a device-only item',
    () async {
      final p = await make(
        items: [dream('sw', localOnly: true, removeFromBackup: true)],
      );
      expect(await p.signOut(), 0);
      final all = await storage.getAllItemsIncludingDeleted();
      expect(all.single.id, 'sw');
      expect(all.single.userId, 'local');
      expect(all.single.localOnly, isTrue);
      expect(all.single.removeFromBackup, isFalse);
      expect(all.single.hasRemoteCopy, isFalse);
    },
  );

  test('signOut failing keeps the account items and adds no copies', () async {
    final p = await make(
      items: [
        dream('p', synced: false),
        dream('sw', localOnly: true, removeFromBackup: true),
      ],
    );
    auth.failSignOut = true;
    await expectLater(p.signOut(), throwsException);
    final all = {
      for (final i in await storage.getAllItemsIncludingDeleted()) i.id: i,
    };
    expect(all.keys.toSet(), {'p', 'sw'});
    expect(all['p']!.localOnly, isFalse);
    expect(all['sw']!.userId, acc);
    expect(all['sw']!.removeFromBackup, isTrue);
  });

  group('deleteAccount', () {
    final items = [
      dream('a'),
      dream('gone', isDeleted: true),
      dream('dev', userId: 'local', localOnly: true, hasRemoteCopy: false),
    ];

    test('with delete-local option clears device', () async {
      var imagesDeleted = 0;
      final p = await make(
        items: items,
        deleteImages: () async => imagesDeleted++,
      );
      await p.deleteAccount(password: 'pw', deleteLocal: true);
      expect(await storage.getAllItemsIncludingDeleted(), isEmpty);
      expect(imagesDeleted, 1);
    });

    test('without option keeps items device-only', () async {
      var imagesDeleted = 0;
      final p = await make(
        items: items,
        deleteImages: () async => imagesDeleted++,
      );
      await p.deleteAccount(password: 'pw');
      final all = await storage.getAllItemsIncludingDeleted();
      expect(all.map((i) => i.id).toSet(), {'a', 'gone', 'dev'});
      expect(all.every((i) => i.localOnly && i.userId == 'local'), isTrue);
      expect(imagesDeleted, 0);
    });

    test('failed account deletion leaves items untouched', () async {
      var imagesDeleted = 0;
      final p = await make(
        items: items,
        deleteImages: () async => imagesDeleted++,
      );
      auth.failDelete = true;
      await expectLater(
        p.deleteAccount(password: 'pw', deleteLocal: true),
        throwsA(isA<AccountDeletionException>()),
      );
      expect(await storage.getAllItemsIncludingDeleted(), hasLength(3));
      expect(imagesDeleted, 0);
    });

    test('tombstone survives a failed deletion', () async {
      final p = await make(
        items: [
          ...items,
          dream('pic').copyWith(image: 'firestore-image:pic/v1'),
        ],
        saveCloudImage: (_) async => '/data/pic.jpg',
      );
      auth.failDelete = true;
      await expectLater(
        p.deleteAccount(password: 'pw'),
        throwsA(isA<AccountDeletionException>()),
      );
      final all = {
        for (final i in await storage.getAllItemsIncludingDeleted()) i.id: i,
      };
      expect(all.keys.toSet(), {'a', 'gone', 'dev', 'pic'});
      expect(all['gone']!.isDeleted, isTrue);
      expect(all['pic']!.image, '/data/pic.jpg');
      expect(all['pic']!.localOnly, isFalse);
    });

    test('a photo deletion error does not fail the deletion', () async {
      final p = await make(
        items: items,
        deleteImages: () async => throw const FileSystemException('x'),
      );
      await p.deleteAccount(password: 'pw', deleteLocal: true);
      expect(await storage.getAllItemsIncludingDeleted(), isEmpty);
    });
  });

  test('profile fallback uses merge and does not reset consent', () async {
    final fs = _FailingFirestore();
    final user = _User(acc);
    final a = _Auth(user);
    AuthProvider(authService: a, firestoreService: _Fb(), firestore: fs);
    a.changes.add(user);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(fs.sets, isNotEmpty);
    for (final (data, options) in fs.sets) {
      expect(options?.merge, isTrue);
      expect(data.containsKey('privacyConsent'), isFalse);
    }

    final fs2 = _FailingFirestore();
    final up = UserProvider(firestore: fs2, auth: _FakeFirebaseAuth(user));
    await up.initializeUser();
    expect(fs2.sets, isNotEmpty);
    for (final (data, options) in fs2.sets) {
      expect(options?.merge, isTrue);
      expect(data.containsKey('privacyConsent'), isFalse);
    }
  });
}
