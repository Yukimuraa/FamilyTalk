import 'dart:async';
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
      'New Password validates inputs, toggles visibility, prevents duplicate submits, sends exact JSON, and completes in Light & Dark themes',
      (tester) async {
    var resetCalls = 0;
    Map<String, dynamic>? capturedBody;
    Completer<http.Response>? pendingResponse;

    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/reset-password') &&
          request.method == 'POST') {
        resetCalls += 1;
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        if (pendingResponse != null) {
          return pendingResponse.future;
        }
        return http.Response(
          jsonEncode({
            'message':
                'Your password has been reset. Please sign in with your new password.',
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      resetCalls = 0;
      capturedBody = null;
      pendingResponse = Completer<http.Response>();

      final appState = createState(client, mode: mode);
      await appState.loadSavedTheme();

      await tester.pumpWidget(
        FamilyTalkApp(
          key: ValueKey(mode),
          appState: appState,
          initialLocation:
              '${AppRoutes.resetPassword}?token=tok-secret-123&email=maria%40example.com',
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Create new password'), findsOneWidget);
      expect(
        find.text('Choose a strong password for your FamilyTalk account.'),
        findsOneWidget,
      );
      expect(find.textContaining('tok-secret-123'), findsNothing);

      // Empty password validation
      await tester.tap(find.text('Reset Password'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a new password.'), findsOneWidget);
      expect(find.text('Please confirm your new password.'), findsOneWidget);
      expect(resetCalls, 0);

      // Short password validation (< 8 characters)
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'short7');
      await tester.enterText(fields.at(1), 'short7');
      await tester.tap(find.text('Reset Password'));
      await tester.pumpAndSettle();
      expect(
        find.text('Password must be at least 8 characters.'),
        findsOneWidget,
      );
      expect(resetCalls, 0);

      // Mismatch validation
      await tester.enterText(fields.at(0), 'newpassword123');
      await tester.enterText(fields.at(1), 'different123');
      await tester.tap(find.text('Reset Password'));
      await tester.pumpAndSettle();
      expect(find.text('Passwords do not match.'), findsOneWidget);
      expect(resetCalls, 0);

      // Password visibility toggles
      final editable1 = tester.widget<EditableText>(
        find.descendant(of: fields.at(0), matching: find.byType(EditableText)),
      );
      expect(editable1.obscureText, isTrue);
      await tester.tap(find.byTooltip('Show password').first);
      await tester.pump();
      final editable1Shown = tester.widget<EditableText>(
        find.descendant(of: fields.at(0), matching: find.byType(EditableText)),
      );
      expect(editable1Shown.obscureText, isFalse);

      // Valid submission + duplicate submit guard
      await tester.enterText(fields.at(1), 'newpassword123');
      await tester.tap(find.text('Reset Password'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      await tester.pump();

      expect(resetCalls, 1);
      expect(capturedBody, {
        'email': 'maria@example.com',
        'token': 'tok-secret-123',
        'password': 'newpassword123',
        'password_confirmation': 'newpassword123',
      });

      pendingResponse.complete(
        http.Response(
          jsonEncode({
            'message':
                'Your password has been reset. Please sign in with your new password.',
          }),
          200,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Password updated!'), findsOneWidget);
      expect(
        find.text(
          'Your FamilyTalk password has been successfully changed. You can now sign in using your new password.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('tok-secret-123'), findsNothing);
      expect(appState.isAuthenticated, isFalse);

      await tester.tap(find.text('Continue to Login'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome back'), findsOneWidget);
    }
  });

  testWidgets('Missing reset arguments show Invalid reset link state',
      (tester) async {
    final appState = createState(MockClient((_) async => http.Response('{}', 404)));

    await tester.pumpWidget(
      MaterialApp(
        home: NewPasswordScreen(appState: appState, args: null),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Invalid reset link'), findsOneWidget);
    expect(find.text('Request a New Link'), findsOneWidget);
  });

  testWidgets('Invalid, expired, rate-limited (429), and network errors are handled cleanly',
      (tester) async {
    var mode = 'invalid_token';
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/reset-password')) {
        if (mode == 'invalid_token') {
          return http.Response(
            jsonEncode({
              'message': 'This password reset token is invalid.',
              'errors': {
                'token': ['This password reset token is invalid.'],
              },
            }),
            422,
          );
        }
        if (mode == 'rate_limit') {
          return http.Response(
            jsonEncode({'message': 'Too Many Attempts.'}),
            429,
          );
        }
        throw http.ClientException('Network unreachable');
      }
      return http.Response('{}', 404);
    });

    // 1. Invalid / expired token -> Reset link expired or invalid -> Request a New Link
    final appState1 = createState(client);
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState1,
        initialLocation:
            '${AppRoutes.resetPassword}?token=expired-tok&email=maria%40example.com',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    var fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'newpassword123');
    await tester.enterText(fields.at(1), 'newpassword123');
    await tester.tap(find.text('Reset Password'));
    await tester.pumpAndSettle();

    expect(find.text('Reset link expired or invalid'), findsOneWidget);
    expect(
      find.text(
        'This password reset link is no longer valid. Request a new password reset link to continue.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Request a New Link'));
    await tester.pumpAndSettle();
    expect(find.text('Send Reset Link'), findsOneWidget);

    // 2. Rate limit (429)
    mode = 'rate_limit';
    await tester.pumpWidget(
      FamilyTalkApp(
        key: const ValueKey('rate_limit'),
        appState: createState(client),
        initialLocation:
            '${AppRoutes.resetPassword}?token=tok-2&email=maria%40example.com',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'newpassword123');
    await tester.enterText(fields.at(1), 'newpassword123');
    await tester.tap(find.text('Reset Password'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Too many password reset attempts. Please wait a minute and try again.',
      ),
      findsOneWidget,
    );

    // 3. Network failure
    mode = 'network';
    await tester.tap(find.text('Reset Password'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not connect to the FamilyTalk server.'),
      findsOneWidget,
    );
  });
}
