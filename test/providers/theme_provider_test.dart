import 'package:bucketlist/providers/theme_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<(ThemeProvider, SharedPreferences)> load(
    Map<String, Object> stored, {
    bool hasLocalData = false,
  }) async {
    SharedPreferences.setMockInitialValues(stored);
    final prefs = await SharedPreferences.getInstance();
    return (await ThemeProvider.load(prefs, hasLocalData: hasLocalData), prefs);
  }

  test('a fresh install follows the phone', () async {
    final (theme, _) = await load({});
    expect(theme.themeMode, ThemeMode.system);
  });

  test('an existing user with dreams and no choice keeps light', () async {
    final (theme, _) = await load({}, hasLocalData: true);
    expect(theme.themeMode, ThemeMode.light);
  });

  test('the old dark/light switch carries over', () async {
    expect((await load({'isDarkMode': true})).$1.themeMode, ThemeMode.dark);
    expect(
      (await load({'isDarkMode': false}, hasLocalData: false)).$1.themeMode,
      ThemeMode.light,
    );
  });

  test('a saved choice wins over the legacy key and local data', () async {
    final (theme, _) = await load({
      'themeMode': 'system',
      'isDarkMode': true,
    }, hasLocalData: true);
    expect(theme.themeMode, ThemeMode.system);
  });

  test('a fresh install stays on system after it gets dreams', () async {
    final (_, prefs) = await load({});
    final again = await ThemeProvider.load(prefs, hasLocalData: true);
    expect(again.themeMode, ThemeMode.system);
  });

  test('setThemeMode notifies and persists', () async {
    final (theme, prefs) = await load({});
    var notified = 0;
    theme.addListener(() => notified++);
    await theme.setThemeMode(ThemeMode.dark);
    await theme.setThemeMode(ThemeMode.dark); // unchanged: no second notify
    expect(notified, 1);
    expect(prefs.getString('themeMode'), 'dark');
  });
}
