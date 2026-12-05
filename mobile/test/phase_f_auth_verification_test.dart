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

  AppState createState(MockClient client) {
    final api = ApiClient(httpClient: client);
    return AppState(
      authRepository: AuthRepository(apiClient: api),
      familyGroupRepository: FamilyGroupRepository(apiClient: api),
      conversationRepository: ConversationRepository(apiClient: api),
      themeStorage: InMemoryThemeStorage(),
    );
  }

  testWidgets(
      'Registration displays duplicate email error, and new registration navigates to VerifyEmailScreen with masked email',
      (tester) async {
    var registerAttempts = 0;

    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/register') &&
          request.method == 'POST') {
        registerAttempts += 1;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['email'] == 'dup@example.com') {
          return http.Response(
            jsonEncode({
              'message': 'The email has already been taken.',
              'errors': {
                'email': [
                  'This email address is already registered. Please log in instead.',
                ],
              },
            }),
            422,
          );
        }
        return http.Response(
          jsonEncode({
            'message':
                'Verification email sent. Please verify your email address before logging in.',
            'email_verification_required': true,
            'user': {
              'id': 10,
              'name': 'Maria Santos',
              'email': body['email'],
              'email_verified': false,
              'preferred_language': 'en',
            },
          }),
          201,
        );
      }
      return http.Response('{}', 404);
    });

    final appState = createState(client);
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.register,
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Maria Santos');
    await tester.enterText(fields.at(1), 'DUP@example.com');
    await tester.enterText(fields.at(2), 'password123');
    await tester.enterText(fields.at(3), 'password123');
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();

    final submitFinder = find.widgetWithText(FilledButton, 'Create account');
    await tester.ensureVisible(submitFinder);
    await tester.tap(submitFinder);
    await tester.pumpAndSettle();

    expect(
      find.text('This email address is already registered. Please log in instead.'),
      findsOneWidget,
    );
    expect(appState.isAuthenticated, isFalse);

    // Register with a fresh email -> navigates to VerifyEmailScreen
    await tester.enterText(fields.at(1), 'Maria.New@Example.com');
    await tester.ensureVisible(submitFinder);
    await tester.tap(submitFinder);
    await tester.pumpAndSettle();

    expect(registerAttempts, 2);
    expect(appState.isAuthenticated, isFalse);
    expect(find.text('Verify your email'), findsOneWidget);
    expect(find.textContaining('ma***@example.com'), findsOneWidget);
    expect(find.text("I've verified my email"), findsOneWidget);
    expect(find.text('Resend email'), findsOneWidget);
  });

  testWidgets(
      'Login blocks unverified accounts with Resend action, and VerifyEmailScreen handles link, status check, and resend',
      (tester) async {
    var verified = false;
    var resendCount = 0;

    final client = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/api/login') && request.method == 'POST') {
        if (!verified) {
          return http.Response(
            jsonEncode({
              'message': 'Please verify your email address before logging in.',
              'code': 'email_not_verified',
              'email_verification_required': true,
            }),
            403,
          );
        }
        return http.Response(
          jsonEncode({
            'token': 'tok-verified',
            'user': {
              'id': 1,
              'name': 'Maria Santos',
              'email': 'maria@example.com',
              'email_verified': true,
              'preferred_language': 'en',
            },
          }),
          200,
        );
      }
      if (path.endsWith('/api/email/verification-resend')) {
        resendCount += 1;
        return http.Response(
          jsonEncode({
            'message':
                'If an unverified account exists for this email address, a verification email has been sent.',
          }),
          200,
        );
      }
      if (path.endsWith('/api/email/verification-status')) {
        return http.Response(jsonEncode({'verified': verified}), 200);
      }
      if (path.endsWith('/api/email/verify')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['signature'] == 'expired-sig') {
          return http.Response(
            jsonEncode({
              'message':
                  'This verification link has expired. Please request a new verification email.',
            }),
            422,
          );
        }
        verified = true;
        return http.Response(
          jsonEncode({
            'message':
                'Your email address has been verified. You can now log in.',
          }),
          200,
        );
      }
      if (path.endsWith('/api/conversations')) {
        return http.Response(jsonEncode({'conversations': []}), 200);
      }
      return http.Response('{}', 404);
    });

    // 1. Unverified login shows message and Resend verification email button
    final appState = createState(client);
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.login,
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'maria@example.com');
    await tester.enterText(fields.at(1), 'password123');
    final signInBtn = find.widgetWithText(FilledButton, 'Sign in');
    await tester.ensureVisible(signInBtn);
    await tester.tap(signInBtn);
    await tester.pumpAndSettle();

    expect(
      find.text('Please verify your email address before logging in.'),
      findsOneWidget,
    );
    expect(find.text('Resend verification email'), findsOneWidget);
    expect(appState.isAuthenticated, isFalse);

    await tester.tap(find.text('Resend verification email'));
    await tester.pumpAndSettle();
    expect(resendCount, 1);

    // 2. Missing parameters (/verify-email?) shows error screen and NOT Welcome
    await tester.pumpWidget(
      FamilyTalkApp(
        key: const ValueKey('missing-params'),
        appState: createState(client),
        initialLocation: '${AppRoutes.verifyEmail}?',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Verification link invalid or expired'), findsOneWidget);
    expect(find.text('Sign in'), findsNothing);

    // 3. Expired verification link state
    await tester.pumpWidget(
      FamilyTalkApp(
        key: const ValueKey('expired-link'),
        appState: createState(client),
        initialLocation:
            '${AppRoutes.verifyEmail}?id=1&hash=abc&expires=100&signature=expired-sig',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Verification link invalid or expired'), findsOneWidget);

    // 4. Valid verification link -> Your email has been verified successfully. -> Continue to Login
    await tester.pumpWidget(
      FamilyTalkApp(
        key: const ValueKey('valid-link'),
        appState: createState(client),
        initialLocation:
            '${AppRoutes.verifyEmail}?id=1&hash=abc&expires=9999999999&signature=valid-sig',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Email verified!'), findsOneWidget);
    expect(
      find.text('Your email has been verified successfully.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Continue to Login'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets(
      'Login -> Logout -> Login again -> Switch account works cleanly without stale tokens or user data',
      (tester) async {
    String? lastAuthHeader;
    var activeUser = 1;

    final client = MockClient((request) async {
      final path = request.url.path;
      lastAuthHeader = request.headers['Authorization'];
      if (path.endsWith('/api/login') && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        activeUser = body['email'] == 'juan@example.com' ? 2 : 1;
        return http.Response(
          jsonEncode({
            'token': 'tok-session-$activeUser',
            'user': {
              'id': activeUser,
              'name': activeUser == 1 ? 'Maria Santos' : 'Juan Dela Cruz',
              'email': body['email'],
              'email_verified': true,
              'preferred_language': 'en',
            },
          }),
          200,
        );
      }
      if (path.endsWith('/api/logout') && request.method == 'POST') {
        return http.Response(jsonEncode({'message': 'Signed out'}), 200);
      }
      if (path.endsWith('/api/conversations')) {
        return http.Response(
          jsonEncode({
            'conversations': [
              {
                'id': activeUser * 10,
                'name': activeUser == 1 ? 'Maria Group' : 'Juan Group',
                'family_group_id': activeUser,
                'family_group_name':
                    activeUser == 1 ? 'Maria Group' : 'Juan Group',
                'members_count': 2,
                'pinned_messages_count': 0,
              },
            ],
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    final appState = createState(client);
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.login,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Login as Maria
    var fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'maria@example.com');
    await tester.enterText(fields.at(1), 'password123');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(appState.isAuthenticated, isTrue);
    expect(appState.userName, 'Maria Santos');
    expect(find.text('Maria Group'), findsOneWidget);

    // 2. Logout
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Sign out'), 200);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();

    expect(appState.isAuthenticated, isFalse);
    expect(lastAuthHeader, 'Bearer tok-session-1');

    // 3. Login again as Maria
    await tester.ensureVisible(find.text('Sign in'));
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'maria@example.com');
    await tester.enterText(fields.at(1), 'password123');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(appState.isAuthenticated, isTrue);
    expect(appState.userName, 'Maria Santos');

    // 4. Logout again and switch to Juan
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Sign out'), 200);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Sign in'));
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'juan@example.com');
    await tester.enterText(fields.at(1), 'password123');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(appState.isAuthenticated, isTrue);
    expect(appState.userName, 'Juan Dela Cruz');
    expect(find.text('Juan Group'), findsOneWidget);
    expect(find.text('Maria Group'), findsNothing);
    expect(lastAuthHeader, 'Bearer tok-session-2');
  });
}
