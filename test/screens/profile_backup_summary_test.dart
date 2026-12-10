import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/utils/theme.dart';
import 'package:bucketlist/widgets/backup_summary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

BucketListItem _dream(
  String id, {
  bool localOnly = false,
  bool synced = true,
  bool deleted = false,
}) => BucketListItem(
  userId: 'u',
  id: id,
  item: id,
  localOnly: localOnly,
  isSyncedWithFirebase: synced,
  isDeleted: deleted,
);

Future<void> _pump(
  WidgetTester tester, {
  required List<BucketListItem> items,
  bool hasAccount = true,
  DateTime? lastBackupAt,
  VoidCallback? onBackUpRest,
  VoidCallback? onSignIn,
}) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.lightTheme,
    home: Scaffold(
      body: BackupSummaryCard(
        items: items,
        hasAccount: hasAccount,
        lastBackupAt: lastBackupAt,
        onBackUpRest: onBackUpRest ?? () {},
        onSignIn: onSignIn ?? () {},
        now: DateTime(2026, 12, 10, 12),
      ),
    ),
  ),
);

void main() {
  final now = DateTime(2026, 12, 10, 12);

  test('last backup reads as a short relative time', () {
    expect(
      lastBackupText(now.subtract(const Duration(seconds: 20)), now),
      'just now',
    );
    expect(
      lastBackupText(now.subtract(const Duration(minutes: 1)), now),
      '1 minute ago',
    );
    expect(
      lastBackupText(now.subtract(const Duration(minutes: 5)), now),
      '5 minutes ago',
    );
    expect(
      lastBackupText(now.subtract(const Duration(hours: 3)), now),
      '3 hours ago',
    );
    expect(lastBackupText(DateTime(2026, 12, 9, 23), now), 'yesterday');
    expect(lastBackupText(DateTime(2026, 5, 4, 9), now), 'on 4 May');
    expect(lastBackupText(DateTime(2025, 5, 4, 9), now), 'on 4 May 2025');
    // Across a 23-hour daylight-saving day it is still yesterday.
    expect(
      lastBackupText(DateTime(2026, 3, 29, 20), DateTime(2026, 3, 30, 20)),
      'yesterday',
    );
  });

  testWidgets('counts backed-up, phone-only and waiting dreams', (
    tester,
  ) async {
    var backedUp = 0;
    await _pump(
      tester,
      items: [
        _dream('a'),
        _dream('b'),
        _dream('c', localOnly: true),
        _dream('d', synced: false),
        _dream('e', deleted: true),
      ],
      lastBackupAt: now.subtract(const Duration(minutes: 5)),
      onBackUpRest: () => backedUp++,
    );
    expect(find.text('2 dreams backed up'), findsOneWidget);
    expect(
      find.text(
        '1 on this phone only. 1 waiting to back up. Last backup 5 minutes ago.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Back up the other 1'));
    expect(backedUp, 1);
  });

  testWidgets('no button when every dream is backed up', (tester) async {
    await _pump(tester, items: [_dream('a')], lastBackupAt: null);
    expect(find.text('1 dream backed up'), findsOneWidget);
    expect(find.text('Not backed up yet.'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('without an account it offers sign-in', (tester) async {
    var signIns = 0;
    await _pump(
      tester,
      items: [_dream('a', localOnly: true), _dream('b', localOnly: true)],
      hasAccount: false,
      onSignIn: () => signIns++,
    );
    expect(find.text('2 dreams on this phone only'), findsOneWidget);
    expect(find.textContaining('Back up the other'), findsNothing);
    await tester.tap(find.text('Sign in'));
    expect(signIns, 1);
  });
}
