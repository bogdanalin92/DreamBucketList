import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bucketlist/services/local_storage_service.dart';
import 'package:bucketlist/models/bucket_list_item.dart';

void main() {
  late LocalStorageService storageService;
  late SharedPreferences prefs;

  setUp(() async {
    // Initialize SharedPreferences
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    storageService = LocalStorageService(prefs);
  });

  group('LocalStorageService Tests', () {
    test('initially returns empty list when no items are stored', () async {
      final items = await storageService.getBucketListItems();
      expect(items, isEmpty);
    });

    test('can add and retrieve a bucket list item', () async {
      // Create a test item
      final testItem = BucketListItem(
        userId: 'test-user',
        id: 'test-id',
        item: 'Test Bucket List Item',
        price: 100.0,
        details: 'Test details',
        complete: false,
        shareable: true,
      );

      // Add the item
      await storageService.addBucketListItem(testItem);

      // Retrieve items
      final items = await storageService.getBucketListItems();

      // Verify
      expect(items, hasLength(1));
      expect(items.first.id, equals(testItem.id));
      expect(items.first.item, equals(testItem.item));
      expect(items.first.price, equals(testItem.price));
      expect(items.first.details, equals(testItem.details));
      expect(items.first.complete, equals(testItem.complete));
      expect(items.first.shareable, equals(testItem.shareable));
    });

    test('can update an existing item', () async {
      // Create and add initial item
      final initialItem = BucketListItem(
        userId: 'test-user',
        id: 'test-id',
        item: 'Initial Item',
        complete: false,
      );
      await storageService.addBucketListItem(initialItem);

      // Create updated version
      final updatedItem = initialItem.copyWith(
        item: 'Updated Item',
        complete: true,
      );

      // Update the item
      await storageService.updateBucketListItem(updatedItem);

      // Retrieve and verify
      final items = await storageService.getBucketListItems();
      expect(items, hasLength(1));
      expect(items.first.item, equals('Updated Item'));
      expect(items.first.complete, isTrue);
    });

    test('can delete an item', () async {
      // Create and add an item
      final testItem = BucketListItem(
        userId: 'test-user',
        id: 'test-id',
        item: 'Test Item',
      );
      await storageService.addBucketListItem(testItem);

      // Verify item was added
      var items = await storageService.getBucketListItems();
      expect(items, hasLength(1));

      // Delete the item
      await storageService.deleteBucketListItem(testItem.id);

      // Verify item was deleted
      items = await storageService.getBucketListItems();
      expect(items, isEmpty);
    });

    test('can save and retrieve multiple items', () async {
      // Create test items
      final items = [
        BucketListItem(userId: 'user1', id: 'id1', item: 'Item 1'),
        BucketListItem(userId: 'user1', id: 'id2', item: 'Item 2'),
        BucketListItem(userId: 'user1', id: 'id3', item: 'Item 3'),
      ];

      // Save all items
      await storageService.saveBucketListItems(items);

      // Retrieve and verify
      final retrievedItems = await storageService.getBucketListItems();
      expect(retrievedItems, hasLength(3));
      expect(
        retrievedItems.map((item) => item.id).toList(),
        equals(['id1', 'id2', 'id3']),
      );
    });

    test('concurrent saves are not lost', () async {
      final saves = [
        for (var i = 0; i < 20; i++)
          storageService.addBucketListItem(
            BucketListItem(userId: 'u', id: 'id$i', item: 'Item $i'),
          ),
      ];
      await Future.wait(saves);
      expect(await storageService.getBucketListItems(), hasLength(20));
    });

    test('detachAllItems makes every item device-only and unshared', () async {
      await storageService.saveBucketListItems([
        BucketListItem(userId: 'u1', id: '1', item: 'One', image: '/a.jpg'),
        BucketListItem(
          userId: 'u1',
          id: '2',
          item: 'Two',
          shareable: true,
          isSyncedWithFirebase: true,
          hasRemoteCopy: true,
        ),
        BucketListItem(userId: 'u1', id: '3', item: 'Three', tags: ['t']),
      ]);

      await storageService.detachAllItems();

      final items = await storageService.getBucketListItems();
      expect(items.map((i) => i.id), ['1', '2', '3']);
      expect(items.map((i) => i.item), ['One', 'Two', 'Three']);
      expect(items.map((i) => i.image), ['/a.jpg', null, null]);
      expect(items[2].tags, ['t']);
      for (final item in items) {
        expect(item.userId, 'local');
        expect(item.localOnly, isTrue);
        expect(item.shareable, isFalse);
        expect(item.isSyncedWithFirebase, isFalse);
        expect(item.hasRemoteCopy, isFalse);
        expect(item.removeFromBackup, isFalse);
      }
    });
  });

  group('schema v2 migration, tombstones and stream', () {
    Future<void> seed() => storageService.saveBucketListItems([
      BucketListItem(
        userId: 'u1',
        id: 'a',
        item: 'Mine',
        isSyncedWithFirebase: true,
      ),
      BucketListItem(userId: 'u1', id: 'b', item: 'Mine unsynced'),
      BucketListItem(userId: 'other', id: 'c', item: 'Foreign'),
    ]);

    test('migration marks all items local-only for anonymous user', () async {
      await seed();
      await storageService.migrateIfNeeded(
        currentUid: 'u1',
        currentIsAnonymous: true,
      );
      final items = await storageService.getBucketListItems();
      expect(items, hasLength(3));
      for (final i in items) {
        expect(i.localOnly, isTrue);
        expect(i.userId, 'local');
      }
      expect(prefs.getInt('storage_schema_version'), 2);
    });

    test(
      'migration keeps account items and marks foreign-uid items local-only',
      () async {
        await seed();
        await storageService.migrateIfNeeded(
          currentUid: 'u1',
          currentIsAnonymous: false,
        );
        final byId = {
          for (final i in await storageService.getBucketListItems()) i.id: i,
        };
        expect(byId['a']!.localOnly, isFalse);
        expect(byId['a']!.userId, 'u1');
        expect(byId['a']!.hasRemoteCopy, isTrue);
        expect(byId['b']!.localOnly, isFalse);
        // A failed last sync of 1.0.1+13 may still have left a cloud copy.
        expect(byId['b']!.hasRemoteCopy, isTrue);
        expect(byId['c']!.localOnly, isTrue);
        expect(byId['c']!.userId, 'local');
      },
    );

    test('migration unshares items it makes Device-only', () async {
      await storageService.saveBucketListItems([
        BucketListItem(userId: 'u1', id: 'a', item: 'A', shareable: true),
        BucketListItem(userId: 'other', id: 'f', item: 'F', shareable: true),
      ]);
      await storageService.migrateIfNeeded(
        currentUid: 'u1',
        currentIsAnonymous: false,
      );
      final byId = {
        for (final i in await storageService.getBucketListItems()) i.id: i,
      };
      expect(byId['a']!.shareable, isTrue);
      expect(byId['f']!.localOnly, isTrue);
      expect(byId['f']!.shareable, isFalse);
    });

    test('migration runs once', () async {
      await seed();
      await storageService.migrateIfNeeded(
        currentUid: 'u1',
        currentIsAnonymous: false,
      );
      await storageService.migrateIfNeeded(
        currentUid: null,
        currentIsAnonymous: true,
      );
      final byId = {
        for (final i in await storageService.getBucketListItems()) i.id: i,
      };
      expect(byId['a']!.localOnly, isFalse);
      expect(byId['a']!.userId, 'u1');
      expect(byId['b']!.localOnly, isFalse);
      expect(byId['c']!.localOnly, isTrue);
      expect(prefs.getInt('storage_schema_version'), 2);
    });

    test('add and update preserve existing local tombstones', () async {
      await storageService.saveBucketListItems([
        BucketListItem(userId: 'u1', id: 'dead', item: 'Gone', isDeleted: true),
        BucketListItem(userId: 'u1', id: 'live', item: 'Live'),
      ]);
      expect(await storageService.getBucketListItems(), hasLength(1));

      await storageService.addBucketListItem(
        BucketListItem(userId: 'u1', id: 'new', item: 'New'),
      );
      await storageService.updateBucketListItem(
        BucketListItem(userId: 'u1', id: 'live', item: 'Live 2'),
      );

      final all = await storageService.getAllItemsIncludingDeleted();
      expect(all.map((i) => i.id).toSet(), {'dead', 'live', 'new'});
      expect(all.firstWhere((i) => i.id == 'dead').isDeleted, isTrue);
      expect(await storageService.getBucketListItems(), hasLength(2));
    });

    test('second listener receives current items', () async {
      await storageService.initialize();
      await storageService.addBucketListItem(
        BucketListItem(userId: 'u1', id: 'x', item: 'X'),
      );
      // Keep the first subscription open so the controller does not re-fire
      // onListen for the second listener.
      final firstEvent = Completer<List<BucketListItem>>();
      final sub = storageService.getBucketListStream().listen(
        (v) => firstEvent.isCompleted ? null : firstEvent.complete(v),
      );
      expect((await firstEvent.future).map((i) => i.id), ['x']);

      final second = await storageService.getBucketListStream().first.timeout(
        const Duration(seconds: 2),
      );
      expect(second.map((i) => i.id), ['x']);
      await sub.cancel();
    });

    test('removeAccountItems keeps local-only items', () async {
      await storageService.saveBucketListItems([
        BucketListItem(userId: 'u1', id: 'acct', item: 'Acct'),
        BucketListItem(
          userId: 'u1',
          id: 'acct-dead',
          item: 'Acct dead',
          isDeleted: true,
        ),
        BucketListItem(
          userId: 'local',
          id: 'loc',
          item: 'Loc',
          localOnly: true,
        ),
      ]);
      await storageService.removeAccountItems();
      final all = await storageService.getAllItemsIncludingDeleted();
      expect(all.map((i) => i.id), ['loc']);
    });
  });
}
