import 'package:flutter/material.dart';

import '../models/bucket_list_item.dart';

enum DreamAction { toggleReached, backUp, share, edit, delete }

/// The "..." sheet on a Home row. Returns the chosen action, or null.
/// Backing up and sharing need an account, so [hasAccount] hides them.
///
/// Used by: Mainscreen
Future<DreamAction?> showDreamActionsSheet(
  BuildContext context,
  BucketListItem item, {
  required bool hasAccount,
}) {
  ListTile tile(IconData icon, String label, DreamAction action, {Color? c}) =>
      ListTile(
        leading: Icon(icon, color: c),
        title: Text(label, style: c == null ? null : TextStyle(color: c)),
        onTap: () => Navigator.pop(context, action),
      );

  return showModalBottomSheet<DreamAction>(
    context: context,
    showDragHandle: true,
    builder:
        (context) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                tile(
                  item.complete ? Icons.undo : Icons.flag_outlined,
                  item.complete ? 'Mark as not reached' : 'Mark as reached',
                  DreamAction.toggleReached,
                ),
                if (hasAccount && item.localOnly)
                  tile(
                    Icons.cloud_upload_outlined,
                    'Back up',
                    DreamAction.backUp,
                  ),
                if (hasAccount)
                  tile(
                    item.shareable
                        ? Icons.person_off_outlined
                        : Icons.people_outline,
                    item.shareable ? 'Stop sharing' : 'Share with friends',
                    DreamAction.share,
                  ),
                tile(Icons.edit_outlined, 'Edit', DreamAction.edit),
                tile(
                  Icons.delete_outline,
                  'Delete',
                  DreamAction.delete,
                  c: Theme.of(context).colorScheme.error,
                ),
              ],
            ),
          ),
        ),
  );
}

/// Asks before deleting; true when the user confirmed.
Future<bool> confirmDeleteDream(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Delete this dream?'),
            content: const Text('This cannot be undone.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                child: const Text('Delete'),
              ),
            ],
          ),
    ) ??
    false;

/// Runs a change to a dream. A failure becomes [failed] in a SnackBar, never
/// the raw error, and the list stays on screen.
Future<void> runDreamChange(
  ScaffoldMessengerState messenger,
  Future<void> Function() change,
  String failed,
) async {
  try {
    await change();
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(failed)));
  }
}
