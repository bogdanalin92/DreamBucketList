import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/widgets/dream_actions_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<DreamAction?> open(
    WidgetTester tester,
    BucketListItem item, {
    required bool hasAccount,
    String? tap,
  }) async {
    DreamAction? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (c) => Scaffold(
                body: TextButton(
                  onPressed:
                      () async =>
                          result = await showDreamActionsSheet(
                            c,
                            item,
                            hasAccount: hasAccount,
                          ),
                  child: const Text('open'),
                ),
              ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    if (tap != null) {
      await tester.tap(find.text(tap));
      await tester.pumpAndSettle();
    }
    return result;
  }

  final local = BucketListItem(
    userId: 'u',
    id: 'a',
    item: 'A',
    localOnly: true,
  );

  testWidgets('anonymous users see no backup or sharing', (tester) async {
    await open(tester, local, hasAccount: false);
    expect(find.text('Mark as reached'), findsOneWidget);
    expect(find.text('Back up'), findsNothing);
    expect(find.text('Share with friends'), findsNothing);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('a device-only dream offers Back up to account users', (
    tester,
  ) async {
    expect(
      await open(tester, local, hasAccount: true, tap: 'Back up'),
      DreamAction.backUp,
    );
  });

  testWidgets('a reached, shared dream offers the reverse actions', (
    tester,
  ) async {
    final item = BucketListItem(
      userId: 'u',
      id: 'a',
      item: 'A',
      complete: true,
      shareable: true,
    );
    await open(tester, item, hasAccount: true);
    expect(find.text('Mark as not reached'), findsOneWidget);
    expect(find.text('Stop sharing'), findsOneWidget);
    expect(find.text('Back up'), findsNothing);
  });

  testWidgets('delete asks first', (tester) async {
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
    final answer = confirmDeleteDream(ctx);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await answer, isFalse);
  });
}
