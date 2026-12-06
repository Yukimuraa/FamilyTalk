import 'dart:convert';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/family_groups/data/family_group_repository.dart';
import 'package:familytalk/features/friends/data/friend_repository.dart';
import 'package:familytalk/features/friends/presentation/friends_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  AppState buildAppState(MockClient client) {
    final api = ApiClient(baseUrl: 'http://localhost/api', httpClient: client);
    return AppState(
      authRepository: AuthRepository(apiClient: api),
      familyGroupRepository: FamilyGroupRepository(apiClient: api),
      conversationRepository: ConversationRepository(apiClient: api),
      friendRepository: FriendRepository(apiClient: api),
      themeStorage: InMemoryThemeStorage(),
    );
  }

  testWidgets(
      'Heartbeat lifecycle, Friends presence indicators, Settings active-status toggle + rollback, and Light/Dark themes work',
      (tester) async {
    var heartbeatCount = 0;
    var offlineCount = 0;
    var failPrefUpdate = false;
    var showActive = true;
    var mariaActive = true;

    final client = MockClient((request) async {
      final path = request.url.path;

      if (path.endsWith('/login')) {
        return http.Response(
          jsonEncode({
            'token': 'tok-1',
            'user': {
              'id': 1,
              'name': 'Elena',
              'email': 'elena@example.com',
              'preferred_language': 'en',
              'show_active_status': showActive,
            },
          }),
          200,
        );
      }

      if (path.endsWith('/logout')) {
        return http.Response(jsonEncode({'message': 'Logged out'}), 200);
      }

      if (path.endsWith('/conversations')) {
        return http.Response(jsonEncode({'conversations': const []}), 200);
      }

      if (path.endsWith('/presence/heartbeat')) {
        heartbeatCount++;
        return http.Response(
          jsonEncode({'status': 'active', 'show_active_status': showActive}),
          200,
        );
      }

      if (path.endsWith('/presence/offline')) {
        offlineCount++;
        return http.Response(jsonEncode({'status': 'offline'}), 200);
      }

      if (path.endsWith('/friend-requests')) {
        return http.Response(
          jsonEncode({
            'incoming': const [],
            'sent': const [],
            'friends': [
              {'id': 2, 'name': 'Maria Clara', 'preferred_language': 'fil'},
              {'id': 3, 'name': 'Jose Rizal', 'preferred_language': 'en'},
            ],
          }),
          200,
        );
      }

      if (path.endsWith('/presence/friends')) {
        return http.Response(
          jsonEncode({
            'presence': [
              {'user_id': 2, 'status': mariaActive ? 'active' : 'offline'},
              {'user_id': 3, 'status': 'offline'},
            ],
          }),
          200,
        );
      }

      if (path.endsWith('/user/presence-preference') &&
          request.method == 'PATCH') {
        if (failPrefUpdate) {
          return http.Response(
            jsonEncode({'message': 'Server unavailable'}),
            500,
          );
        }
        final decoded = jsonDecode(request.body) as Map<String, dynamic>;
        showActive = decoded['show_active_status'] == true;
        return http.Response(
          jsonEncode({'show_active_status': showActive}),
          200,
        );
      }

      return http.Response(jsonEncode({'message': 'Not found: $path'}), 404);
    });

    final appState = buildAppState(client);
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    await tester.pumpWidget(FamilyTalkApp(appState: appState));
    await tester.pumpAndSettle();
    expect(appState.hasActiveHeartbeatTimer, isTrue);

    // Initial heartbeat fired on foreground auth, and duplicate calls don't reset/duplicate timer
    expect(heartbeatCount, 1);
    appState.setAppForeground(true);
    expect(appState.hasActiveHeartbeatTimer, isTrue);

    // 30s repeats heartbeat
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(heartbeatCount, 2);

    // Background stops heartbeat and sends best-effort offline
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(appState.hasActiveHeartbeatTimer, isFalse);
    expect(offlineCount, 1);

    await tester.pump(const Duration(seconds: 60));
    expect(heartbeatCount, 2);

    // Resume sends prompt heartbeat
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(appState.hasActiveHeartbeatTimer, isTrue);
    expect(heartbeatCount, 3);

    // Open Friends screen -> shows Active now (Maria) and Offline (Jose)
    await tester.tap(find.byTooltip('Friends'));
    await tester.pumpAndSettle();
    expect(find.byType(FriendsScreen), findsOneWidget);
    expect(find.text('Active now'), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);

    // Presence refresh updates Maria to Offline
    mariaActive = false;
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(find.text('Active now'), findsNothing);
    expect(find.text('Offline'), findsNWidgets(2));

    // Back to Home -> Settings -> test Show when I'm active toggle
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text("Show when I'm active"), findsOneWidget);
    expect(appState.showActiveStatus, isTrue);

    // Toggle OFF succeeds and persists
    await tester.tap(find.text("Show when I'm active"));
    await tester.pumpAndSettle();
    expect(appState.showActiveStatus, isFalse);

    // Failed toggle ON rolls back to false
    failPrefUpdate = true;
    await tester.tap(find.text("Show when I'm active"));
    await tester.pumpAndSettle();
    expect(appState.showActiveStatus, isFalse);

    // Dark theme renders cleanly
    await appState.setThemeMode(ThemeMode.dark);
    await tester.pumpAndSettle();

    // Logout stops heartbeat timer cleanly
    await appState.signOut();
    await tester.pumpAndSettle();
    expect(appState.hasActiveHeartbeatTimer, isFalse);
  });
}
