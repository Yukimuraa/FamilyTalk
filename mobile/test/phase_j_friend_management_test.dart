import 'dart:convert';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/family_groups/data/family_group_repository.dart';
import 'package:familytalk/features/friends/data/friend_repository.dart';
import 'package:familytalk/features/friends/presentation/blocked_users_screen.dart';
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
      'Friends list supports Remove Friend, Block User, Blocked Users screen, Unblock confirmation, and Light/Dark themes',
      (tester) async {
    final friends = <Map<String, dynamic>>[
      {'id': 2, 'name': 'Maria Clara', 'preferred_language': 'fil'},
      {'id': 3, 'name': 'Jose Rizal', 'preferred_language': 'en'},
    ];
    final blocked = <Map<String, dynamic>>[];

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
            },
          }),
          200,
        );
      }

      if (path.endsWith('/conversations')) {
        return http.Response(jsonEncode({'conversations': const []}), 200);
      }

      if (path.endsWith('/friend-requests') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'incoming': const [],
            'sent': const [],
            'friends': friends,
          }),
          200,
        );
      }

      if (path.endsWith('/friends/2') && request.method == 'DELETE') {
        friends.removeWhere((f) => f['id'] == 2);
        return http.Response(jsonEncode({'message': 'Friend removed.'}), 200);
      }

      if (path.endsWith('/blocks') && request.method == 'POST') {
        final decoded = jsonDecode(request.body) as Map<String, dynamic>;
        final id = decoded['blocked_user_id'] as int;
        final match = friends.firstWhere((f) => f['id'] == id);
        friends.removeWhere((f) => f['id'] == id);
        blocked.add(match);
        return http.Response(
          jsonEncode({'message': 'User blocked.', 'blocked_user': match}),
          201,
        );
      }

      if (path.endsWith('/blocks') && request.method == 'GET') {
        return http.Response(
          jsonEncode({'blocked_users': blocked}),
          200,
        );
      }

      if (path.endsWith('/blocks/3') && request.method == 'DELETE') {
        blocked.removeWhere((b) => b['id'] == 3);
        return http.Response(jsonEncode({'message': 'User unblocked.'}), 200);
      }

      return http.Response(jsonEncode({'message': 'Not found: $path'}), 404);
    });

    final appState = buildAppState(client);
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    await tester.pumpWidget(FamilyTalkApp(appState: appState));
    await tester.pumpAndSettle();

    // Open Friends screen
    await tester.tap(find.byTooltip('Friends'));
    await tester.pumpAndSettle();
    expect(find.byType(FriendsScreen), findsOneWidget);
    expect(find.text('Maria Clara'), findsOneWidget);
    expect(find.text('Jose Rizal'), findsOneWidget);

    // Remove Maria Clara with confirmation
    await tester.tap(find.byTooltip('Friend options').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove Friend'));
    await tester.pumpAndSettle();
    expect(find.text('Remove Maria Clara?'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Maria Clara'), findsNothing);

    // Block Jose Rizal with confirmation
    await tester.tap(find.byTooltip('Friend options').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Block User'));
    await tester.pumpAndSettle();
    expect(find.text('Block Jose Rizal?'), findsOneWidget);
    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();
    expect(find.text('Jose Rizal'), findsNothing);

    // Navigate to Blocked Users screen
    await tester.tap(find.byTooltip('Blocked Users'));
    await tester.pumpAndSettle();
    expect(find.byType(BlockedUsersScreen), findsOneWidget);
    expect(find.text('Jose Rizal'), findsOneWidget);

    // Unblock Jose Rizal with confirmation -> shows empty state
    await tester.tap(find.text('Unblock'));
    await tester.pumpAndSettle();
    expect(find.text('Unblock Jose Rizal?'), findsOneWidget);
    await tester.tap(find.text('Unblock').last);
    await tester.pumpAndSettle();
    expect(find.text('No blocked users'), findsOneWidget);

    // Dark theme renders cleanly
    await appState.setThemeMode(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(find.byType(BlockedUsersScreen), findsOneWidget);
  });
}
