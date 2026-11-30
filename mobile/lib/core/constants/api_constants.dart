/// API configuration constants.
///
/// Override at build/run time with:
/// `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api`
abstract final class ApiConstants {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000/api',
  );

  static const Duration requestTimeout = Duration(seconds: 12);
}
