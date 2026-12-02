import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/services/sync/reconcile.dart';
import 'package:flutter_test/flutter_test.dart';

const uid = 'me';
final now = DateTime.utc(2026, 12, 1);

BucketListItem item(
  String id, {
  String userId = uid,
  bool synced = true,
  bool deleted = false,
  bool localOnly = false,
  bool removeFromBackup = false,
  DateTime? lastModified,
}) => BucketListItem(
  userId: userId,
  id: id,
  item: 'dream $id',
  isSyncedWithFirebase: synced,
  isDeleted: deleted,
  localOnly: localOnly,
  removeFromBackup: removeFromBackup,
  lastModified: lastModified ?? now,
);

SyncPlan plan(List<BucketListItem> local, List<BucketListItem> remote) =>
    reconcile(local: local, remote: remote, accountUid: uid, now: now);

void expectEmpty(SyncPlan p) {
  expect(p.push, isEmpty);
  expect(p.tombstoneRemote, isEmpty);
  expect(p.deleteRemote, isEmpty);
  expect(p.purgeLocally, isEmpty);
}

List<String> ids(List<BucketListItem> items) => items.map((i) => i.id).toList();

void main() {
  test('remote-only item is ignored outside restore', () {
    expectEmpty(plan([], [item('a')]));
  });

  test('synced local item missing remotely is not re-pushed', () {
    expectEmpty(plan([item('a')], []));
  });

  test('remote tombstone purges local copy', () {
    final p = plan([item('a')], [item('a', deleted: true)]);
    expect(p.purgeLocally, ['a']);
    expect(p.push, isEmpty);
    expect(p.deleteRemote, isEmpty);
  });

  test('localOnly item without removeFromBackup leaves remote untouched', () {
    expectEmpty(plan([item('a', localOnly: true, synced: false)], [item('a')]));
  });

  test('unsynced local item is pushed', () {
    final p = plan([item('a', synced: false)], []);
    expect(ids(p.push), ['a']);
    expect(p.tombstoneRemote, isEmpty);
  });

  test('manual restorePlan adds only missing ids', () {
    final pulled = restorePlan(
      local: [item('a')],
      remote: [item('a'), item('b')],
      accountUid: uid,
      manual: true,
    );
    expect(ids(pulled), ['b']);
  });

  test('local tombstone is tombstoned remotely then purged locally', () {
    final tombstone = item('a', deleted: true, synced: false);
    final first = plan([tombstone], [item('a')]);
    expect(first.tombstoneRemote, ['a']);
    expect(first.purgeLocally, isEmpty);
    expect(first.push, isEmpty);

    final second = plan([tombstone], [item('a', deleted: true)]);
    expect(second.tombstoneRemote, isEmpty);
    expect(second.purgeLocally, ['a']);
  });

  test('remote tombstone older than 30 days is deleted', () {
    final p = plan([], [
      item(
        'old',
        deleted: true,
        lastModified: now.subtract(const Duration(days: 31)),
      ),
      item(
        'recent',
        deleted: true,
        lastModified: now.subtract(const Duration(days: 29)),
      ),
    ]);
    expect(p.deleteRemote, ['old']);
  });

  test('item switched to localOnly is deleted remotely', () {
    final p = plan(
      [item('a', localOnly: true, removeFromBackup: true, synced: false)],
      [item('a')],
    );
    expect(p.deleteRemote, ['a']);
    expect(p.push, isEmpty);
    expect(p.tombstoneRemote, isEmpty);
  });

  test('foreign-uid items are ignored', () {
    expectEmpty(
      plan(
        [
          item('a', userId: 'other', synced: false),
          item('b', userId: 'local', synced: false),
          item('c', userId: 'other', deleted: true),
          item('d', userId: 'other', removeFromBackup: true),
        ],
        [item('c')],
      ),
    );
  });

  test(
    'restorePlan pulls only when device has no backed-up items of the account',
    () {
      final remote = [item('a'), item('b')];
      expect(ids(restorePlan(local: [], remote: remote, accountUid: uid)), [
        'a',
        'b',
      ]);
      expect(
        ids(
          restorePlan(
            local: [item('x', userId: 'local')],
            remote: remote,
            accountUid: uid,
          ),
        ),
        ['a', 'b'],
      );
      expect(
        restorePlan(local: [item('x')], remote: remote, accountUid: uid),
        isEmpty,
      );
    },
  );

  test('restorePlan ignores localOnly items when deciding', () {
    final pulled = restorePlan(
      local: [item('x', localOnly: true)],
      remote: [item('a')],
      accountUid: uid,
    );
    expect(ids(pulled), ['a']);
  });

  test('restorePlan skips remote tombstones', () {
    final remote = [item('a'), item('b', deleted: true)];
    expect(ids(restorePlan(local: [], remote: remote, accountUid: uid)), ['a']);
    expect(
      ids(
        restorePlan(
          local: [item('x')],
          remote: remote,
          accountUid: uid,
          manual: true,
        ),
      ),
      ['a'],
    );
  });

  test(
    'unsynced local edit of a remotely deleted item is kept as device-only and not pushed',
    () {
      final p = plan([item('a', synced: false)], [item('a', deleted: true)]);
      expect(p.keepAsDeviceOnly, ['a']);
      expect(p.push, isEmpty);
      expect(p.purgeLocally, isEmpty);
    },
  );

  test(
    'remote tombstone older than 30 days with unsynced local edit is deleted remotely and kept locally as device-only',
    () {
      final p = plan(
        [item('a', synced: false)],
        [
          item(
            'a',
            deleted: true,
            lastModified: now.subtract(const Duration(days: 31)),
          ),
        ],
      );
      expect(p.deleteRemote, ['a']);
      expect(p.keepAsDeviceOnly, ['a']);
      expect(p.push, isEmpty);
      expect(p.purgeLocally, isEmpty);
    },
  );
}
