import 'dart:async';

import 'package:bucketlist/addBucket.dart';
import 'package:bucketlist/mainScreen.dart';
import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/providers/auth_provider.dart';
import 'package:bucketlist/providers/user_provider.dart';
import 'package:bucketlist/screens/qr_code_screen.dart';
import 'package:bucketlist/screens/shared_bucket_list_screen.dart';
import 'package:bucketlist/services/ad_service.dart';
import 'package:bucketlist/services/interfaces/auth_service_interface.dart';
import 'package:bucketlist/services/interfaces/firebase_service_interface.dart';
import 'package:bucketlist/services/sync_service.dart';
import 'package:bucketlist/viewItem.dart';
import 'package:bucketlist/utils/theme.dart';
import 'package:bucketlist/viewmodels/bucket_list_view_model.dart';
import 'package:bucketlist/services/preferences_service.dart';
import 'package:bucketlist/widgets/backup_notice_dialog.dart';
import 'package:bucketlist/widgets/dream_row.dart';
import 'package:bucketlist/widgets/medium_rectangle_ad_widget.dart';
import 'package:bucketlist/widgets/shared_empty_state.dart';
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
  Stream<List<BucketListItem>> Function() shared = Stream.empty;
  @override
  Stream<List<BucketListItem>> getSharedBucketListByUserId(String userId) =>
      shared();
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
  final calls = <String>[];
  BucketListItem? updated;
  String? localImage; // what setDeviceOnly(true) saved the photo as
  @override
  Future<BucketListItem> setDeviceOnly(
    BucketListItem item,
    bool deviceOnly,
  ) async {
    calls.add('setDeviceOnly:$deviceOnly');
    return item.copyWith(
      localOnly: deviceOnly,
      image: deviceOnly ? localImage : item.image,
    );
  }

  @override
  Future<void> updateBucketListItem(BucketListItem item) async {
    calls.add('update');
    if (failUpdate) throw StateError('Item ${item.id} not found');
    updated = item;
  }

  bool failUpdate = false;

  @override
  final Future<void> ready = Future.value();
  bool notice = true;
  @override
  bool get backupNoticePending => notice;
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

Future<AuthProvider> _auth(User user, [_Auth? service]) async {
  final auth = service ?? _Auth(user);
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

class _FbAuth implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<(_Sync, BucketListViewModel)> _home(
  WidgetTester tester,
  List<BucketListItem> items, {
  ValueNotifier<ThemeMode>? themeMode,
}) async {
  final auth = (await tester.runAsync(() => _auth(_User('acc'))))!;
  final sync = _Sync()..notice = false;
  final vm = BucketListViewModel(syncService: sync);
  sync.controller.add(items);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<UserProvider>(
          create:
              (_) => UserProvider(
                firestore: FakeFirebaseFirestore(),
                auth: _FbAuth(),
              ),
        ),
        ChangeNotifierProvider<BucketListViewModel>.value(value: vm),
        Provider<AdService>.value(
          value: AdService(consent: _NoConsent(), initializeAds: () async {}),
        ),
      ],
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: themeMode ?? ValueNotifier(ThemeMode.light),
        builder:
            (_, mode, __) => MaterialApp(
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: mode,
              home: const Mainscreen(),
            ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (sync, vm);
}

Finder _shareSwitch() =>
    find.widgetWithText(SwitchListTile, 'Share with friends');

Future<void> _tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pump();
}

void main() {
  testWidgets('share is disabled for anonymous users, with a hint', (
    tester,
  ) async {
    final auth =
        (await tester.runAsync(() => _auth(_User('anon', isAnonymous: true))))!;
    await tester.pumpWidget(_addApp(auth));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(_shareSwitch()).onChanged, isNull);
    expect(find.text('Sign in with an account to share'), findsOneWidget);
    expect(find.text('Keep on this device only'), findsNothing);
  });

  testWidgets('account users get the device-only switch, default off', (
    tester,
  ) async {
    final auth = (await tester.runAsync(() => _auth(_User('acc'))))!;
    await tester.pumpWidget(_addApp(auth));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(_shareSwitch()).onChanged, isNotNull);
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
    await tester.pumpAndSettle();
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    expect(fields.map((f) => f.maxLength), containsAll([200, 2000]));
  });

  testWidgets(
    'backup notice sheet is non-dismissible and answers without waiting',
    (tester) async {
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
      unawaited(showBackupNoticeSheet(ctx, vm));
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
      await tester.drag(
        find.text('Back up your dreams?'),
        const Offset(0, 500),
      );
      await tester.pumpAndSettle();
      expect(find.text('Back up your dreams?'), findsOneWidget);
      await tester.binding.handlePopRoute(); // system Back
      await tester.pumpAndSettle();
      expect(find.text('Back up your dreams?'), findsOneWidget);

      await tester.tap(find.text('Keep private ones on this device'));
      await tester.pump();
      expect(sync.acknowledged, [true]);
      sync.hold!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Back up your dreams?'), findsNothing);
      vm.dispose();
    },
  );

  Future<BucketListViewModel> shareCodeScreen(
    WidgetTester tester,
    User user,
    List<BucketListItem> items,
  ) async {
    final auth = (await tester.runAsync(() => _auth(user)))!;
    final sync = _Sync();
    final vm = BucketListViewModel(syncService: sync);
    sync.controller.add(items);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<BucketListViewModel>.value(value: vm),
        ],
        child: const MaterialApp(home: QRCodeScreen()),
      ),
    );
    await tester.pump();
    return vm;
  }

  testWidgets(
    'My share code: anonymous users are asked to sign in but can scan',
    (tester) async {
      final vm = await shareCodeScreen(
        tester,
        _User('a', isAnonymous: true),
        [],
      );
      expect(find.byType(SignInToSharePrompt), findsOneWidget);
      expect(find.byType(QrShareContent), findsNothing);
      expect(find.text('Scan a friend’s code'), findsOneWidget);
      vm.dispose();
    },
  );

  testWidgets('My share code counts shared, backed-up dreams; no raw code', (
    tester,
  ) async {
    BucketListItem dream(
      String title, {
      bool shareable = true,
      bool localOnly = false,
      bool isDeleted = false,
    }) => BucketListItem(
      userId: 'acc-uid-123',
      id: title,
      item: title,
      shareable: shareable,
      localOnly: localOnly,
      isDeleted: isDeleted,
    );
    final vm = await shareCodeScreen(tester, _User('acc-uid-123'), [
      dream('Japan'),
      dream('Run'),
      dream('Private', shareable: false),
      dream('Phone', localOnly: true),
      dream('Gone', isDeleted: true),
    ]);
    expect(find.byType(QrShareContent), findsOneWidget);
    expect(find.text('2 dreams shared: Japan, Run'), findsOneWidget);
    expect(find.textContaining('acc-uid'), findsNothing);
    expect(find.text('Copy share code'), findsOneWidget);
    expect(find.text('Scan a friend’s code'), findsOneWidget);
    vm.dispose();
  });

  testWidgets('My share code shows the code after signing in', (tester) async {
    final anon = _User('anon-uid-1234567890', isAnonymous: true);
    final service = _Auth(anon);
    final auth = (await tester.runAsync(() => _auth(anon, service)))!;
    final sync = _Sync();
    final vm = BucketListViewModel(syncService: sync);
    sync.controller.add([]);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<BucketListViewModel>.value(value: vm),
        ],
        child: const MaterialApp(home: QRCodeScreen()),
      ),
    );
    expect(find.byType(SignInToSharePrompt), findsOneWidget);

    final account = _User('acc-uid-123');
    service.user = account;
    await tester.runAsync(() async {
      service.changes.add(account);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(find.byType(QrShareContent), findsOneWidget);
    vm.dispose();
  });

  test('shared summary names two dreams and counts the rest', () {
    expect(sharedSummary([]), startsWith('No dreams shared yet'));
    expect(sharedSummary(['A']), '1 dream shared: A');
    expect(sharedSummary(['A', 'B', 'C']), '3 dreams shared: A, B and 1 more');
  });

  Future<_Fb> friendScreen(
    WidgetTester tester,
    Stream<List<BucketListItem>> Function() shared,
  ) async {
    final fb = _Fb(_User('me'))..shared = shared;
    await tester.pumpWidget(const SizedBox()); // a fresh screen state
    await tester.pumpWidget(
      MaterialApp(
        home: SharedBucketListScreen(shareCode: 'friend', firebaseService: fb),
      ),
    );
    await tester.pump();
    return fb;
  }

  testWidgets("Friend's dreams are read-only rows without ads", (tester) async {
    await friendScreen(
      tester,
      () => Stream.value([
        BucketListItem(
          userId: 'friend',
          id: 'a',
          item: 'Japan',
          details: 'Cherry blossoms',
          shareable: true,
        ),
        // Never list the viewer's own items under a friend's code.
        BucketListItem(userId: 'me', id: 'b', item: 'Mine', shareable: true),
      ]),
    );
    await tester.pump();
    expect(
      find.text('Shared with you. You can look, not change.'),
      findsOneWidget,
    );
    expect(find.text('Japan'), findsOneWidget);
    expect(find.text('Mine'), findsNothing);
    expect(find.text('Shared'), findsOneWidget);
    expect(find.byTooltip('More actions'), findsNothing);
    expect(find.byType(MediumRectangleAdWidget), findsNothing);
    await tester.tap(find.text('Japan'));
    await tester.pumpAndSettle();
    expect(find.text('Cherry blossoms'), findsOneWidget);
  });

  testWidgets("Friend's dreams: empty list and a retryable error", (
    tester,
  ) async {
    await friendScreen(tester, () => Stream.value([]));
    await tester.pump();
    expect(find.byType(SharedEmptyState), findsOneWidget);

    var loads = 0;
    await friendScreen(tester, () {
      loads++;
      return Stream.error(Exception('PERMISSION_DENIED: secret detail'));
    });
    await tester.pump();
    expect(find.text('Retry'), findsOneWidget);
    expect(find.textContaining('PERMISSION_DENIED'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(loads, 2);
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

  Future<(_Sync, BucketListViewModel)> openDetail(
    WidgetTester tester,
    BucketListItem item,
  ) async {
    final auth = (await tester.runAsync(() => _auth(_User('acc'))))!;
    final sync = _Sync();
    final vm = BucketListViewModel(syncService: sync);
    sync.controller.add([]);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<BucketListViewModel>.value(value: vm),
          Provider<AdService>.value(
            value: AdService(consent: _NoConsent(), initializeAds: () async {}),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder:
                (c) => Scaffold(
                  body: TextButton(
                    onPressed:
                        () => Navigator.push(
                          c,
                          MaterialPageRoute<void>(
                            builder:
                                (_) => ViewItemBucket(bucketlistitem: item),
                          ),
                        ),
                    child: const Text('open'),
                  ),
                ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    return (sync, vm);
  }

  Future<(_Sync, BucketListViewModel)> openEdit(
    WidgetTester tester,
    BucketListItem item,
  ) async {
    final opened = await openDetail(tester, item);
    await _tapVisible(tester, find.text('Edit'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Edit dream'), findsOneWidget);
    return opened;
  }

  testWidgets('edit to device-only keeps the photo saved locally', (
    tester,
  ) async {
    final item = BucketListItem(
      userId: 'acc',
      id: 'a',
      item: 'A',
      image: '/cloud/old.jpg',
      hasRemoteCopy: true,
    );
    final (sync, vm) = await openEdit(tester, item);
    sync.localImage = '/local/new.jpg';
    final tile = find.widgetWithText(
      SwitchListTile,
      'Keep on this device only',
    );
    await tester.scrollUntilVisible(
      tile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(tile);
    await tester.pump();
    await _tapVisible(tester, find.text('Save dream'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(sync.calls, ['setDeviceOnly:true', 'update']);
    expect(sync.updated!.image, '/local/new.jpg');
    vm.dispose();
  });

  testWidgets('an amount added to a dream without one gets the shown unit', (
    tester,
  ) async {
    final item = BucketListItem(userId: 'acc', id: 'a', item: 'A');
    final (sync, vm) = await openEdit(tester, item);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount (optional)'),
      '100',
    );
    // The focused field scrolls itself into view first.
    await tester.pump(const Duration(milliseconds: 300));
    await _tapVisible(tester, find.text('Save dream'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(sync.updated!.price, 100);
    expect(sync.updated!.unit, PreferencesService.defaultCurrency);
    await tester.pump(const Duration(seconds: 2));
    vm.dispose();
  });

  testWidgets('sharing a device-only dream backs it up first', (tester) async {
    final item = BucketListItem(
      userId: 'local',
      id: 'a',
      item: 'A',
      localOnly: true,
    );
    final (sync, vm) = await openEdit(tester, item);
    await _tapVisible(tester, _shareSwitch());
    await _tapVisible(tester, find.text('Save dream'));
    await tester.pump(const Duration(milliseconds: 600));
    for (var i = 0; i < 10; i++) {
      // "Saving changes" shows and expires first, then the backup message
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(sync.calls, ['setDeviceOnly:false', 'update']);
    expect(sync.updated!.shareable, isTrue);
    expect(
      find.text('This dream is now backed up so others can see it.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 600));
    vm.dispose();
  });

  testWidgets('Mark as reached on the detail screen records the date', (
    tester,
  ) async {
    final item = BucketListItem(userId: 'acc', id: 'a', item: 'A');
    final (sync, vm) = await openDetail(tester, item);
    await _tapVisible(tester, find.text('Mark as reached'));
    await tester.pump();
    expect(sync.updated!.complete, isTrue);
    expect(sync.updated!.completedAt, isNotNull);
    vm.dispose();
  });

  testWidgets('a failed change on the detail screen says so, kindly', (
    tester,
  ) async {
    final item = BucketListItem(userId: 'acc', id: 'a', item: 'A');
    final (sync, vm) = await openDetail(tester, item);
    sync.failUpdate = true;
    await _tapVisible(tester, find.text('Mark as reached'));
    await tester.pump();
    expect(find.text("Couldn't update this dream. Try again."), findsOneWidget);
    expect(find.textContaining('not found'), findsNothing);
    expect(vm.hasError, isFalse);
    await tester.pump(const Duration(seconds: 5));
    vm.dispose();
  });

  testWidgets('ads sit below the action buttons on detail and edit', (
    tester,
  ) async {
    final item = BucketListItem(userId: 'acc', id: 'a', item: 'A');
    final (_, vm) = await openDetail(tester, item);
    double top(Finder f) => tester.getTopLeft(f).dy;
    expect(
      top(find.byType(MediumRectangleAdWidget)),
      greaterThan(top(find.text('Delete'))),
    );
    await _tapVisible(tester, find.text('Edit'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      top(find.byType(MediumRectangleAdWidget).last),
      greaterThan(top(find.text('Save dream'))),
    );
    vm.dispose();
  });

  testWidgets('Home with no dreams shows the empty horizon and the FAB', (
    tester,
  ) async {
    final (_, vm) = await _home(tester, []);
    expect(find.text('My dreams'), findsOneWidget);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(find.text('Nothing on your horizon yet'), findsOneWidget);
    expect(find.byTooltip('Profile'), findsOneWidget);
    await tester.tap(find.byTooltip('Add a dream'));
    await tester.pumpAndSettle();
    expect(find.byType(AddBucketListScreen), findsOneWidget);
    vm.dispose();
  });

  testWidgets('Home counts reached dreams and tells no results apart', (
    tester,
  ) async {
    BucketListItem dream(String id, {bool complete = false}) => BucketListItem(
      userId: 'acc',
      id: id,
      item: 'Dream $id',
    ).withCompletion(complete);
    final (_, vm) = await _home(tester, [
      dream('1', complete: true),
      dream('2'),
      dream('3'),
    ]);
    expect(find.text('1 of 3 reached. 2 still ahead.'), findsOneWidget);
    expect(find.text('Dream 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No dreams match'), findsOneWidget);
    expect(find.text('Nothing on your horizon yet'), findsNothing);
    // The header counts every dream, not the search result.
    expect(find.text('1 of 3 reached. 2 still ahead.'), findsOneWidget);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Dream 2'), findsOneWidget);
    vm.dispose();
  });

  test('row subtitle: tag, then amount or reached date', () {
    final open = BucketListItem(
      userId: 'u',
      id: 'a',
      item: 'A',
      tags: ['travel'],
      price: 1200,
      unit: 'USD',
    );
    expect(dreamSubtitle(open), startsWith('Travel · '));
    expect(dreamSubtitle(open), contains('1,200'));
    final legacyReached = BucketListItem(
      userId: 'u',
      id: 'b',
      item: 'B',
      complete: true,
    );
    expect(dreamSubtitle(legacyReached), 'Reached');
    expect(
      dreamSubtitle(BucketListItem(userId: 'u', id: 'c', item: 'C')),
      isEmpty,
    );
    // An amount that cannot be shown leaves no dangling separator.
    expect(
      dreamSubtitle(
        BucketListItem(
          userId: 'u',
          id: 'd',
          item: 'D',
          tags: ['travel'],
          price: double.nan,
          unit: 'days',
        ),
      ),
      'Travel',
    );
  });

  testWidgets('a selection ends when sync backs the dream up', (tester) async {
    final local = BucketListItem(
      userId: 'acc',
      id: 'a',
      item: 'Local dream',
      localOnly: true,
    );
    final (sync, vm) = await _home(tester, [local]);
    await tester.longPress(find.text('Local dream'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    sync.controller.add([local.copyWith(localOnly: false)]);
    await tester.pumpAndSettle();
    expect(find.text('Back up selected'), findsNothing);
    expect(find.text('My dreams'), findsOneWidget);
    // The reused row still shows the new state.
    expect(find.text('Backed up'), findsOneWidget);
    expect(find.text('On this device only'), findsNothing);
    vm.dispose();
  });

  testWidgets('reused rows and pills follow a theme change', (tester) async {
    final mode = ValueNotifier(ThemeMode.light);
    final (_, vm) = await _home(tester, [
      BucketListItem(userId: 'acc', id: 'a', item: 'Dream a'),
    ], themeMode: mode);
    Color? pillLabel() =>
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All'))
            .labelStyle
            ?.color;
    Color? titleColor() =>
        tester.widget<Text>(find.text('Dream a')).style?.color ??
        DefaultTextStyle.of(tester.element(find.text('Dream a'))).style.color;
    expect(pillLabel(), DreamPalette.light.canvas);
    final lightTitle = titleColor();

    mode.value = ThemeMode.dark;
    await tester.pumpAndSettle();
    expect(pillLabel(), DreamPalette.dark.canvas);
    expect(titleColor(), isNot(lightTitle));
    vm.dispose();
  });

  test('row keys find their row with an ad after the first dream', () {
    final items = [
      for (final id in ['a', 'b', 'c'])
        BucketListItem(userId: 'u', id: id, item: id),
    ];
    final (entries, indexById) = homeEntries(items, (i) => i == 0);
    expect(entries.length, 4);
    expect(entries[1], same(homeAdMarker));
    for (final item in items) {
      expect(entries[indexById[item.id]!], same(item));
    }
  });

  testWidgets('Back on Add asks before discarding a draft', (tester) async {
    final auth = (await tester.runAsync(() => _auth(_User('acc'))))!;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          Provider<AdService>.value(
            value: AdService(consent: _NoConsent(), initializeAds: () async {}),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder:
                (c) => Scaffold(
                  body: TextButton(
                    onPressed:
                        () => Navigator.push(
                          c,
                          MaterialPageRoute<void>(
                            builder: (_) => const AddBucketListScreen(),
                          ),
                        ),
                    child: const Text('open'),
                  ),
                ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Nothing typed: Back leaves at once.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AddBucketListScreen), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Fly');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard this dream?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byType(AddBucketListScreen), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.byType(AddBucketListScreen), findsNothing);
  });
}
