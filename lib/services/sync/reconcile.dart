import '../../models/bucket_list_item.dart';

/// What one backup run must do. The device is the source of truth: remote
/// items are never pulled here (see [restorePlan]).
class SyncPlan {
  /// Backed-up items with unsaved changes (`!isSyncedWithFirebase`).
  final List<BucketListItem> push;

  /// Local tombstones to mark `isDeleted: true` remotely.
  final List<String> tombstoneRemote;

  /// Items switched to Device-only, and remote tombstones older than 30 days.
  final List<String> deleteRemote;

  /// Local copies to drop: tombstones confirmed remotely, or items deleted on
  /// another device.
  final List<String> purgeLocally;

  /// Unsynced local edits of items deleted on another device: keep the edit on
  /// this device as a Device-only item (never pushed, never purged).
  final List<String> keepAsDeviceOnly;

  const SyncPlan({
    required this.push,
    required this.tombstoneRemote,
    required this.deleteRemote,
    required this.purgeLocally,
    required this.keepAsDeviceOnly,
  });
}

const tombstoneRetention = Duration(days: 30);

SyncPlan reconcile({
  required List<BucketListItem> local,
  required List<BucketListItem> remote,
  required String accountUid,
  required DateTime now,
}) {
  final remoteById = {
    for (final r in remote)
      if (r.userId == accountUid) r.id: r,
  };
  final push = <BucketListItem>[];
  final tombstoneRemote = <String>[];
  final deleteRemote = <String>{};
  final purgeLocally = <String>[];
  final keepAsDeviceOnly = <String>[];

  for (final l in local) {
    if (l.userId != accountUid) continue;
    final r = remoteById[l.id];

    // removeFromBackup wins over every other rule, tombstones included: the
    // user asked for the cloud copy to go, so it is deleted, not tombstoned.
    if (l.removeFromBackup) {
      deleteRemote.add(l.id);
      continue;
    }
    if (l.localOnly) continue;

    if (r != null && r.isDeleted) {
      // A remote tombstone wins over a push: a delete on one phone is never
      // undone by another. An unsaved local edit is not discarded either; it
      // stays on this device as Device-only.
      if (l.isDeleted || l.isSyncedWithFirebase) {
        purgeLocally.add(l.id);
      } else {
        keepAsDeviceOnly.add(l.id);
      }
    } else if (l.isDeleted) {
      // A tombstone with no remote doc has nothing to hide in the cloud
      // (never uploaded, or already removed), so it is purged straight away
      // instead of writing a new tombstone doc.
      if (r == null) {
        purgeLocally.add(l.id);
      } else {
        tombstoneRemote.add(l.id);
      }
    } else if (!l.isSyncedWithFirebase) {
      push.add(l);
    }
    // Synced and missing remotely: deleted elsewhere or purged; never resurrect.
  }

  final cutoff = now.subtract(tombstoneRetention);
  for (final r in remoteById.values) {
    final modified = r.lastModified;
    if (r.isDeleted && modified != null && modified.isBefore(cutoff)) {
      deleteRemote.add(r.id);
    }
  }

  return SyncPlan(
    push: push,
    tombstoneRemote: tombstoneRemote,
    deleteRemote: deleteRemote.toList(),
    purgeLocally: purgeLocally,
    keepAsDeviceOnly: keepAsDeviceOnly,
  );
}

/// Remote items to copy onto the device. Automatic restore pulls everything
/// only when the device holds no backed-up item of the account; manual restore
/// adds only ids the device lacks. Never overwrites a local item.
List<BucketListItem> restorePlan({
  required List<BucketListItem> local,
  required List<BucketListItem> remote,
  required String accountUid,
  bool manual = false,
}) {
  final live = remote.where((r) => !r.isDeleted && r.userId == accountUid);
  if (manual) {
    final localIds = local.map((l) => l.id).toSet();
    return live.where((r) => !localIds.contains(r.id)).toList();
  }
  final hasBackedUp = local.any((l) => l.userId == accountUid && !l.localOnly);
  return hasBackedUp ? [] : live.toList();
}
