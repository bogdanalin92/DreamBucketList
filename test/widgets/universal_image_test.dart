import 'package:bucketlist/widgets/universal_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
