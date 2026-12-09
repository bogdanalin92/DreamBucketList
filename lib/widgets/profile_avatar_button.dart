import 'package:flutter/material.dart';

import '../models/user_model.dart';
import 'user_avatar.dart';

/// The top-right way into Profile. Avatar changes stay inside this widget.
///
/// Used by: Mainscreen app bar (G4)
class ProfileAvatarButton extends StatelessWidget {
  const ProfileAvatarButton({
    super.key,
    required this.user,
    required this.onPressed,
  });

  /// Null while signed out or before the profile has loaded.
  final UserModel? user;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final u = user;
    return IconButton(
      tooltip: 'Profile',
      onPressed: onPressed,
      // Keeps the 48 dp touch target around a 36 dp avatar.
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      padding: const EdgeInsets.all(6),
      icon:
          u == null
              ? const Icon(Icons.person_outline)
              : ExcludeSemantics(child: UserAvatar(user: u, radius: 18)),
    );
  }
}
