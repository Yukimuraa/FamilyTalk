import 'dart:async';
import 'dart:convert';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/routing/app_router.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/family_groups/data/family_group_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  AppState createState(MockClient client, {ThemeMode mode = ThemeMode.light}) {
    final api = ApiClient(httpClient: client);
    return AppState(
      authRepository: AuthRepository(apiClient: api),
      familyGroupRepository: FamilyGroupRepository(apiClient: api),
      conversationRepository: ConversationRepository(apiClient: api),
      themeStorage: InMemoryThemeStorage(mode),
    );
  }

  testWidgets(
      'Login navigates to Forgot Password, validates email, prevents duplicate submits, and shows neutral confirmation in Light and Dark themes',
      (tester) async {
    var requestCount = 0;
    String? sentEmail;
    Completer<http.Response>? pendingResponse;

    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/forgot-password') &&
          request.method == 'POST') {
        requestCount += 1;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        sentEmail = body['email']?.toString();
        if (pendingResponse != null) {
          return pendingResponse.future;
        }
        return http.Response(
          jsonEncode({
            'message':
                'If an account exists for this email address, a password reset link will be sent.',
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      requestCount = 0;
      sentEmail = null;
      pendingResponse = Completer<http.Response>();

      final appState = createState(client, mode: mode);
      await appState.loadSavedTheme();

      await tester.pumpWidget(
        FamilyTalkApp(
          appState: appState,
          initialLocation: AppRoutes.login,
        ),
      );
      await tester.pumpAndSettle();

      // Link is visible on Login
      expect(find.text('Forgot password?'), findsOneWidget);

      // Tapping it opens Forgot Password
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();

      expect(find.text('Forgot password?'), findsOneWidget);
      expect(
        find.text(
          "Don't worry. Enter your email address and we'll send you a link to reset your password.",
        ),
        findsOneWidget,
      );

      // Empty email validation
      await tester.tap(find.text('Send Reset Link'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter your email address.'), findsOneWidget);
      expect(requestCount, 0);

      // Invalid email validation
      await tester.enterText(find.byType(TextFormField), 'invalid-email');
      await tester.tap(find.text('Send Reset Link'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a valid email address.'), findsOneWidget);
      expect(requestCount, 0);

      // Valid email submission -> loading state prevents duplicate submissions
      await tester.enterText(find.byType(TextFormField), 'maria@example.com');
      await tester.tap(find.text('Send Reset Link'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // Second tap while loading should not trigger another API call
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(requestCount, 1);
      expect(sentEmail, 'maria@example.com');

      // Complete API response -> neutral confirmation shown, user NOT logged in
      pendingResponse.complete(
        http.Response(
          jsonEncode({
            'message':
                'If an account exists for this email address, a password reset link will be sent.',
          }),
          200,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Check your email'), findsOneWidget);
      expect(
        find.text(
          "If an account exists for this email address, you'll receive a password reset link shortly.",
        ),
        findsOneWidget,
      );
      expect(find.text('maria@example.com'), findsOneWidget);
      expect(appState.isAuthenticated, isFalse);

      // Back to Login navigation from success state
      await tester.tap(find.text('Back to Login'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome back'), findsOneWidget);
    }
  });

  testWidgets('Forgot Password handles network failure with friendly error and allows Back to Login',
      (tester) async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/forgot-password')) {
        throw http.ClientException('Network unreachable');
      }
      return http.Response('{}', 404);
    });

    final appState = createState(client);
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.forgotPassword,
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), 'maria@example.com');
    await tester.tap(find.text('Send Reset Link'));
    await tester.pumpAndSettle();

    expect(
      find.text('Could not connect to the FamilyTalk server.'),
      findsOneWidget,
    );
    expect(find.text('Check your email'), findsNothing);

    await tester.tap(find.text('Back to Login'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
  });
}
