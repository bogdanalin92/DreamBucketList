import 'package:bucketlist/utils/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (la > lb ? la + 0.05 : lb + 0.05) /
        (la > lb ? lb + 0.05 : la + 0.05);
  }

  for (final (name, theme) in [
    ('light', AppTheme.lightTheme),
    ('dark', AppTheme.darkTheme),
  ]) {
    test('$name: disabled filled button label is readable', () {
      final style = theme.elevatedButtonTheme.style!;
      const disabled = {WidgetState.disabled};
      final bg = style.backgroundColor!.resolve(disabled)!;
      final fg = style.foregroundColor!.resolve(disabled)!;
      expect(contrast(fg, bg), greaterThanOrEqualTo(4.5));
    });

    test('$name: the default avatar stands out from the page', () {
      expect(
        contrast(theme.primaryColor, theme.scaffoldBackgroundColor),
        greaterThanOrEqualTo(1.5),
      );
    });
  }
}
