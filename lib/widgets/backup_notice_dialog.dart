import 'dart:async';

import 'package:flutter/material.dart';

import '../viewmodels/bucket_list_view_model.dart';

/// One-time "Back up your dreams?" bottom sheet. It cannot be dismissed by a
/// tap outside, a drag or Back. Both buttons record the answer; neither
/// waits for the network.
///
/// Used by: Mainscreen
Future<void> showBackupNoticeSheet(
  BuildContext context,
  BucketListViewModel viewModel,
) {
  return showModalBottomSheet<void>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    isScrollControlled: true,
    builder: (_) => _BackupNoticeDialog(viewModel: viewModel),
  );
}

class _BackupNoticeDialog extends StatefulWidget {
  const _BackupNoticeDialog({required this.viewModel});

  final BucketListViewModel viewModel;

  @override
  State<_BackupNoticeDialog> createState() => _BackupNoticeDialogState();
}

class _BackupNoticeDialogState extends State<_BackupNoticeDialog> {
  bool _busy = false;

  Future<void> _answer({required bool keepPrivate}) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    try {
      // Local writes only; the timeout guards a stuck disk or image copy. The
      // answer is not recorded until the writes finish, so a failure just
      // shows the notice again next launch.
      await widget.viewModel
          .answerBackupNotice(keepPrivateOnDevice: keepPrivate)
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      messenger?.showSnackBar(
        const SnackBar(
          content: Text('Could not save your choice. We will ask again later.'),
        ),
      );
    }
    if (mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Back up your dreams?',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Backed-up dreams can be restored on a new phone. Dreams kept '
                'on this device only are lost if you lose the phone.',
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _busy ? null : () => _answer(keepPrivate: false),
                child: const Text('Back up all'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : () => _answer(keepPrivate: true),
                child: const Text('Keep private ones on this device'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
