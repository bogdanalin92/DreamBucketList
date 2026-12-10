import 'package:bucketlist/screens/qr_scanner_screen.dart';
import 'package:bucketlist/utils/share_code.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a typed share code is checked before it is used', (
    tester,
  ) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => TextButton(
                onPressed: () async {
                  result = await Navigator.push<String>(
                    context,
                    MaterialPageRoute(builder: (_) => const QRScannerScreen()),
                  );
                },
                child: const Text('scan'),
              ),
        ),
      ),
    );
    await tester.tap(find.text('scan'));
    await tester.pumpAndSettle();
    // No camera in tests: the other inputs still work.
    expect(find.text('Pick from photos'), findsOneWidget);

    final field = find.widgetWithText(TextField, 'Or type a share code');
    await tester.enterText(field, 'nope');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pump();
    expect(find.text(invalidShareCodeMessage), findsOneWidget);
    expect(result, isNull);

    const code = 'AbCdEfGhIjKlMnOpQrSt1234';
    await tester.enterText(field, '  $code ');
    await tester.tap(find.byTooltip('Open'));
    await tester.pumpAndSettle();
    expect(result, code);
  });

  testWidgets('the scanner fits a small phone with the keyboard open', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  viewInsets: const EdgeInsets.only(bottom: 300),
                  textScaler: const TextScaler.linear(2),
                ),
                child: const QRScannerScreen(),
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
