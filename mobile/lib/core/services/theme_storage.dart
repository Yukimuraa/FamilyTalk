import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistence interface for the user's selected [ThemeMode].
abstract class ThemeStorage {
  Future<ThemeMode> loadThemeMode();
  Future<void> saveThemeMode(ThemeMode mode);
}

/// Persists [ThemeMode] using [SharedPreferences] across app restarts.
class SharedPrefsThemeStorage implements ThemeStorage {
  static const String _key = 'familytalk_theme_mode';

  @override
  Future<ThemeMode> loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    return switch (prefs.getString(_key)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString(_key, value);
  }
}

/// In-memory [ThemeStorage] for isolated unit and widget tests.
class InMemoryThemeStorage implements ThemeStorage {
  InMemoryThemeStorage([this._mode = ThemeMode.system]);

  ThemeMode _mode;

  @override
  Future<ThemeMode> loadThemeMode() async => _mode;

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    _mode = mode;
  }
}
