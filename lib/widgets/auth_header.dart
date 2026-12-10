import 'package:flutter/material.dart';

import '../utils/theme.dart';
import 'dream_horizon.dart';

/// "09 Sign in" header: the decorative horizon, a title, and the promise
/// that signing in never removes dreams already on this phone.
///
/// Used by: LoginScreen, SignupScreen, ResetPasswordScreen
class AuthHeader extends StatelessWidget {
  const AuthHeader({
    super.key,
    this.title = 'Keep your dreams safe',
    this.subtitle = 'Dreams already on this phone stay here.',
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DreamHorizon.decorative(),
        const SizedBox(height: 16),
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: DreamPalette.of(context).mutedInk,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}
