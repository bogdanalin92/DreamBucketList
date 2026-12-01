import 'package:bucketlist/constants/app_links.dart';
import 'package:bucketlist/screens/signup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('signup shows consent text and link opens the policy', (
    tester,
  ) async {
    Uri? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: SignupScreen(
          policyLauncher: (u) async {
            opened = u;
            return true;
          },
        ),
      ),
    );
    final text = find.textContaining(
      'By creating an account you agree to the Privacy Policy',
      findRichText: true,
    );
    expect(text, findsOneWidget);
    await tester.ensureVisible(text);
    await tester.pump();
    await tester.tapOnText(find.textRange.ofSubstring('Privacy Policy'));
    await tester.pump();
    expect(opened.toString(), privacyPolicyUrl);
  });
}
