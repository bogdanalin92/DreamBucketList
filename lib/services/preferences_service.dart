import 'package:shared_preferences/shared_preferences.dart';

class PreferencesService {
  static const String _photoConsentKey = 'photo_consent';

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
  }

  bool getPhotoConsent() {
    return _prefs.getBool(_photoConsentKey) ?? false;
  }

  Future<void> setPhotoConsent(bool value) async {
    await _prefs.setBool(_photoConsentKey, value);
  }
}
