import 'dart:convert';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/routing/app_router.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/authentication/presentation/new_password_screen.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/family_groups/data/family_group_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  AppState createState({MockClient? client, ThemeMode mode = ThemeMode.light}) {
    final mockClient = client ?? MockClient((_) async => http.Response('{}', 404));
    final api = ApiClient(httpClient: mockClient);
    return AppState(
      authRepository: AuthRepository(apiClient: api),
      familyGroupRepository: FamilyGroupRepository(apiClient: api),
      conversationRepository: ConversationRepository(apiClient: api),
      themeStorage: InMemoryThemeStorage(mode),
    );
  }

  testWidgets(
      'Direct navigation to /reset-password parses URL-encoded params, hides secrets, and passes args to Continue in Light & Dark themes',
      (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final appState = createState(mode: mode);
      await appState.loadSavedTheme();

      await tester.pumpWidget(
        FamilyTalkApp(
          key: ValueKey(mode),
          appState: appState,
          initialLocation:
              '${AppRoutes.resetPassword}?token=secret-tok-999&email=user%2Btest%40example.com',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Reset your password'), findsOneWidget);
      expect(
        find.text(
          'Your password reset link is ready. Continue to create a new password.',
        ),
        findsOneWidget,
      );
      expect(find.text('Continue'), findsOneWidget);

      // Token and email must NOT be visibly displayed
      expect(find.textContaining('secret-tok-999'), findsNothing);
      expect(find.textContaining('user+test@example.com'), findsNothing);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      final newPasswordScreen = tester.widget<NewPasswordScreen>(
        find.byType(NewPasswordScreen),
      );
      expect(newPasswordScreen.args, isNotNull);
      expect(newPasswordScreen.args!.token, 'secret-tok-999');
      expect(newPasswordScreen.args!.email, 'user+test@example.com');
      expect(find.text('Create new password'), findsOneWidget);
      expect(find.textContaining('secret-tok-999'), findsNothing);
    }
  });

  testWidgets(
      'Missing or empty token/email shows Invalid reset link and Request a New Link navigates to Forgot Password',
      (tester) async {
    for (final badRoute in [
      AppRoutes.resetPassword,
      '${AppRoutes.resetPassword}?email=user@example.com',
      '${AppRoutes.resetPassword}?token=abc123',
      '${AppRoutes.resetPassword}?token=&email=',
    ]) {
      final appState = createState();
      await tester.pumpWidget(
        FamilyTalkApp(
          key: ValueKey(badRoute),
          appState: appState,
          initialLocation: badRoute,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Invalid reset link'), findsOneWidget);
      expect(
        find.text(
          'This password reset link is incomplete or invalid. Request a new password reset link to continue.',
        ),
        findsOneWidget,
      );
      expect(find.text('Continue'), findsNothing);

      await tester.tap(find.text('Request a New Link'));
      await tester.pumpAndSettle();
      expect(find.text('Forgot password?'), findsOneWidget);
      expect(find.text('Send Reset Link'), findsOneWidget);
    }
  });

  testWidgets('Authenticated users opening /reset-password are not redirected to /home',
      (tester) async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/login')) {
        return http.Response(
          jsonEncode({
            'token': 'tok-auth',
            'user': {
              'id': 1,
              'name': 'Maria Santos',
              'email': 'maria@example.com',
              'preferred_language': 'en',
            },
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    final appState = createState(client: client);
    await appState.signIn(
      email: 'maria@example.com',
      password: 'password123',
    );
    expect(appState.isAuthenticated, isTrue);

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation:
            '${AppRoutes.resetPassword}?token=abc123&email=maria%40example.com',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Reset your password'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.text('Messages'), findsNothing);
  });
}
