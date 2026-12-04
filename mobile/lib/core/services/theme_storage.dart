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
      'dark' => ThemeMode.dark,
      _ => ThemeMode.light,
    };
  }

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    final value = mode == ThemeMode.dark ? 'dark' : 'light';
    await prefs.setString(_key, value);
  }
}

/// In-memory [ThemeStorage] for isolated unit and widget tests.
class InMemoryThemeStorage implements ThemeStorage {
  InMemoryThemeStorage([ThemeMode mode = ThemeMode.light])
      : _mode = mode == ThemeMode.dark ? ThemeMode.dark : ThemeMode.light;

  ThemeMode _mode;

  @override
  Future<ThemeMode> loadThemeMode() async => _mode;

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    _mode = mode == ThemeMode.dark ? ThemeMode.dark : ThemeMode.light;
  }
}
