import 'package:flutter/material.dart';

/// Backup choices under the add/edit toggles: a "Keep on this device only"
/// switch for account users, and the sharing hint for anonymous users.
///
/// Used by: AddBucketListScreen, ViewItemBucket
class BackupOptions extends StatelessWidget {
  const BackupOptions({
    super.key,
    required this.isAnonymous,
    required this.deviceOnly,
    required this.onDeviceOnlyChanged,
  });

  final bool isAnonymous;
  final bool deviceOnly;
  final ValueChanged<bool> onDeviceOnlyChanged;

  @override
  Widget build(BuildContext context) {
    if (isAnonymous) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          'Sign in with an account to share',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Keep on this device only'),
      subtitle: const Text('Not backed up or shareable'),
      value: deviceOnly,
      onChanged: onDeviceOnlyChanged,
    );
  }
}
