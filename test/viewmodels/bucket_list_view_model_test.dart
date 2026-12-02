import 'dart:async';

import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/services/sync_service.dart';
import 'package:bucketlist/viewmodels/bucket_list_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSyncService implements SyncService {
  final controller = StreamController<List<BucketListItem>>.broadcast();
  final added = <BucketListItem>[];
  final updated = <BucketListItem>[];

  @override
  Stream<List<BucketListItem>> getBucketListStream() => controller.stream;

  @override
  Future<void> addBucketListItem(BucketListItem item) async => added.add(item);

  @override
  Future<void> updateBucketListItem(BucketListItem item) async =>
      updated.add(item);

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
}
