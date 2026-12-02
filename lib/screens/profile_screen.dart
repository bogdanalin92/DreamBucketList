import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/user_provider.dart';
import '../main.dart';
import 'login_screen.dart';
import 'privacy_security_screen.dart';
import 'avatar_customization_screen.dart';
import '../services/interfaces/auth_service_interface.dart';
import '../services/preferences_service.dart';
import '../services/sync_service.dart';
import '../widgets/user_avatar.dart';

/// Keeps the scroll content clear of the system navigation bar (edge-to-edge).
EdgeInsets profileScrollPadding(BuildContext context) =>
    EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom);

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({Key? key}) : super(key: key);
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _photoConsent = false;
  bool _restoring = false;
  late PreferencesService _preferencesService;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    _preferencesService = await PreferencesService.getInstance();
    setState(() {
      _photoConsent = _preferencesService.getPhotoConsent();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Profile'), elevation: 0),
          body:
              authProvider.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : SingleChildScrollView(
                    padding: profileScrollPadding(context),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (authProvider.isAuthenticated)
                          Consumer<UserProvider>(
                            builder: (context, userProvider, child) {
                              return _buildUserInfoCard(
                                authProvider,
                                userProvider,
                              );
                            },
                          ),
                        const SizedBox(height: 24),
                        _buildSettingsCard(),
                        const SizedBox(height: 24),
                        if (authProvider.isAuthenticated &&
                            !authProvider.isAnonymous)
                          _buildSignOutButton(context)
                        else
                          _buildSignInButton(context),
                        if (authProvider.isAuthenticated &&
                            !authProvider.isAnonymous) ...[
                          const SizedBox(height: 16),
                          _buildRestoreTile(),
                          _buildDeleteAccountTile(),
                        ],
                      ],
                    ),
                  ),
        );
      },
    );
  }

  Widget _buildSignOutButton(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDark = themeProvider.isDarkMode;

    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        backgroundColor:
            isDark
                ? Theme.of(context).colorScheme.error
                : Theme.of(context).colorScheme.error,
        foregroundColor:
            isDark
                ? Theme.of(context).colorScheme.surface
                : Theme.of(context).colorScheme.surface,
        elevation: isDark ? 8 : 4,
      ),
      onPressed: () async {
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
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
      },
      child: const Text('Sign Out'),
    );
  }

  Widget _buildRestoreTile() {
    return Semantics(
      button: true,
      label: 'Restore dreams from backup',
      child: ListTile(
        leading:
            _restoring
                ? const SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                : Icon(
                  Icons.cloud_download_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
        title: const Text('Restore from backup'),
        enabled: !_restoring,
        onTap: _restoreFromBackup,
      ),
    );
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

  Widget _buildDeleteAccountTile() {
    final error = Theme.of(context).colorScheme.error;
    return ListTile(
      leading: Icon(Icons.delete_forever_outlined, color: error),
      title: Text('Delete account', style: TextStyle(color: error)),
      onTap: _confirmDeleteAccount,
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _DeleteAccountDialog(),
    );
    if (deleted != true || !mounted) return;
    context.read<UserProvider>().clearUser();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Your account was deleted.')));
  }

  Widget _buildSignInButton(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDark = themeProvider.isDarkMode;

    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        backgroundColor: isDark ? Theme.of(context).colorScheme.primary : null,
        foregroundColor: isDark ? Colors.white : null,
        elevation: isDark ? 8 : 4,
      ),
      onPressed: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const LoginScreen()),
        );
      },
      child: const Text('Sign In'),
    );
  }

  Widget _buildSettingsCard() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Settings',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            _buildDarkModeToggle(),
            const SizedBox(height: 8),
            _buildOptionsSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildDarkModeToggle() {
    final themeProvider = Provider.of<ThemeProvider>(context);
    return SwitchListTile(
      title: const Text('Dark Mode'),
      value: themeProvider.isDarkMode,
      onChanged: (value) {
        themeProvider.toggleTheme();
      },
      secondary: Icon(
        themeProvider.isDarkMode ? Icons.dark_mode : Icons.light_mode,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }

  Widget _buildOptionsSection() {
    return Column(
      children: [
        const Divider(),
        ListTile(
          leading: const Icon(Icons.security_outlined),
          title: const Text('Privacy & Security'),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const PrivacySecurityScreen(),
              ),
            );
          },
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.photo_library_outlined),
          title: const Text('Photo Cloud Storage'),
          subtitle: const Text(
            'Photos of shared dreams are stored in the app\'s cloud database',
            style: TextStyle(fontSize: 12),
          ),
          trailing: Switch(
            value: _getPhotoConsent(),
            onChanged: _updatePhotoConsent,
          ),
        ),
        if (!_getPhotoConsent())
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Text(
              'Photos stay on this device. Enable to include photos when you share a dream.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }

  bool _getPhotoConsent() {
    return _photoConsent;
  }

  void _updatePhotoConsent(bool value) async {
    if (value) {
      showDialog(
        context: context,
        builder:
            (context) => AlertDialog(
              title: const Text('Photo Cloud Storage Consent'),
              content: const Text(
                'By enabling photo storage, photos of dreams you mark as shareable are stored in the app\'s cloud database (Firebase) so people you share with can see them. Signed-in app users can view them; they are not public web links.\n\nPhotos of private dreams always stay on this device. Making a dream private or deleting it removes its photo from the cloud.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () async {
                    await _preferencesService.setPhotoConsent(true);
                    setState(() {
                      _photoConsent = true;
                    });
                    if (mounted) Navigator.pop(context);
                  },
                  child: const Text('I Agree'),
                ),
              ],
            ),
      );
    } else {
      await _preferencesService.setPhotoConsent(false);
      setState(() {
        _photoConsent = false;
      });
    }
  }

  Widget _buildUserInfoCard(
    AuthProvider authProvider,
    UserProvider userProvider,
  ) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'User Information',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const AvatarCustomizationScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.edit),
                  tooltip: 'Customize Avatar',
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                userProvider.userModel != null
                    ? UserAvatar(
                      user: userProvider.userModel!,
                      radius: 30,
                      showEditButton: true,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder:
                                (context) => const AvatarCustomizationScreen(),
                          ),
                        );
                      },
                    )
                    : CircleAvatar(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      radius: 30,
                      child: const Icon(
                        Icons.person,
                        size: 40,
                        color: Colors.white,
                      ),
                    ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        authProvider.isAnonymous
                            ? 'Anonymous User'
                            : (authProvider
                                        .currentUser
                                        ?.displayName
                                        ?.isNotEmpty ==
                                    true
                                ? authProvider.currentUser!.displayName!
                                : (authProvider.userEmail.isNotEmpty
                                    ? authProvider.userEmail
                                    : 'Email not available')),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'User ID: ${authProvider.userId}',
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              authProvider.isAnonymous
                  ? 'You are not signed in to an account. Your dreams stay on this phone only. Sign in to back them up and share them.'
                  : 'You are signed in with your email address. Your dreams are backed up to your account one way, so you can restore them on a new phone. Dreams kept on this device only are not backed up.',
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _running = false;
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
              'This permanently deletes your account, your shared dreams and their photos from our servers. Your dreams stay on this phone.',
            ),
            const SizedBox(height: 16),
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
