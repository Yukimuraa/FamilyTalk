import 'package:go_router/go_router.dart';
import '../../app/app_state.dart';
import '../../features/authentication/presentation/forgot_password_screen.dart';
import '../../features/authentication/presentation/login_screen.dart';
import '../../features/authentication/presentation/new_password_screen.dart';
import '../../features/authentication/presentation/register_screen.dart';
import '../../features/authentication/presentation/reset_password_link_screen.dart';
import '../../features/authentication/presentation/verify_email_screen.dart';
import '../../features/conversations/data/conversation_models.dart';
import '../../features/conversations/presentation/chat_screen.dart';
import '../../features/conversations/presentation/conversations_screen.dart';
import '../../features/family_groups/presentation/create_family_group_screen.dart';
import '../../features/family_groups/presentation/family_group_details_screen.dart';
import '../../features/family_groups/presentation/join_family_group_screen.dart';
import '../../features/friends/presentation/blocked_users_screen.dart';
import '../../features/friends/presentation/friends_screen.dart';
import '../../features/language_selection/presentation/language_selection_screen.dart';
import '../../features/onboarding/presentation/welcome_screen.dart';
import '../../features/profile/presentation/family_conversations_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../widgets/app_shell.dart';

/// Named route paths for FamilyTalk.
abstract final class AppRoutes {
  static const String welcome = '/';
  static const String login = '/login';
  static const String forgotPassword = '/forgot-password';
  static const String resetPassword = '/reset-password';
  static const String newPassword = '/reset-password/new';
  static const String verifyEmail = '/verify-email';
  static const String register = '/register';
  static const String language = '/language';
  static const String home = '/home';
  static const String profile = '/profile';
  static const String familyConversations = '/profile/family-conversations';
  static const String settings = '/settings';
  static const String createGroup = '/groups/create';
  static const String joinGroup = '/groups/join';
  static const String friends = '/friends';
  static const String blockedUsers = '/friends/blocked';
}

/// Builds the application [GoRouter] with bottom navigation shell and auth guards.
GoRouter createAppRouter(
  AppState appState, {
  String initialLocation = AppRoutes.welcome,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: appState,
    redirect: (context, state) {
      final path = state.uri.path;
      final isResetFlowRoute = path == AppRoutes.resetPassword ||
          path == AppRoutes.newPassword ||
          path == AppRoutes.verifyEmail;
      final isPublicRoute = path == AppRoutes.welcome ||
          path == AppRoutes.login ||
          path == AppRoutes.forgotPassword ||
          path == AppRoutes.register ||
          path == AppRoutes.language;

      if (!appState.isAuthenticated && !isPublicRoute && !isResetFlowRoute) {
        return AppRoutes.welcome;
      }

      if (appState.isAuthenticated &&
          !isResetFlowRoute &&
          (path == AppRoutes.welcome ||
              path == AppRoutes.login ||
              path == AppRoutes.forgotPassword ||
              path == AppRoutes.register)) {
        return AppRoutes.home;
      }

      return null;
    },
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
        path: AppRoutes.forgotPassword,
        name: 'forgot_password',
        builder: (context, state) => ForgotPasswordScreen(appState: appState),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        name: 'reset_password',
        builder: (context, state) => ResetPasswordLinkScreen(
          token: state.uri.queryParameters['token'],
          email: state.uri.queryParameters['email'],
        ),
      ),
      GoRoute(
        path: AppRoutes.newPassword,
        name: 'new_password',
        builder: (context, state) {
          final args = state.extra is ResetPasswordLinkArgs
              ? state.extra as ResetPasswordLinkArgs
              : null;
          return NewPasswordScreen(
            appState: appState,
            args: args,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.register,
        name: 'register',
        builder: (context, state) => RegisterScreen(appState: appState),
      ),
      GoRoute(
        path: AppRoutes.verifyEmail,
        name: 'verify_email',
        builder: (context, state) => VerifyEmailScreen(
          appState: appState,
          email: state.uri.queryParameters['email'],
          id: state.uri.queryParameters['id'],
          hash: state.uri.queryParameters['hash'],
          expires: state.uri.queryParameters['expires'],
          signature: state.uri.queryParameters['signature'],
        ),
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
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                name: 'home',
                builder: (context, state) =>
                    ConversationsScreen(appState: appState),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                name: 'profile',
                builder: (context, state) => ProfileScreen(appState: appState),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                name: 'settings',
                builder: (context, state) => SettingsScreen(appState: appState),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.createGroup,
        name: 'create_group',
        builder: (context, state) => CreateFamilyGroupScreen(appState: appState),
      ),
      GoRoute(
        path: AppRoutes.joinGroup,
        name: 'join_group',
        builder: (context, state) => JoinFamilyGroupScreen(appState: appState),
      ),
      GoRoute(
        path: AppRoutes.friends,
        name: 'friends',
        builder: (context, state) => FriendsScreen(appState: appState),
      ),
      GoRoute(
        path: AppRoutes.blockedUsers,
        name: 'blocked_users',
        builder: (context, state) => BlockedUsersScreen(appState: appState),
      ),
      GoRoute(
        path: AppRoutes.familyConversations,
        name: 'family_conversations',
        builder: (context, state) => FamilyConversationsScreen(
          appState: appState,
        ),
      ),
      GoRoute(
        path: '/groups/:id',
        name: 'group_details',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
          return FamilyGroupDetailsScreen(
            appState: appState,
            groupId: id,
          );
        },
      ),
      GoRoute(
        path: '/conversations/:id',
        name: 'chat',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
          final summary = state.extra is ConversationSummary
              ? state.extra as ConversationSummary
              : null;
          return ChatScreen(
            appState: appState,
            conversationId: id,
            initialSummary: summary,
          );
        },
      ),
    ],
  );
}
