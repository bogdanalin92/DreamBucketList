import 'package:bucketlist/utils/theme.dart';
import 'package:bucketlist/widgets/native_ad_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('themeOptions use the Horizon ad card and keep extras', () {
    final light = NativeAdWidget.themeOptions(AppTheme.lightTheme, {
      'listTileStyle': true,
    });
    final dark = NativeAdWidget.themeOptions(AppTheme.darkTheme);
    expect(light['isDark'], false);
    expect(dark['isDark'], true);
    expect(light['listTileStyle'], true);
    expect(light['background'], DreamPalette.light.adCard.toARGB32());
    expect(dark['background'], DreamPalette.dark.adCard.toARGB32());
    for (final k in ['background', 'onBackground', 'muted']) {
      expect(light[k], isA<int>());
      expect(light[k], isNot(dark[k]), reason: k);
    }
    // The call-to-action is the filled Lake button in both themes.
    expect(light['accent'], dark['accent']);
  });

  test('themeOptions fall back to the palette without the extension', () {
    final o = NativeAdWidget.themeOptions(
      ThemeData(brightness: Brightness.dark),
    );
    expect(o['background'], DreamPalette.dark.adCard.toARGB32());
  });
}
