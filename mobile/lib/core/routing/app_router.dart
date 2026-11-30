import 'package:go_router/go_router.dart';
import '../../app/app_state.dart';
import '../../features/authentication/presentation/login_screen.dart';
import '../../features/authentication/presentation/register_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/language_selection/presentation/language_selection_screen.dart';
import '../../features/onboarding/presentation/welcome_screen.dart';

/// Named route paths for Phase 1.
abstract final class AppRoutes {
  static const String welcome = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String language = '/language';
  static const String home = '/home';
}

/// Builds the application [GoRouter] with clean back-navigation support.
GoRouter createAppRouter(AppState appState, {String initialLocation = AppRoutes.welcome}) {
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: appState,
    routes: [
      GoRoute(
        path: AppRoutes.welcome,
        name: 'welcome',
        builder: (context, state) => WelcomeScreen(appState: appState),
      ),
      GoRoute(
        path: AppRoutes.login,
        name: 'login',
        builder: (context, state) => LoginScreen(appState: appState),
      ),
      GoRoute(
        path: AppRoutes.register,
        name: 'register',
        builder: (context, state) => RegisterScreen(appState: appState),
      ),
      GoRoute(
        path: AppRoutes.language,
        name: 'language',
        builder: (context, state) {
          final isOnboarding = state.uri.queryParameters['flow'] == 'onboarding';
          return LanguageSelectionScreen(
            appState: appState,
            isOnboardingFlow: isOnboarding,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.home,
        name: 'home',
        builder: (context, state) => HomeScreen(appState: appState),
      ),
    ],
  );
}
