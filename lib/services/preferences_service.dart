import 'package:shared_preferences/shared_preferences.dart';

import '../constants/units.dart';

class PreferencesService {
  /// Legacy consent: given when private dream photos always stayed on the
  /// device, so it only covers shared dreams.
  static const String _photoConsentKey = 'photo_consent';
  static const String _photoBackupConsentKey = 'photo_backup_consent';
  static const String _uploadedImagePrefix = 'uploaded_image_';
  static const String _defaultCurrencyKey = 'default_currency';

  static String? _defaultCurrency;

  /// The last currency the user picked: the unit of new dreams and of
  /// dreams saved before units existed. Read synchronously by screens, so
  /// main() loads it before the first frame.
  static String get defaultCurrency => _defaultCurrency ?? fallbackCurrency;

  static PreferencesService? _instance;
  late SharedPreferences _prefs;

  PreferencesService._();

  static Future<PreferencesService> getInstance() async {
    if (_instance == null) {
      _instance = PreferencesService._();
      await _instance!._init();
    }
    return _instance!;
  }

  Future<void> _init() async {
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs.getString(_defaultCurrencyKey);
    _defaultCurrency = isCurrencyCode(saved) ? saved : null;
  }

  Future<void> setDefaultCurrency(String code) async {
    if (!isCurrencyCode(code)) return;
    _defaultCurrency = code;
    await _prefs.setString(_defaultCurrencyKey, code);
  }

  bool getPhotoConsent() {
    return _prefs.getBool(_photoConsentKey) ?? false;
  }

  Future<void> setPhotoConsent(bool value) async {
    await _prefs.setBool(_photoConsentKey, value);
  }

  bool getPhotoBackupConsent() =>
      _prefs.getBool(_photoBackupConsentKey) ?? false;

  Future<void> setPhotoBackupConsent(bool value) =>
      _prefs.setBool(_photoBackupConsentKey, value);

  /// Version of the photo last uploaded for [itemId] (device-local only).
  String? getUploadedImageVersion(String itemId) =>
      _prefs.getString('$_uploadedImagePrefix$itemId');

  Future<void> setUploadedImageVersion(String itemId, String? version) =>
      version == null
          ? _prefs.remove('$_uploadedImagePrefix$itemId')
          : _prefs.setString('$_uploadedImagePrefix$itemId', version);
}
