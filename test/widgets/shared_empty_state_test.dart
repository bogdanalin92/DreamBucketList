import 'package:bucketlist/widgets/shared_empty_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(bool own) =>
    MaterialApp(home: Scaffold(body: SharedEmptyState(isOwnList: own)));

void main() {
  testWidgets('shared empty state explains outdated owner app', (tester) async {
    await tester.pumpWidget(_wrap(false));
    expect(
      find.text(
        'Nothing shared yet. If your friend shared dreams, they may need to update DreamBucket.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('own empty state explains how to share', (tester) async {
    await tester.pumpWidget(_wrap(true));
    expect(
      find.text(
        "You haven't shared any dreams yet. Turn on Share on a dream to show it here.",
      ),
      findsOneWidget,
    );
  });
}
