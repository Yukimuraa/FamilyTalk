import '../../../core/constants/app_languages.dart';
import '../../../core/services/api_client.dart';

/// Authenticated user session returned by the Laravel Sanctum API.
class AuthSession {
  const AuthSession({
    required this.token,
    required this.userId,
    required this.name,
    required this.email,
    required this.preferredLanguage,
  });

  final String token;
  final int userId;
  final String name;
  final String email;
  final AppLanguage preferredLanguage;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>? ?? const {};
    return AuthSession(
      token: json['token']?.toString() ?? '',
      userId: (user['id'] as num?)?.toInt() ?? 0,
      name: user['name']?.toString() ?? '',
      email: user['email']?.toString() ?? '',
      preferredLanguage: AppLanguage.fromCode(
        user['preferred_language']?.toString(),
      ),
    );
  }
}

/// Repository for Phase 1 authentication and language preference endpoints.
class AuthRepository {
  AuthRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  Future<AuthSession> login({
    required String email,
    required String password,
    bool rememberMe = false,
  }) async {
    final data = await _api.post(
      '/login',
      body: {
        'email': email.trim(),
        'password': password,
        'remember': rememberMe,
        'device_name': 'mobile_app',
      },
    );
    return AuthSession.fromJson(data);
  }

  Future<AuthSession> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
    required AppLanguage preferredLanguage,
  }) async {
    final data = await _api.post(
      '/register',
      body: {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
        'password_confirmation': passwordConfirmation,
        'preferred_language': preferredLanguage.code,
        'device_name': 'mobile_app',
      },
    );
    return AuthSession.fromJson(data);
  }

  Future<AppLanguage> updateLanguage({
    required String token,
    required AppLanguage language,
  }) async {
    final data = await _api.patch(
      '/user/language',
      token: token,
      body: {'preferred_language': language.code},
    );
    final user = data['user'] as Map<String, dynamic>? ?? const {};
    return AppLanguage.fromCode(user['preferred_language']?.toString());
  }

  Future<void> logout({required String token}) async {
    await _api.post('/logout', token: token);
  }
}
