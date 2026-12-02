import 'package:flutter/material.dart';

import '../screens/login_screen.dart';

/// Shown instead of a share code to anonymous users: an anonymous uid is not
/// a stable identity to share.
///
/// Used by: QRCodeScreen, SharedBucketListScreen (My Shared tab)
class SignInToSharePrompt extends StatelessWidget {
  const SignInToSharePrompt({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lock_outline,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            const Text(
              'Sign in with an account to share',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed:
                  () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  ),
              child: const Text('Sign in'),
            ),
          ],
        ),
      ),
    );
  }
}
