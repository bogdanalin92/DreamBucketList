import 'dart:async';

import 'package:bucketlist/constants/app_links.dart';
import 'package:bucketlist/providers/auth_provider.dart';
import 'package:bucketlist/screens/signup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  signupLoadingTests();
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

class _SlowAuth extends ChangeNotifier implements AuthProvider {
  final gate = Completer<void>();
  int signUps = 0;
  @override
  Future<void> signUpWithEmailPassword(String email, String password) {
    signUps++;
    return gate.future;
  }

  @override
  Future<void> updateDisplayName(String name) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void signupLoadingTests() {
  testWidgets('signing up shows progress and cannot be sent twice', (
    tester,
  ) async {
    final auth = _SlowAuth();
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: const MaterialApp(home: SignupScreen()),
      ),
    );
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Ana');
    await tester.enterText(fields.at(1), 'ana@example.com');
    await tester.enterText(fields.at(2), 'secret123');
    await tester.enterText(fields.at(3), 'secret123');
    final button = find.widgetWithText(FilledButton, 'Create an account');
    await tester.ensureVisible(button);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(button);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final sending = find.ancestor(
      of: find.byType(CircularProgressIndicator),
      matching: find.byType(FilledButton),
    );
    expect(tester.widget<FilledButton>(sending).onPressed, isNull);
    expect(auth.signUps, 1);
    auth.gate.completeError(Exception('offline'));
    await tester.pump();
    expect(find.text('Create an account'), findsWidgets);
  });
}
