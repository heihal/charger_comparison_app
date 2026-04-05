import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettingsProvider extends ChangeNotifier {
  static const String _themeModeKey = 'app.themeMode';
  static const String _languageKey = 'app.language';
  static const String _mapThemeKey = 'app.mapTheme';

  ThemeMode _themeMode = ThemeMode.system;
  String _languageCode = 'system'; // system | fi | en
  String _mapTheme = 'standard'; // standard | light | dark
  bool _initialized = false;

  ThemeMode get themeMode => _themeMode;
  String get languageCode => _languageCode;
  String get mapTheme => _mapTheme;
  bool get initialized => _initialized;

  Locale? get locale {
    if (_languageCode == 'system') {
      return null;
    }
    return Locale(_languageCode);
  }

  String get effectiveLanguageCode {
    if (_languageCode == 'system') {
      return 'en';
    }
    return _languageCode;
  }

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final themeModeString = prefs.getString(_themeModeKey);
    final language = prefs.getString(_languageKey);
    final mapTheme = prefs.getString(_mapThemeKey);

    if (themeModeString != null) {
      _themeMode = _parseThemeMode(themeModeString);
    }
    if (language != null) {
      _languageCode = language;
    }
    if (mapTheme != null) {
      _mapTheme = mapTheme;
    }

    _initialized = true;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode themeMode) async {
    _themeMode = themeMode;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeModeKey, _themeMode.name);
  }

  Future<void> setLanguageCode(String languageCode) async {
    _languageCode = languageCode;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_languageKey, languageCode);
  }

  Future<void> setMapTheme(String mapTheme) async {
    _mapTheme = mapTheme;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_mapThemeKey, mapTheme);
  }

  ThemeMode _parseThemeMode(String value) {
    switch (value) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }
}
