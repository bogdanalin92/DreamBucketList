import 'dart:async';

import 'package:bucketlist/addBucket.dart';
import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/providers/auth_provider.dart';
import 'package:bucketlist/screens/qr_code_screen.dart';
import 'package:bucketlist/screens/shared_bucket_list_screen.dart';
import 'package:bucketlist/services/ad_service.dart';
import 'package:bucketlist/services/interfaces/auth_service_interface.dart';
import 'package:bucketlist/services/interfaces/firebase_service_interface.dart';
import 'package:bucketlist/services/sync_service.dart';
import 'package:bucketlist/viewmodels/bucket_list_view_model.dart';
import 'package:bucketlist/widgets/backup_notice_dialog.dart';
import 'package:bucketlist/widgets/sign_in_to_share_prompt.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _User implements User {
  _User(this.uid, {this.isAnonymous = false});
  @override
  final String uid;
  @override
  final bool isAnonymous;
  @override
  String? get email => null;
  @override
  String? get displayName => null;
  @override
  String? get photoURL => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth implements AuthServiceInterface {
  _Auth(this.user);
  User? user;
  final changes = StreamController<User?>.broadcast();
  @override
  User? get currentUser => user;
  @override
  Stream<User?> get authStateChanges => changes.stream;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Fb implements FirebaseServiceInterface {
  _Fb(this.user);
  final User? user;
  @override
  User? get currentUser => user;
  @override
  Stream<List<BucketListItem>> getBucketListStream() =>
      const Stream<List<BucketListItem>>.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoConsent implements ConsentGateway {
  @override
  Future<void> gatherConsent() async {}
  @override
  Future<bool> canRequestAds() async => false;
  @override
  Future<bool> privacyOptionsRequired() async => false;
  @override
  Future<void> showPrivacyOptions() async {}
}

class _Sync implements SyncService {
  final controller = StreamController<List<BucketListItem>>.broadcast();
  final acknowledged = <bool>[];
  Completer<void>? hold;
  @override
  final Future<void> ready = Future.value();
  @override
  bool get backupNoticePending => true;
  @override
  Stream<List<BucketListItem>> getBucketListStream() => controller.stream;
  @override
  Future<void> syncNow() async {}
  @override
  Future<void> acknowledgeBackupNotice({
    required bool keepPrivateOnDevice,
  }) async {
    acknowledged.add(keepPrivateOnDevice);
    await hold?.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<AuthProvider> _auth(User user) async {
  final auth = _Auth(user);
  final provider = AuthProvider(
    authService: auth,
    firestoreService: _Fb(user),
    firestore: FakeFirebaseFirestore(),
  );
  auth.changes.add(user);
  await Future<void>.delayed(const Duration(milliseconds: 50));
  return provider;
}

Widget _addApp(AuthProvider auth) => MultiProvider(
  providers: [
    ChangeNotifierProvider<AuthProvider>.value(value: auth),
    Provider<AdService>.value(
      value: AdService(consent: _NoConsent(), initializeAds: () async {}),
    ),
  ],
  child: const MaterialApp(home: AddBucketListScreen()),
);

Finder _shareButton() => find.widgetWithIcon(IconButton, Icons.share_outlined);

void main() {
  testWidgets('share is disabled for anonymous users, with a hint', (
    tester,
  ) async {
    final auth =
        (await tester.runAsync(() => _auth(_User('anon', isAnonymous: true))))!;
    await tester.pumpWidget(_addApp(auth));
    await tester.pumpAndSettle(); // flutter_animate timers
    expect(tester.widget<IconButton>(_shareButton()).onPressed, isNull);
    expect(find.text('Sign in with an account to share'), findsOneWidget);
    expect(find.text('Keep on this device only'), findsNothing);
  });

  testWidgets('account users get the device-only switch, default off', (
    tester,
  ) async {
    final auth = (await tester.runAsync(() => _auth(_User('acc'))))!;
    await tester.pumpWidget(_addApp(auth));
    await tester.pumpAndSettle(); // flutter_animate timers
    expect(tester.widget<IconButton>(_shareButton()).onPressed, isNotNull);
    expect(find.text('Sign in with an account to share'), findsNothing);
    final tile = find.widgetWithText(
      SwitchListTile,
      'Keep on this device only',
    );
    await tester.scrollUntilVisible(
      tile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
  });

  testWidgets('title and details enforce the length limits', (tester) async {
    final auth = (await tester.runAsync(() => _auth(_User('acc'))))!;
    await tester.pumpWidget(_addApp(auth));
    await tester.pumpAndSettle(); // flutter_animate timers
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    expect(fields.map((f) => f.maxLength), containsAll([200, 2000]));
  });

  testWidgets('backup notice is non-dismissible and answers without waiting', (
    tester,
  ) async {
    final sync = _Sync()..hold = Completer<void>(); // network never answers
    final vm = BucketListViewModel(syncService: sync);
    sync.controller.add([]); // ends the view model's initial load
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const Scaffold();
          },
        ),
      ),
    );
    unawaited(showBackupNoticeDialog(ctx, vm));
    await tester.pumpAndSettle();
    expect(find.text('Back up your dreams?'), findsOneWidget);
    expect(
      find.text(
        'Backed-up dreams can be restored on a new phone. Dreams kept on this '
        'device only are lost if you lose the phone.',
      ),
      findsOneWidget,
    );

    await tester.tapAt(const Offset(2, 2)); // barrier tap
    await tester.pumpAndSettle();
    expect(find.text('Back up your dreams?'), findsOneWidget);

    await tester.tap(find.text('Keep private ones on this device'));
    await tester.pump();
    expect(sync.acknowledged, [true]);
    sync.hold!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Back up your dreams?'), findsNothing);
    vm.dispose();
  });

  testWidgets('QR screen shows a sign-in prompt for anonymous users', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: QRCodeScreen(currentUser: () => _User('a', isAnonymous: true)),
      ),
    );
    await tester.pump();
    expect(find.byType(SignInToSharePrompt), findsOneWidget);
    expect(find.byType(QrShareContent), findsNothing);
  });

  testWidgets('QR screen shows the code for account users', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: QRCodeScreen(currentUser: () => _User('acc'))),
    );
    await tester.pump();
    expect(find.byType(QrShareContent), findsOneWidget);
  });

  testWidgets('My Shared tab prompts anonymous users to sign in', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SharedBucketListScreen(
          firebaseService: _Fb(_User('anon', isAnonymous: true)),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(SignInToSharePrompt), findsOneWidget);
    expect(find.text('Your Sharing QR Code'), findsNothing);
  });

  test('view model updates when only the device-only flag changes', () async {
    final sync = _Sync();
    final vm = BucketListViewModel(syncService: sync);
    BucketListItem item({required bool localOnly}) =>
        BucketListItem(userId: 'u', id: 'a', item: 'A', localOnly: localOnly);
    sync.controller.add([item(localOnly: false)]);
    await Future<void>.delayed(Duration.zero);
    expect(vm.items.single.localOnly, isFalse);
    sync.controller.add([item(localOnly: true)]);
    await Future<void>.delayed(Duration.zero);
    expect(vm.items.single.localOnly, isTrue);
    sync.controller.add([
      item(localOnly: true).copyWith(isSyncedWithFirebase: true),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(vm.items.single.isSyncedWithFirebase, isTrue);
    vm.dispose();
    await sync.controller.close();
  });
}
