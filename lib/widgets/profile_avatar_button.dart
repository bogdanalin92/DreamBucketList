import 'package:flutter/material.dart';

import '../models/user_model.dart';
import 'user_avatar.dart';

/// The top-right way into Profile. Avatar changes stay inside this widget.
///
/// Used by: Mainscreen app bar (G4), ProfileScreen (G7)
class ProfileAvatarButton extends StatelessWidget {
  const ProfileAvatarButton({
    super.key,
    required this.user,
    required this.onPressed,
    this.radius = 18,
    this.tooltip = 'Profile',
  });

  /// Null while signed out or before the profile has loaded.
  final UserModel? user;
  final VoidCallback onPressed;
  final double radius;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final u = user;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      // At least a 48 dp touch target around the avatar.
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      padding: const EdgeInsets.all(6),
      icon:
          u == null
              ? Icon(Icons.person_outline, size: radius * 1.4)
              : ExcludeSemantics(child: UserAvatar(user: u, radius: radius)),
    );
  }
}
