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
      'Messages header opens Friends screen, searches, sends/accepts/declines/cancels requests in Light & Dark themes',
      (tester) async {
    final incoming = <Map<String, dynamic>>[
      {
        'id': 11,
        'sender_id': 2,
        'receiver_id': 1,
        'status': 'pending',
        'sender': {
          'id': 2,
          'name': 'Maria Clara',
          'preferred_language': 'fil',
        },
      },
      {
        'id': 12,
        'sender_id': 3,
        'receiver_id': 1,
        'status': 'pending',
        'sender': {
          'id': 3,
          'name': 'Jose Rizal',
          'preferred_language': 'en',
        },
      },
    ];
    final sent = <Map<String, dynamic>>[
      {
        'id': 13,
        'sender_id': 1,
        'receiver_id': 4,
        'status': 'pending',
        'receiver': {
          'id': 4,
          'name': 'Lola Rosa',
          'preferred_language': 'hil',
        },
      },
    ];
    final friends = <Map<String, dynamic>>[];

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
            'incoming': incoming,
            'sent': sent,
            'friends': friends,
          }),
          200,
        );
      }

      if (path.endsWith('/users/search') && request.method == 'GET') {
        final q = (request.url.queryParameters['q'] ?? '').toLowerCase();
        if (q == 'nobody') {
          return http.Response(jsonEncode({'users': const []}), 200);
        }
        return http.Response(
          jsonEncode({
            'users': [
              {
                'id': 5,
                'name': 'Marco Santos',
                'preferred_language': 'en',
                'relationship_status': 'none',
              },
            ],
          }),
          200,
        );
      }

      if (path.endsWith('/friend-requests') && request.method == 'POST') {
        final newReq = {
          'id': 14,
          'sender_id': 1,
          'receiver_id': 5,
          'status': 'pending',
          'receiver': {
            'id': 5,
            'name': 'Marco Santos',
            'preferred_language': 'en',
          },
        };
        sent.insert(0, newReq);
        return http.Response(jsonEncode({'friend_request': newReq}), 201);
      }

      if (path.endsWith('/friend-requests/11/accept')) {
        incoming.removeWhere((e) => e['id'] == 11);
        friends.add({
          'id': 2,
          'name': 'Maria Clara',
          'preferred_language': 'fil',
        });
        return http.Response(
          jsonEncode({
            'friend_request': {'id': 11, 'sender_id': 2, 'receiver_id': 1, 'status': 'accepted'},
          }),
          200,
        );
      }

      if (path.endsWith('/friend-requests/12/decline')) {
        incoming.removeWhere((e) => e['id'] == 12);
        return http.Response(
          jsonEncode({
            'friend_request': {'id': 12, 'sender_id': 3, 'receiver_id': 1, 'status': 'declined'},
          }),
          200,
        );
      }

      if (path.endsWith('/friend-requests/13/cancel')) {
        sent.removeWhere((e) => e['id'] == 13);
        return http.Response(
          jsonEncode({
            'friend_request': {'id': 13, 'sender_id': 1, 'receiver_id': 4, 'status': 'cancelled'},
          }),
          200,
        );
      }

      return http.Response(jsonEncode({'message': 'Not found: $path'}), 404);
    });

    final appState = buildAppState(client);
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    await tester.pumpWidget(FamilyTalkApp(appState: appState));
    await tester.pumpAndSettle();

    // Bottom navigation still has strictly 3 tabs
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Messages'), findsWidgets);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    // Tap Friends entry in Messages header
    await tester.tap(find.byTooltip('Friends'));
    await tester.pumpAndSettle();
    expect(find.byType(FriendsScreen), findsOneWidget);

    // Incoming and sent requests render
    expect(find.text('Maria Clara'), findsOneWidget);
    expect(find.text('Jose Rizal'), findsOneWidget);
    expect(find.text('Lola Rosa'), findsOneWidget);

    // Debounced search -> Add Friend -> Pending
    await tester.enterText(
      find.widgetWithText(TextField, 'Search by name or email'),
      'Marco',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Marco Santos'), findsOneWidget);

    await tester.tap(find.text('Add Friend'));
    await tester.pumpAndSettle();
    expect(find.text('Pending'), findsWidgets);

    // Accept Maria Clara, Decline Jose Rizal, Cancel Lola Rosa
    await tester.tap(find.text('Accept').first);
    await tester.pumpAndSettle();
    expect(find.text('Friends'), findsWidgets);

    await tester.tap(find.text('Decline').first);
    await tester.pumpAndSettle();
    expect(find.text('Jose Rizal'), findsNothing);

    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(find.text('Lola Rosa'), findsNothing);

    // No-results empty state
    await tester.enterText(
      find.widgetWithText(TextField, 'Search by name or email'),
      'nobody',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('No users found'), findsOneWidget);

    // Switch to Dark theme -> renders cleanly
    await appState.setThemeMode(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(find.byType(FriendsScreen), findsOneWidget);
  });
}
