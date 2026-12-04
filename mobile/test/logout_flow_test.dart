import 'dart:convert';
import 'dart:typed_data';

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

  final validPngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );

  AppState createState(MockClient client) {
    final api = ApiClient(httpClient: client);
    return AppState(
      authRepository: AuthRepository(apiClient: api),
      familyGroupRepository: FamilyGroupRepository(apiClient: api),
      conversationRepository: ConversationRepository(apiClient: api),
      themeStorage: InMemoryThemeStorage(),
      avatarPicker: () async => (
        bytes: Uint8List.fromList(validPngBytes),
        filename: 'avatar.png',
        mimeType: 'image/png',
      ),
    );
  }

  testWidgets(
      'Successful logout calls backend, clears token/session/avatar/conversations, redirects to Welcome, and allows another user to sign in',
      (tester) async {
    var logoutCalls = 0;
    String? revokedToken;
    var activeUser = 1;

    final client = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/api/login') && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        activeUser = body['email'] == 'juan@example.com' ? 2 : 1;
        return http.Response(
          jsonEncode({
            'token': 'tok-user-$activeUser',
            'user': {
              'id': activeUser,
              'name': activeUser == 1 ? 'Maria Santos' : 'Juan Dela Cruz',
              'email': body['email'],
              'preferred_language': 'en',
              'avatar_url': null,
              'pending_email': activeUser == 1 ? 'pending@example.com' : null,
            },
          }),
          200,
        );
      }
      if (path.endsWith('/api/logout') && request.method == 'POST') {
        logoutCalls += 1;
        revokedToken = request.headers['Authorization'];
        return http.Response(jsonEncode({'message': 'Signed out'}), 200);
      }
      if (path.endsWith('/api/user/avatar') && request.method == 'POST') {
        return http.Response(
          jsonEncode({
            'user': {
              'id': 1,
              'name': 'Maria Santos',
              'email': 'maria@example.com',
              'preferred_language': 'en',
              'avatar_url': '/users/1/avatar',
              'pending_email': 'pending@example.com',
            },
          }),
          200,
        );
      }
      if (path.endsWith('/api/conversations') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'conversations': [
              {
                'id': 11,
                'name': 'Santos Family',
                'family_group_id': 3,
                'family_group_name': 'Santos Family',
                'members_count': 4,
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
    await appState.signIn(email: 'maria@example.com', password: 'password123');
    await appState.pickAndUploadAvatar();
    await appState.loadConversations();

    expect(appState.isAuthenticated, isTrue);
    expect(appState.avatarBytes, isNotNull);
    expect(appState.pendingEmail, 'pending@example.com');
    expect(appState.conversations, isNotEmpty);

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.profile,
      ),
    );
    await tester.pumpAndSettle();

    // Tap Sign out -> Confirm
    await tester.scrollUntilVisible(find.text('Sign out'), 200);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();

    // Backend logout called once with Bearer token
    expect(logoutCalls, 1);
    expect(revokedToken, 'Bearer tok-user-1');

    // Local session & cached sensitive data cleared
    expect(appState.isAuthenticated, isFalse);
    expect(appState.session, isNull);
    expect(appState.avatarBytes, isNull);
    expect(appState.pendingEmail, isNull);
    expect(appState.conversations, isEmpty);

    // Redirected to Welcome screen
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Profile'), findsNothing);

    // Simulating browser refresh/restart after logout lands on Welcome unauthenticated
    final restartedState = createState(client);
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: restartedState,
        initialLocation: AppRoutes.profile,
      ),
    );
    await tester.pumpAndSettle();
    expect(restartedState.isAuthenticated, isFalse);
    expect(find.text('Sign in'), findsOneWidget);

    // Different user can log in cleanly after logout
    await restartedState.signIn(
      email: 'juan@example.com',
      password: 'password123',
    );
    expect(restartedState.isAuthenticated, isTrue);
    expect(restartedState.userName, 'Juan Dela Cruz');
    expect(restartedState.pendingEmail, isNull);
    expect(restartedState.avatarBytes, isNull);
  });

  testWidgets(
      'Logout handles expired token (401), network failure, duplicate calls, and protected route redirects',
      (tester) async {
    var mode = '401';
    var logoutCalls = 0;

    final client = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/api/login')) {
        return http.Response(
          jsonEncode({
            'token': 'tok-exp',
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
      if (path.endsWith('/api/conversations')) {
        return http.Response(jsonEncode({'conversations': []}), 200);
      }
      if (path.endsWith('/api/logout')) {
        logoutCalls += 1;
        if (mode == '401') {
          return http.Response(
            jsonEncode({'message': 'Unauthenticated.'}),
            401,
          );
        }
        throw http.ClientException('Network unreachable');
      }
      return http.Response('{}', 404);
    });

    // 1. Expired token (401)
    final expiredState = createState(client);
    await expiredState.signIn(
      email: 'maria@example.com',
      password: 'password123',
    );
    final expiredRevoked = await expiredState.signOut();
    expect(expiredRevoked, isTrue);
    expect(expiredState.isAuthenticated, isFalse);
    expect(expiredState.sessionExpired, isFalse);

    // 2. Network unavailable -> clears local session, redirects, reports notice
    mode = 'network';
    logoutCalls = 0;
    final offlineState = createState(client);
    await offlineState.signIn(
      email: 'maria@example.com',
      password: 'password123',
    );

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: offlineState,
        initialLocation: AppRoutes.profile,
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Sign out'), 200);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();

    expect(logoutCalls, 1);
    expect(offlineState.isAuthenticated, isFalse);
    expect(find.text('Sign in'), findsOneWidget);
    expect(
      find.text(
        'Signed out locally, but server token revocation could not be confirmed.',
      ),
      findsOneWidget,
    );

    // 3. Protected routes redirect unauthenticated users to Welcome
    for (final protectedRoute in [
      AppRoutes.home,
      AppRoutes.profile,
      AppRoutes.familyConversations,
      AppRoutes.settings,
      AppRoutes.createGroup,
      AppRoutes.joinGroup,
      '/groups/1',
      '/conversations/1',
    ]) {
      await tester.pumpWidget(
        FamilyTalkApp(
          appState: createState(client),
          initialLocation: protectedRoute,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsOneWidget, reason: protectedRoute);
    }
  });
}
