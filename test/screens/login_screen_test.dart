import 'package:bucketlist/screens/login_screen.dart';
import 'package:bucketlist/screens/reset_password_screen.dart';
import 'package:bucketlist/screens/signup_screen.dart';
import 'package:bucketlist/utils/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('sign-in promises local dreams stay, and can be skipped', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Builder(
          builder:
              (context) => TextButton(
                onPressed:
                    () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const LoginScreen(),
                      ),
                    ),
                child: const Text('open'),
              ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Keep your dreams safe'), findsOneWidget);
    expect(
      find.text('Dreams already on this phone stay here.'),
      findsOneWidget,
    );
    final skip = find.text('Continue without an account');
    await tester.ensureVisible(skip);
    await tester.pumpAndSettle();
    await tester.tap(skip);
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsNothing);
  });

  for (final screen in const [
    LoginScreen(),
    SignupScreen(),
    ResetPasswordScreen(),
  ]) {
    testWidgets('${screen.runtimeType} fits a small phone at 2x text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
          home: screen,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
