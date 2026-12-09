import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The user's theme choice: follow the phone, or always light or dark.
class ThemeProvider extends ChangeNotifier {
  static const String modeKey = 'themeMode';
  // Written by 1.0.1 and earlier; read once to carry the choice over.
  static const String legacyDarkKey = 'isDarkMode';

  final SharedPreferences _prefs;
  ThemeMode _mode;

  ThemeProvider._(this._prefs, this._mode);

  /// Fresh installs follow the phone. Users updating from a version without
  /// the system option keep what they saw: their saved dark/light choice, or
  /// light when they never chose but already have dreams. The result is
  /// saved, so adding dreams later never flips a fresh install to light.
  static Future<ThemeProvider> load(
    SharedPreferences prefs, {
    required bool hasLocalData,
  }) async {
    final saved = ThemeMode.values.asNameMap()[prefs.getString(modeKey)];
    if (saved != null) return ThemeProvider._(prefs, saved);

    final legacyDark = prefs.getBool(legacyDarkKey);
    final mode =
        legacyDark != null
            ? (legacyDark ? ThemeMode.dark : ThemeMode.light)
            : (hasLocalData ? ThemeMode.light : ThemeMode.system);
    try {
      await prefs.setString(modeKey, mode.name);
    } catch (_) {
      // Not saved: the same choice is derived again next launch.
    }
    return ThemeProvider._(prefs, mode);
  }

  ThemeMode get themeMode => _mode;

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    await _prefs.setString(modeKey, mode.name);
  }
}
