import 'package:flutter/material.dart';

import '../models/bucket_list_item.dart';
import '../utils/theme.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// "just now", "5 minutes ago", "3 hours ago", "yesterday", "on 4 May"
/// ("on 4 May 2025" in an earlier year), for the time of the last backup.
String lastBackupText(DateTime at, DateTime now) {
  final local = at.toLocal(), today = now.toLocal();
  final ago = today.difference(local);
  if (ago.inMinutes < 1) return 'just now';
  if (ago.inMinutes < 60) {
    return ago.inMinutes == 1 ? '1 minute ago' : '${ago.inMinutes} minutes ago';
  }
  // UTC dates: a 23-hour daylight-saving day still counts as one day.
  final days =
      DateTime.utc(
        today.year,
        today.month,
        today.day,
      ).difference(DateTime.utc(local.year, local.month, local.day)).inDays;
  if (days == 0) {
    return ago.inHours == 1 ? '1 hour ago' : '${ago.inHours} hours ago';
  }
  if (days == 1) return 'yesterday';
  final date = '${local.day} ${_months[local.month - 1]}';
  return local.year == today.year ? 'on $date' : 'on $date ${local.year}';
}

String _dreams(int n) => n == 1 ? '1 dream' : '$n dreams';

/// "08 Profile and backup" summary: what is backed up, what stays on this
/// phone, and one action (back up the rest, or sign in).
///
/// Used by: ProfileScreen
class BackupSummaryCard extends StatelessWidget {
  const BackupSummaryCard({
    super.key,
    required this.items,
    required this.hasAccount,
    required this.lastBackupAt,
    required this.onBackUpRest,
    required this.onSignIn,
    this.now,
  });

  final List<BucketListItem> items;
  final bool hasAccount;
  final DateTime? lastBackupAt;

  /// Backs up the dreams kept on this phone only; null while running.
  final VoidCallback? onBackUpRest;
  final VoidCallback onSignIn;

  /// Test hook for the relative time; defaults to now.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = DreamPalette.of(context);
    final live = [
      for (final i in items)
        if (!i.isDeleted) i,
    ];
    final localOnly = live.where((i) => i.localOnly).length;
    final backedUp =
        live.where((i) => !i.localOnly && i.isSyncedWithFirebase).length;
    final waiting =
        live.where((i) => !i.localOnly && !i.isSyncedWithFirebase).length;

    final String title;
    final List<String> lines;
    if (!hasAccount) {
      title = '${_dreams(live.length)} on this phone only';
      lines = ['Sign in to back them up and share them.'];
    } else {
      final at = lastBackupAt;
      title = '${_dreams(backedUp)} backed up';
      lines = [
        if (localOnly > 0) '$localOnly on this phone only.',
        if (waiting > 0) '$waiting waiting to back up.',
        at == null
            ? 'Not backed up yet.'
            : 'Last backup ${lastBackupText(at, now ?? DateTime.now())}.',
      ];
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.mist),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                hasAccount ? Icons.cloud_done_outlined : Icons.phone_android,
                color: p.lake,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      lines.join(' '),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: p.mutedInk,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!hasAccount || localOnly > 0) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child:
                  hasAccount
                      ? FilledButton(
                        onPressed: onBackUpRest,
                        child: Text('Back up the other $localOnly'),
                      )
                      : FilledButton(
                        onPressed: onSignIn,
                        child: const Text('Sign in'),
                      ),
            ),
          ],
        ],
      ),
    );
  }
}
