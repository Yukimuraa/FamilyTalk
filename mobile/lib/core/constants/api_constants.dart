import 'package:flutter/foundation.dart';

/// API configuration constants.
///
/// Override at build/run time with:
/// `flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000/api`
abstract final class ApiConstants {
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) {
      return _envBaseUrl;
    }
    return kIsWeb ? 'http://127.0.0.1:8000/api' : 'http://10.0.2.2:8000/api';
  }

  static const Duration requestTimeout = Duration(seconds: 12);
}
