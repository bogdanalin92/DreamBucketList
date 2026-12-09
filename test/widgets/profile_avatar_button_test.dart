import 'package:bucketlist/models/user_model.dart';
import 'package:bucketlist/widgets/profile_avatar_button.dart';
import 'package:bucketlist/widgets/user_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) =>
    MaterialApp(home: Scaffold(body: Center(child: child)));

void main() {
  testWidgets('without a user it shows a person icon and opens profile', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      _wrap(ProfileAvatarButton(user: null, onPressed: () => taps++)),
    );
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    expect(find.byTooltip('Profile'), findsOneWidget);
    final size = tester.getSize(find.byType(ProfileAvatarButton));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    await tester.tap(find.byType(ProfileAvatarButton));
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('with a user it shows their avatar', (tester) async {
    await tester.pumpWidget(
      _wrap(
        ProfileAvatarButton(
          user: UserModel(uid: 'u1', displayName: 'Dream Big'),
          onPressed: () {},
        ),
      ),
    );
    expect(find.byType(UserAvatar), findsOneWidget);
    expect(find.text('DB'), findsOneWidget);
  });
}
