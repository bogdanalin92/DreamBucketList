import 'package:flutter/material.dart';

/// Empty state for the shared-dreams view. [isOwnList] is true for the
/// signed-in user's own shared items, false when viewing someone else's list.
class SharedEmptyState extends StatelessWidget {
  const SharedEmptyState({super.key, required this.isOwnList});

  final bool isOwnList;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Text(
          isOwnList
              ? "You haven't shared any dreams yet. Turn on Share on a dream to show it here."
              : 'Nothing shared yet. If your friend shared dreams, they may need to update DreamBucket.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
