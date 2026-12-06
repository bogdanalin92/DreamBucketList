import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bucketlist/widgets/native_ad_widget.dart';

void main() {
  test('themeOptions differ between light and dark and keep extras', () {
    final light = NativeAdWidget.themeOptions(
      ColorScheme.fromSeed(seedColor: Colors.teal),
      {'listTileStyle': true},
    );
    final dark = NativeAdWidget.themeOptions(
      ColorScheme.fromSeed(seedColor: Colors.teal, brightness: Brightness.dark),
    );
    expect(light['isDark'], false);
    expect(dark['isDark'], true);
    expect(light['listTileStyle'], true);
    for (final k in ['background', 'onBackground', 'accent', 'onAccent']) {
      expect(light[k], isA<int>());
      expect(light[k], isNot(dark[k]), reason: k);
    }
  });
}
