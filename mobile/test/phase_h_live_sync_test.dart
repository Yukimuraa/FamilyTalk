import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/conversations/data/voice_player_service.dart';
import 'package:familytalk/features/conversations/data/voice_recorder_service.dart';
import 'package:familytalk/features/family_groups/data/family_group_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _TestVoicePlayer implements VoicePlayerService {
  final _controller = StreamController<VoicePlaybackState>.broadcast();

  @override
  Stream<VoicePlaybackState> get stateStream => _controller.stream;

  @override
  Future<void> loadBytes(Uint8List bytes, String mimeType) async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async => _controller.close();
}

class _TestVoiceRecorder implements VoiceRecorderService {
  @override
  Future<bool> startRecording() async => true;

  @override
  Future<RecordedAudio?> stopRecording({required int elapsedMs}) async => null;

  @override
  Future<void> cancelRecording() async {}

  @override
  Future<void> cleanupTemp(String? tempPath) async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  AppState buildAppState(MockClient client) {
    final api = ApiClient(baseUrl: 'http://localhost/api', httpClient: client);
    return AppState(
      authRepository: AuthRepository(apiClient: api),
      familyGroupRepository: FamilyGroupRepository(apiClient: api),
      conversationRepository: ConversationRepository(apiClient: api),
      themeStorage: InMemoryThemeStorage(),
      recorderFactory: () => _TestVoiceRecorder(),
      playerFactory: () => _TestVoicePlayer(),
    );
  }

  testWidgets(
      'Chatroom polls incrementally every 3s, avoids duplicates, pauses in background, and stops on exit/logout',
      (tester) async {
    var syncCalls = 0;
    var readCalls = 0;
    final messages = <Map<String, dynamic>>[
      {
        'id': 1,
        'conversation_id': 5,
        'type': 'text',
        'body': 'Initial hello',
        'is_unsent': false,
        'is_pinned': false,
        'reactions': const [],
        'sender': {
          'id': 2,
          'name': 'Maria',
          'preferred_language': 'fil',
        },
      },
    ];

    final client = MockClient((request) async {
      final path = request.url.path;

      if (path.endsWith('/login')) {
        return http.Response(
          jsonEncode({
            'token': 'tok-alice',
            'user': {
              'id': 1,
              'name': 'Alice',
              'email': 'alice@example.com',
              'preferred_language': 'en',
            },
          }),
          200,
        );
      }

      if (path.endsWith('/conversations') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'conversations': [
              {
                'id': 5,
                'name': 'Family Chat',
                'family_group_id': 10,
                'family_group_name': 'Family Chat',
                'members_count': 2,
                'unread_count': 1,
                'latest_message': messages.last,
              },
            ],
          }),
          200,
        );
      }

      if (path.endsWith('/conversations/5/messages') &&
          request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'conversation': {
              'id': 5,
              'name': 'Family Chat',
              'family_group_id': 10,
            },
            'messages': messages,
            'pinned_messages': const [],
            'server_time': '2026-12-05T10:00:00Z',
            'meta': {
              'current_page': 1,
              'last_page': 1,
              'per_page': 30,
              'total': messages.length,
              'has_more': false,
            },
          }),
          200,
        );
      }

      if (path.endsWith('/conversations/5/messages/sync') &&
          request.method == 'GET') {
        syncCalls++;
        // Return message 1 again + new message 2 to verify deduplication
        final msg2 = {
          'id': 2,
          'conversation_id': 5,
          'type': 'text',
          'body': 'Live incoming reply',
          'is_unsent': false,
          'is_pinned': false,
          'reactions': const [],
          'sender': {
            'id': 2,
            'name': 'Maria',
            'preferred_language': 'fil',
          },
        };
        if (messages.length == 1) {
          messages.add(msg2);
        }
        return http.Response(
          jsonEncode({
            'messages': [messages.first, msg2],
            'deleted_message_ids': const [],
            'pinned_messages': const [],
            'server_time': '2026-12-05T10:00:03Z',
            'latest_message_id': 2,
          }),
          200,
        );
      }

      if (path.endsWith('/conversations/5/read') && request.method == 'POST') {
        readCalls++;
        return http.Response(
          jsonEncode({
            'conversation_id': 5,
            'last_read_message_id': 2,
            'unread_count': 0,
          }),
          200,
        );
      }

      if (path.endsWith('/logout')) {
        return http.Response(jsonEncode({'message': 'Logged out'}), 200);
      }

      return http.Response(jsonEncode({'message': 'Not found'}), 404);
    });

    final appState = buildAppState(client);
    await appState.signIn(email: 'alice@example.com', password: 'password123');
    await appState.loadConversations();

    await tester.pumpWidget(FamilyTalkApp(appState: appState));
    await tester.pumpAndSettle();

    // Open chatroom -> marks read
    await tester.tap(find.text('Family Chat'));
    await tester.pumpAndSettle();
    expect(find.text('Initial hello'), findsOneWidget);
    expect(readCalls, greaterThanOrEqualTo(1));

    // Advance 3 seconds -> automatic poll fetches message 2 without duplicates
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(syncCalls, 1);
    expect(find.text('Live incoming reply'), findsOneWidget);
    expect(find.text('Initial hello'), findsOneWidget);

    // Pause app lifecycle -> polling pauses
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 6));
    expect(syncCalls, 1);

    // Resume app lifecycle (paused -> hidden -> inactive -> resumed) -> polling resumes
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(syncCalls, greaterThanOrEqualTo(2));

    // Leave chatroom -> chatroom polling stops
    final callsBeforeBack = syncCalls;
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    expect(syncCalls, callsBeforeBack);

    // Logout -> stops Home polling and clears conversations
    await appState.signOut();
    await tester.pumpAndSettle();
    expect(appState.conversations, isEmpty);
  });

  testWidgets(
      'Home polls every 5s and updates latest preview, ordering, and unread count',
      (tester) async {
    var listCalls = 0;

    final client = MockClient((request) async {
      final path = request.url.path;

      if (path.endsWith('/login')) {
        return http.Response(
          jsonEncode({
            'token': 'tok-alice',
            'user': {
              'id': 1,
              'name': 'Alice',
              'email': 'alice@example.com',
              'preferred_language': 'en',
            },
          }),
          200,
        );
      }

      if (path.endsWith('/conversations') && request.method == 'GET') {
        listCalls++;
        if (listCalls <= 1) {
          return http.Response(
            jsonEncode({
              'conversations': [
                {
                  'id': 1,
                  'name': 'Group One',
                  'family_group_id': 10,
                  'family_group_name': 'Group One',
                  'members_count': 2,
                  'unread_count': 0,
                  'latest_message': {
                    'id': 10,
                    'type': 'text',
                    'body': 'Old message',
                    'sender': {
                      'id': 2,
                      'name': 'Bob',
                      'preferred_language': 'en',
                    },
                  },
                },
                {
                  'id': 2,
                  'name': 'Group Two',
                  'family_group_id': 20,
                  'family_group_name': 'Group Two',
                  'members_count': 2,
                  'unread_count': 0,
                  'latest_message': null,
                },
              ],
            }),
            200,
          );
        }

        // Second poll: Group Two received a new message and moves to top with unread_count: 3
        return http.Response(
          jsonEncode({
            'conversations': [
              {
                'id': 2,
                'name': 'Group Two',
                'family_group_id': 20,
                'family_group_name': 'Group Two',
                'members_count': 2,
                'unread_count': 3,
                'latest_message': {
                  'id': 25,
                  'type': 'text',
                  'body': 'Brand new update!',
                  'sender': {
                    'id': 2,
                    'name': 'Bob',
                    'preferred_language': 'en',
                  },
                },
              },
              {
                'id': 1,
                'name': 'Group One',
                'family_group_id': 10,
                'family_group_name': 'Group One',
                'members_count': 2,
                'unread_count': 0,
                'latest_message': {
                  'id': 10,
                  'type': 'text',
                  'body': 'Old message',
                  'sender': {
                    'id': 2,
                    'name': 'Bob',
                    'preferred_language': 'en',
                  },
                },
              },
            ],
          }),
          200,
        );
      }

      return http.Response(jsonEncode({'message': 'Not found'}), 404);
    });

    final appState = buildAppState(client);
    await appState.signIn(email: 'alice@example.com', password: 'password123');

    await tester.pumpWidget(FamilyTalkApp(appState: appState));
    await tester.pumpAndSettle();

    expect(find.text('Bob: Old message'), findsOneWidget);
    expect(find.text('3'), findsNothing);

    // Advance 5 seconds -> Home silent poll updates preview, ordering, and unread count
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.text('Bob: Brand new update!'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    final groupTwoY = tester.getTopLeft(find.text('Group Two')).dy;
    final groupOneY = tester.getTopLeft(find.text('Group One')).dy;
    expect(groupTwoY, lessThan(groupOneY));
  });
}
