import 'package:bucketlist/widgets/universal_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a local photo keeps its size while loading and on rebuild', (
    tester,
  ) async {
    Widget app(int n) => MaterialApp(
      home: Column(
        children: [
          const UniversalImage(
            imagePath: '/data/no-such-photo.jpg',
            width: 100,
            height: 150,
          ),
          Text('rebuild $n'),
        ],
      ),
    );
    await tester.pumpWidget(app(0));
    expect(tester.getSize(find.byType(UniversalImage)).height, 150);
    await tester.pumpWidget(app(1)); // a parent setState
    expect(tester.getSize(find.byType(UniversalImage)).height, 150);
  });

  testWidgets('a photo that fails to load keeps its size', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            UniversalImage(
              imagePath: '/data/broken-photo.jpg',
              width: 100,
              height: 150,
              errorWidget: ColoredBox(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
    // Let the real file read fail, then build the error state.
    final errorBox = find.descendant(
      of: find.byType(UniversalImage),
      matching: find.byType(ColoredBox),
    );
    for (var i = 0; i < 40 && errorBox.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(
      find.descendant(
        of: find.byType(UniversalImage),
        matching: find.byType(ColoredBox),
      ),
      findsOneWidget,
    );
    expect(tester.getSize(find.byType(UniversalImage)).height, 150);
  });

  testWidgets('a zero-width image does not trip the cacheWidth assertion', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: UniversalImage(imagePath: 'assets/images/ph1.webp', width: 0),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isNot(isA<ResizeImage>()));
  });

  testWidgets('a sized image decodes at its width times pixel ratio', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: UniversalImage(imagePath: 'assets/images/ph1.webp', width: 60),
      ),
    );
    final image = tester.widget<Image>(find.byType(Image));
    final ratio = tester.view.devicePixelRatio;
    expect((image.image as ResizeImage).width, (60 * ratio).round());
  });
}
