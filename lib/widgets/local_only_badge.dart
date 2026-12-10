import 'package:flutter/material.dart';

import '../models/bucket_list_item.dart';
import '../utils/theme.dart';

enum DreamStatus {
  shared,
  backedUp,
  localOnly;

  /// Where [item] lives, as Home rows and the detail screen show it.
  static DreamStatus of(BucketListItem item) =>
      item.localOnly
          ? localOnly
          : item.shareable
          ? shared
          : backedUp;
}

/// Small inline label for where a dream lives: shared, backed up, or kept on
/// this device only.
///
/// Used by: Mainscreen list rows, ViewItemBucket, SharedBucketListScreen
class DreamStatusIndicator extends StatelessWidget {
  const DreamStatusIndicator(this.status, {super.key});

  final DreamStatus status;

  @override
  Widget build(BuildContext context) {
    final p = DreamPalette.of(context);
    final (icon, text, label, color) = switch (status) {
      DreamStatus.shared => (
        Icons.people_outline,
        'Shared',
        'Shared with friends',
        p.lake,
      ),
      DreamStatus.backedUp => (
        Icons.cloud_outlined,
        'Backed up',
        'Backed up to your account',
        p.lake,
      ),
      DreamStatus.localOnly => (
        Icons.smartphone_outlined,
        'On this device only',
        'Stored on this device only, not backed up',
        p.mutedInk,
      ),
    };
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// "On this device only" label, or nothing when [visible] is false.
///
/// Used by: Mainscreen list tiles, ViewItemBucket
class LocalOnlyBadge extends StatelessWidget {
  const LocalOnlyBadge({super.key, this.visible = true});

  final bool visible;

  @override
  Widget build(BuildContext context) =>
      visible
          ? const DreamStatusIndicator(DreamStatus.localOnly)
          : const SizedBox.shrink();
}
