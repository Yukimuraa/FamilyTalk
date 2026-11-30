import 'package:flutter/foundation.dart';
import '../core/constants/app_languages.dart';
import '../features/authentication/data/auth_repository.dart';

/// Root application state coordinating authentication and language preferences.
class AppState extends ChangeNotifier {
  AppState({AuthRepository? authRepository})
      : _authRepository = authRepository ?? AuthRepository();

  final AuthRepository _authRepository;

  AuthSession? _session;
  AppLanguage _selectedLanguage = AppLanguage.english;
  bool _isBusy = false;

  AuthSession? get session => _session;
  bool get isAuthenticated => _session != null && _session!.token.isNotEmpty;
  AppLanguage get selectedLanguage => _selectedLanguage;
  bool get isBusy => _isBusy;
  String get userName => _session?.name ?? 'Family Member';

  Future<void> signIn({
    required String email,
    required String password,
    bool rememberMe = false,
  }) async {
    _setBusy(true);
    try {
      final result = await _authRepository.login(
        email: email,
        password: password,
        rememberMe: rememberMe,
      );
      _session = result;
      _selectedLanguage = result.preferredLanguage;
      notifyListeners();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    _setBusy(true);
    try {
      final result = await _authRepository.register(
        name: name,
        email: email,
        password: password,
        passwordConfirmation: passwordConfirmation,
        preferredLanguage: _selectedLanguage,
      );
      _session = result;
      _selectedLanguage = result.preferredLanguage;
      notifyListeners();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> selectLanguage(AppLanguage language) async {
    _selectedLanguage = language;
    notifyListeners();

    final currentSession = _session;
    if (currentSession == null || currentSession.token.isEmpty) {
      return;
    }

    _setBusy(true);
    try {
      final updated = await _authRepository.updateLanguage(
        token: currentSession.token,
        language: language,
      );
      _selectedLanguage = updated;
      _session = AuthSession(
        token: currentSession.token,
        userId: currentSession.userId,
        name: currentSession.name,
        email: currentSession.email,
        preferredLanguage: updated,
      );
      notifyListeners();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> signOut() async {
    final token = _session?.token;
    _setBusy(true);
    try {
      if (token != null && token.isNotEmpty) {
        await _authRepository.logout(token: token);
      }
    } finally {
      _session = null;
      _setBusy(false);
      notifyListeners();
    }
  }

  void _setBusy(bool value) {
    if (_isBusy == value) return;
    _isBusy = value;
    notifyListeners();
  }
}
