import 'package:bucketlist/widgets/local_only_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('shows text and semantics label when visible', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_wrap(const LocalOnlyBadge()));
    expect(find.text('On this device only'), findsOneWidget);
    expect(find.byIcon(Icons.smartphone_outlined), findsOneWidget);
    expect(
      find.bySemanticsLabel('Stored on this device only, not backed up'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('renders nothing when not visible', (tester) async {
    await tester.pumpWidget(_wrap(const LocalOnlyBadge(visible: false)));
    expect(find.text('On this device only'), findsNothing);
    expect(find.byType(SizedBox), findsWidgets);
    expect(find.byType(Chip), findsNothing);
  });

  testWidgets('shared and backed-up indicators', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _wrap(
        const Column(
          children: [
            DreamStatusIndicator(DreamStatus.shared),
            DreamStatusIndicator(DreamStatus.backedUp),
          ],
        ),
      ),
    );
    expect(find.text('Shared'), findsOneWidget);
    expect(find.byIcon(Icons.people_outline), findsOneWidget);
    expect(find.text('Backed up'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_outlined), findsOneWidget);
    expect(find.bySemanticsLabel('Shared with friends'), findsOneWidget);
    expect(find.bySemanticsLabel('Backed up to your account'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('does not overflow at large text scale in a narrow box', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(body: SizedBox(width: 120, child: LocalOnlyBadge())),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
