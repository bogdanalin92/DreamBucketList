import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/bucket_list_item.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/user_provider.dart';
import '../services/interfaces/auth_service_interface.dart';
import '../services/sync_service.dart';
import '../utils/theme.dart';
import '../viewmodels/bucket_list_view_model.dart';
import '../widgets/backup_summary_card.dart';
import '../widgets/profile_avatar_button.dart';
import 'avatar_customization_screen.dart';
import 'login_screen.dart';
import 'privacy_security_screen.dart';
import 'qr_code_screen.dart';

/// Keeps the scroll content clear of the system navigation bar (edge-to-edge).
EdgeInsets profileScrollPadding(BuildContext context) =>
    EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.paddingOf(context).bottom);

/// "08 Profile and backup": who is signed in, what is backed up, and the
/// account, sharing, privacy and theme settings.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _restoring = false;
  bool _backingUp = false;

  void _push(Widget screen) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final hasAccount = auth.isAuthenticated && !auth.isAnonymous;
    final items = context.select<BucketListViewModel, List<BucketListItem>>(
      (vm) => vm.allItems,
    );
    final sync = context.read<SyncService>();
    return Scaffold(
      appBar: AppBar(title: const Text('You')),
      body:
          auth.isLoading
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                padding: profileScrollPadding(context),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildIdentity(auth, hasAccount),
                    const SizedBox(height: 16),
                    ValueListenableBuilder<DateTime?>(
                      valueListenable: sync.lastBackupAt,
                      builder:
                          (context, lastBackupAt, _) => BackupSummaryCard(
                            items: items,
                            hasAccount: hasAccount,
                            lastBackupAt: lastBackupAt,
                            onBackUpRest:
                                _backingUp ? null : () => _backUpRest(items),
                            onSignIn: () => _push(const LoginScreen()),
                          ),
                    ),
                    const SizedBox(height: 8),
                    ..._buildRows(items, hasAccount, sync),
                    const SizedBox(height: 24),
                    if (hasAccount) ...[
                      OutlinedButton(
                        onPressed: _signOut,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        child: const Text('Sign out'),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _confirmDeleteAccount,
                        style: TextButton.styleFrom(
                          foregroundColor: DreamPalette.of(context).danger,
                        ),
                        child: const Text('Delete account'),
                      ),
                    ],
                  ],
                ),
              ),
    );
  }

  Widget _buildIdentity(AuthProvider auth, bool hasAccount) {
    final theme = Theme.of(context);
    final name = auth.currentUser?.displayName?.trim() ?? '';
    final title =
        !hasAccount
            ? 'Not signed in'
            : name.isNotEmpty
            ? name
            : auth.userEmail.isNotEmpty
            ? auth.userEmail
            : 'Your account';
    return Row(
      children: [
        ProfileAvatarButton(
          user: context.watch<UserProvider>().userModel,
          radius: 28,
          tooltip: 'Change avatar',
          onPressed: () => _push(const AvatarCustomizationScreen()),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (hasAccount)
                Text(
                  'Signed in with email',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: DreamPalette.of(context).mutedInk,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildRows(
    List<BucketListItem> items,
    bool hasAccount,
    SyncService sync,
  ) {
    final shared = sharedDreams(items).length;
    final themeProvider = context.watch<ThemeProvider>();
    return [
      if (hasAccount)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading:
              _restoring
                  ? const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                  : const Icon(Icons.cloud_download_outlined),
          title: const Text('Restore from backup'),
          subtitle: const Text('Adds dreams missing from this phone'),
          enabled: !_restoring,
          onTap: _restoreFromBackup,
        ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.qr_code_2),
        title: const Text('My share code'),
        subtitle: Text(
          !hasAccount
              ? 'Sign in to share'
              : shared == 1
              ? '1 dream shared'
              : '$shared dreams shared',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _push(const QRCodeScreen()),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.shield_outlined),
        title: const Text('Privacy and data'),
        subtitle: const Text('What is stored and where'),
        trailing: const Icon(Icons.chevron_right),
        onTap:
            () => _push(
              PrivacySecurityScreen(
                // Never wait for the network: the sync runs in the background.
                onPhotoBackupChanged:
                    hasAccount
                        ? () => unawaited(sync.photoBackupChanged())
                        : null,
              ),
            ),
      ),
      const Divider(height: 24),
      Text('Theme', style: Theme.of(context).textTheme.titleMedium),
      Text(
        'Follows your phone unless you change it',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: DreamPalette.of(context).mutedInk,
        ),
      ),
      const SizedBox(height: 8),
      SegmentedButton<ThemeMode>(
        segments: const [
          ButtonSegment(value: ThemeMode.system, label: Text('System')),
          ButtonSegment(value: ThemeMode.light, label: Text('Light')),
          ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
        ],
        selected: {themeProvider.themeMode},
        showSelectedIcon: false,
        onSelectionChanged: (modes) => themeProvider.setThemeMode(modes.single),
      ),
    ];
  }

  Future<void> _backUpRest(List<BucketListItem> items) async {
    final viewModel = context.read<BucketListViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final rest = [
      for (final i in items)
        if (i.localOnly && !i.isDeleted) i,
    ];
    setState(() => _backingUp = true);
    final done = await viewModel.backUpItems(rest);
    if (mounted) setState(() => _backingUp = false);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          done == rest.length
              ? (done == 1 ? 'Dream backed up' : '$done dreams backed up')
              : 'Could not back up every dream. Try again later.',
        ),
      ),
    );
  }

  Future<void> _signOut() async {
    final authProvider = context.read<AuthProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final kept = await authProvider.signOut();
      if (kept > 0) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              kept == 1
                  ? "1 dream wasn't backed up and stays on this phone only."
                  : "$kept dreams weren't backed up and stay on this phone only.",
            ),
          ),
        );
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not sign out. Try again.')),
      );
    }
  }

  Future<void> _restoreFromBackup() async {
    final syncService = context.read<SyncService>();
    setState(() => _restoring = true);
    String message;
    try {
      final added = await syncService.restoreFromBackup();
      message = 'Restored $added ${added == 1 ? 'dream' : 'dreams'}';
    } catch (_) {
      message = "Couldn't reach your backup. Try again later.";
    }
    if (!mounted) return;
    setState(() => _restoring = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmDeleteAccount() async {
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const DeleteAccountDialog(),
    );
    if (deleted != true || !mounted) return;
    context.read<UserProvider>().clearUser();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Your account was deleted.')));
  }
}

@visibleForTesting
class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog();

  @override
  State<DeleteAccountDialog> createState() => DeleteAccountDialogState();
}

class DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _running = false;
  bool _deleteLocal = false;
  String? _error;

  static const _messages = {
    'wrong-password': 'Wrong password.',
    'requires-recent-login': 'Please sign in again, then retry.',
    'network': 'No connection. Nothing was deleted.',
  };

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_password.text.isEmpty) {
      setState(() => _error = 'Enter your password.');
      return;
    }
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      await context.read<AuthProvider>().deleteAccount(
        password: _password.text,
        deleteLocal: _deleteLocal,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      final code = e is AccountDeletionException ? e.code : 'unknown';
      setState(() {
        _running = false;
        _error = _messages[code] ?? 'Something went wrong. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return AlertDialog(
      title: const Text('Delete account'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This permanently deletes your account and all backed-up dreams. Your dreams stay on this phone unless you tick the box below.',
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _deleteLocal,
              onChanged:
                  _running ? null : (v) => setState(() => _deleteLocal = v!),
              title: const Text('Also delete from this device'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _password,
              obscureText: true,
              enabled: !_running,
              autofillHints: const [AutofillHints.password],
              decoration: const InputDecoration(labelText: 'Password'),
              onSubmitted: (_) => _running ? null : _delete(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: error)),
            ],
            if (_running) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _running ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _running ? null : _delete,
          style: TextButton.styleFrom(foregroundColor: error),
          child: const Text('Delete account'),
        ),
      ],
    );
  }
}
