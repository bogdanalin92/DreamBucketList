import 'package:bucketlist/mainScreen.dart';
import 'package:bucketlist/screens/avatar_customization_screen.dart';
import 'package:bucketlist/screens/profile_screen.dart';
import 'package:bucketlist/screens/qr_code_screen.dart';
import 'package:bucketlist/screens/shared_bucket_list_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// The real screens need Firebase singletons, so each one exposes the padding
// it uses as a top-level function; these tests check that function under a
// simulated system navigation bar inset.
Future<EdgeInsets> _padding(
  WidgetTester tester,
  EdgeInsets Function(BuildContext) fn,
  double bottomInset,
) async {
  late EdgeInsets result;
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: const Size(360, 640),
        padding: EdgeInsets.only(bottom: bottomInset),
      ),
      child: Builder(
        builder: (context) {
          result = fn(context);
          return const SizedBox();
        },
      ),
    ),
  );
  return result;
}

void main() {
  final cases = <String, (EdgeInsets Function(BuildContext), double)>{
    'profile': (profileScrollPadding, 16),
    'avatar customization': (avatarScrollPadding, 8),
    'shared list': (sharedListPadding, 8),
    'home list': (homeListPadding, 88),
  };
  for (final e in cases.entries) {
    final (fn, base) = e.value;
    testWidgets('${e.key} padding clears the nav bar inset', (tester) async {
      expect((await _padding(tester, fn, 48)).bottom, base + 48);
    });
    testWidgets('${e.key} padding adds nothing without an inset', (
      tester,
    ) async {
      expect((await _padding(tester, fn, 0)).bottom, base);
    });
  }

  Future<void> pumpQr(WidgetTester tester, Size size, double scale) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            padding: const EdgeInsets.only(bottom: 48),
            textScaler: TextScaler.linear(scale),
          ),
          child: Scaffold(
            body: QrShareContent(userId: 'uid-123', onCopy: () {}),
          ),
        ),
      ),
    );
  }

  testWidgets('QR content scrolls and has bottom padding with inset', (
    tester,
  ) async {
    await pumpQr(tester, const Size(360, 640), 1);
    final scroll = tester.widget<SingleChildScrollView>(
      find.byType(SingleChildScrollView),
    );
    expect((scroll.padding as EdgeInsets).bottom, 24 + 48);
  });

  testWidgets('QR content does not overflow at 1.3x text on 320x568', (
    tester,
  ) async {
    await pumpQr(tester, const Size(320, 568), 1.3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('QR content lays out in a window shorter than its padding', (
    tester,
  ) async {
    // Split-screen: 100 px is less than 64 px padding + 48 px inset.
    await pumpQr(tester, const Size(360, 100), 1);
    expect(tester.takeException(), isNull);
  });
}
