import 'dart:typed_data';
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
    this.avatarUrl,
    this.pendingEmail,
    this.showActiveStatus = true,
  });

  final String token;
  final int userId;
  final String name;
  final String email;
  final AppLanguage preferredLanguage;
  final String? avatarUrl;
  final String? pendingEmail;
  final bool showActiveStatus;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>? ?? const {};
    return AuthSession.fromUserMap(
      token: json['token']?.toString() ?? '',
      user: user,
    );
  }

  factory AuthSession.fromUserMap({
    required String token,
    required Map<String, dynamic> user,
  }) {
    final rawAvatar = user['avatar_url']?.toString().trim();
    final rawPending = user['pending_email']?.toString().trim();
    return AuthSession(
      token: token,
      userId: (user['id'] as num?)?.toInt() ?? 0,
      name: user['name']?.toString() ?? '',
      email: user['email']?.toString() ?? '',
      preferredLanguage: AppLanguage.fromCode(
        user['preferred_language']?.toString(),
      ),
      avatarUrl: rawAvatar == null || rawAvatar.isEmpty ? null : rawAvatar,
      pendingEmail: rawPending == null || rawPending.isEmpty ? null : rawPending,
      showActiveStatus: user['show_active_status'] != false,
    );
  }

  AuthSession copyWith({
    String? token,
    int? userId,
    String? name,
    String? email,
    AppLanguage? preferredLanguage,
    String? avatarUrl,
    bool clearAvatarUrl = false,
    String? pendingEmail,
    bool clearPendingEmail = false,
    bool? showActiveStatus,
  }) {
    return AuthSession(
      token: token ?? this.token,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      email: email ?? this.email,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      avatarUrl: clearAvatarUrl ? null : (avatarUrl ?? this.avatarUrl),
      pendingEmail:
          clearPendingEmail ? null : (pendingEmail ?? this.pendingEmail),
      showActiveStatus: showActiveStatus ?? this.showActiveStatus,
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

  Future<String> register({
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
        'email': email.trim().toLowerCase(),
        'password': password,
        'password_confirmation': passwordConfirmation,
        'preferred_language': preferredLanguage.code,
        'device_name': 'mobile_app',
      },
    );
    final user = data['user'] as Map<String, dynamic>? ?? const {};
    return user['email']?.toString() ?? email.trim().toLowerCase();
  }

  Future<String> verifyEmail({
    required String id,
    required String hash,
    required String expires,
    required String signature,
  }) async {
    final data = await _api.post(
      '/email/verify',
      body: {
        'id': int.tryParse(id) ?? id,
        'hash': hash,
        'expires': int.tryParse(expires) ?? expires,
        'signature': signature,
      },
    );
    return data['message']?.toString() ??
        'Your email address has been verified. You can now log in.';
  }

  Future<String> resendVerification({required String email}) async {
    final data = await _api.post(
      '/email/verification-resend',
      body: {'email': email.trim().toLowerCase()},
    );
    return data['message']?.toString() ??
        'If an unverified account exists for this email address, a verification email has been sent.';
  }

  Future<bool> checkVerificationStatus({required String email}) async {
    final data = await _api.post(
      '/email/verification-status',
      body: {'email': email.trim().toLowerCase()},
    );
    return data['verified'] == true;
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

  Future<AuthSession> updateProfileName({
    required String token,
    required String name,
  }) async {
    final data = await _api.patch(
      '/user/profile',
      token: token,
      body: {'name': name.trim()},
    );
    final user = data['user'] as Map<String, dynamic>? ?? const {};
    return AuthSession.fromUserMap(token: token, user: user);
  }

  Future<AuthSession> uploadAvatar({
    required String token,
    required Uint8List bytes,
    required String filename,
    required String mimeType,
  }) async {
    final data = await _api.postMultipart(
      '/user/avatar',
      fieldName: 'avatar',
      bytes: bytes,
      filename: filename,
      mimeType: mimeType,
      token: token,
    );
    final user = data['user'] as Map<String, dynamic>? ?? const {};
    return AuthSession.fromUserMap(token: token, user: user);
  }

  Future<AuthSession> deleteAvatar({required String token}) async {
    final data = await _api.delete('/user/avatar', token: token);
    final user = data['user'] as Map<String, dynamic>? ?? const {};
    return AuthSession.fromUserMap(token: token, user: user);
  }

  Future<Uint8List> fetchAvatarBytes({
    required String token,
    required int userId,
  }) async {
    return _api.getBytes('/users/$userId/avatar', token: token);
  }

  Future<AuthSession> requestEmailChange({
    required String token,
    required String email,
    required String currentPassword,
  }) async {
    final data = await _api.post(
      '/user/email-change',
      token: token,
      body: {
        'email': email.trim(),
        'current_password': currentPassword,
      },
    );
    final user = data['user'] as Map<String, dynamic>? ?? const {};
    return AuthSession.fromUserMap(token: token, user: user);
  }

  Future<AuthSession> verifyEmailChange({
    required String token,
    required String code,
  }) async {
    final data = await _api.post(
      '/user/email-change/verify',
      token: token,
      body: {'code': code.trim()},
    );
    final user = data['user'] as Map<String, dynamic>? ?? const {};
    return AuthSession.fromUserMap(token: token, user: user);
  }

  Future<void> logout({required String token}) async {
    await _api.post('/logout', token: token);
  }

  Future<String> requestPasswordReset({required String email}) async {
    final data = await _api.post(
      '/forgot-password',
      body: {'email': email.trim()},
    );
    return data['message']?.toString() ??
        'If an account exists for this email address, a password reset link will be sent.';
  }

  Future<String> resetPassword({
    required String email,
    required String token,
    required String password,
    required String passwordConfirmation,
  }) async {
    final data = await _api.post(
      '/reset-password',
      body: {
        'email': email.trim(),
        'token': token,
        'password': password,
        'password_confirmation': passwordConfirmation,
      },
    );
    return data['message']?.toString() ??
        'Your password has been reset. Please sign in with your new password.';
  }
}
