import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:bucketlist/services/interfaces/auth_service_interface.dart';
import 'package:bucketlist/services/interfaces/firebase_service_interface.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:bucketlist/providers/auth_provider.dart';
import 'package:bucketlist/screens/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  _Auth()
    : super(
        authService: _NoAuth(),
        firestoreService: _NoFb(),
        firestore: FakeFirebaseFirestore(),
      );
  final calls = <bool>[];
  @override
  Future<void> deleteAccount({
    required String password,
    bool deleteLocal = false,
  }) async => calls.add(deleteLocal);
}

class _NoAuth implements AuthServiceInterface {
  @override
  Stream<User?> get authStateChanges => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoFb implements FirebaseServiceInterface {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<_Auth> open(WidgetTester tester) async {
    final auth = _Auth();
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: const MaterialApp(home: Scaffold(body: DeleteAccountDialog())),
      ),
    );
    return auth;
  }

  testWidgets('checkbox defaults off and passes the default', (tester) async {
    final auth = await open(tester);
    expect(find.text('Also delete from this device'), findsOneWidget);
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isFalse,
    );
    await tester.enterText(find.byType(TextField), 'pw');
    await tester.tap(find.widgetWithText(TextButton, 'Delete account'));
    await tester.pump();
    expect(auth.calls, [false]);
  });

  testWidgets('ticked checkbox is passed to deleteAccount', (tester) async {
    final auth = await open(tester);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'pw');
    await tester.tap(find.widgetWithText(TextButton, 'Delete account'));
    await tester.pump();
    expect(auth.calls, [true]);
  });
}
