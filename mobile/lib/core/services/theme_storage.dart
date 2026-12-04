import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistence interface for the user's selected [ThemeMode] and preferences.
abstract class ThemeStorage {
  Future<ThemeMode> loadThemeMode();
  Future<void> saveThemeMode(ThemeMode mode);

  Future<bool> loadReactionSoundsEnabled() async => true;
  Future<void> saveReactionSoundsEnabled(bool enabled) async {}
}

/// Persists [ThemeMode] and app preferences using [SharedPreferences] across restarts.
class SharedPrefsThemeStorage implements ThemeStorage {
  static const String _key = 'familytalk_theme_mode';
  static const String _reactionSoundsKey = 'familytalk_reaction_sounds_enabled';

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

  @override
  Future<bool> loadReactionSoundsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_reactionSoundsKey) ?? true;
  }

  @override
  Future<void> saveReactionSoundsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_reactionSoundsKey, enabled);
  }
}

/// In-memory [ThemeStorage] for isolated unit and widget tests.
class InMemoryThemeStorage implements ThemeStorage {
  InMemoryThemeStorage([
    ThemeMode mode = ThemeMode.light,
    this._reactionSoundsEnabled = true,
  ]) : _mode = mode == ThemeMode.dark ? ThemeMode.dark : ThemeMode.light;

  ThemeMode _mode;
  bool _reactionSoundsEnabled;

  @override
  Future<ThemeMode> loadThemeMode() async => _mode;

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    _mode = mode == ThemeMode.dark ? ThemeMode.dark : ThemeMode.light;
  }

  @override
  Future<bool> loadReactionSoundsEnabled() async => _reactionSoundsEnabled;

  @override
  Future<void> saveReactionSoundsEnabled(bool enabled) async {
    _reactionSoundsEnabled = enabled;
  }
}
