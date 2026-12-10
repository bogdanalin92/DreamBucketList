import 'dart:async';

import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/services/sync_service.dart';
import 'package:bucketlist/viewmodels/bucket_list_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSyncService implements SyncService {
  final controller = StreamController<List<BucketListItem>>.broadcast();
  final added = <BucketListItem>[];
  final updated = <BucketListItem>[];
  Object? failWith;

  @override
  Stream<List<BucketListItem>> getBucketListStream() => controller.stream;

  @override
  Future<void> addBucketListItem(BucketListItem item) async => added.add(item);

  @override
  Future<void> updateBucketListItem(BucketListItem item) async {
    if (failWith != null) throw failWith!;
    updated.add(item);
  }

  @override
  Future<void> deleteBucketListItem(String id) async {
    if (failWith != null) throw failWith!;
  }

  @override
  Future<void> syncNow() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('concurrent add and update both reach sync service', () async {
    final fake = FakeSyncService();
    final vm = BucketListViewModel(syncService: fake);
    final a = BucketListItem(userId: 'u', id: 'a', item: 'A');
    final b = BucketListItem(userId: 'u', id: 'b', item: 'B');

    final fetch = vm.fetchBucketList(); // stays pending: stream never emits
    await vm.addBucketListItem(a);
    await vm.updateBucketListItem(b);

    expect(fake.added, [a]);
    expect(fake.updated, [b]);

    fake.controller.add([]); // let the pending fetch finish
    await fetch;
    vm.dispose();
    await fake.controller.close();
  });

  test('a unit- or completedAt-only change reaches the UI', () async {
    final fake = FakeSyncService();
    final vm = BucketListViewModel(syncService: fake);
    final a = BucketListItem(userId: 'u', id: 'a', item: 'A');
    final settle = () => Future<void>.delayed(Duration.zero);

    fake.controller.add([a]);
    await settle();
    fake.controller.add([a.copyWith(unit: 'USD')]);
    await settle();
    expect(vm.items.single.unit, 'USD');

    final reached = DateTime.utc(2026, 5, 1);
    fake.controller.add([a.copyWith(unit: 'USD', completedAt: reached)]);
    await settle();
    expect(vm.items.single.completedAt, reached);

    vm.dispose();
    await fake.controller.close();
  });

  test('toggleItemComplete stamps and clears completedAt', () async {
    final fake = FakeSyncService();
    final vm = BucketListViewModel(syncService: fake);
    final a = BucketListItem(userId: 'u', id: 'a', item: 'A');
    fake.controller.add([]); // let initialization finish before dispose
    await Future<void>.delayed(Duration.zero);

    await vm.toggleItemComplete(a);
    expect(fake.updated.last.complete, isTrue);
    expect(fake.updated.last.completedAt, isNotNull);

    await vm.toggleItemComplete(fake.updated.last);
    expect(fake.updated.last.complete, isFalse);
    expect(fake.updated.last.completedAt, isNull);

    vm.dispose();
    await fake.controller.close();
  });

  test(
    'a failed edit is thrown to the caller, not shown as a list error',
    () async {
      final fake = FakeSyncService()..failWith = StateError('Item a not found');
      final vm = BucketListViewModel(syncService: fake);
      final a = BucketListItem(userId: 'u', id: 'a', item: 'A');
      fake.controller.add([a]);
      await Future<void>.delayed(Duration.zero);

      await expectLater(vm.toggleItemComplete(a), throwsStateError);
      await expectLater(vm.updateBucketListItem(a), throwsStateError);
      await expectLater(vm.deleteBucketListItem('a'), throwsStateError);
      // Home keeps showing the list.
      expect(vm.hasError, isFalse);
      expect(vm.items, [a]);

      vm.dispose();
      await fake.controller.close();
    },
  );
}
