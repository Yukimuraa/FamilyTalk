import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_models.dart';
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

  test('TypingParticipant.formatSummary formats 1, 2, and 3+ typers cleanly', () {
    expect(TypingParticipant.formatSummary(const []), '');
    expect(
      TypingParticipant.formatSummary(
        const [TypingParticipant(id: 2, name: 'John')],
      ),
      'John is typing...',
    );
    expect(
      TypingParticipant.formatSummary(
        const [
          TypingParticipant(id: 2, name: 'John'),
          TypingParticipant(id: 3, name: 'Maria'),
        ],
      ),
      'John and Maria are typing...',
    );
    expect(
      TypingParticipant.formatSummary(
        const [
          TypingParticipant(id: 2, name: 'John'),
          TypingParticipant(id: 3, name: 'Maria'),
          TypingParticipant(id: 4, name: 'Elena'),
        ],
      ),
      'Several people are typing...',
    );
  });

  testWidgets(
      'Composer throttles typing, clears on empty/send/background, and displays incoming group typing indicators',
      (tester) async {
    final typingCalls = <bool>[];
    var incomingTyping = <Map<String, dynamic>>[
      {'id': 2, 'name': 'John'},
    ];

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
        return http.Response(
          jsonEncode({
            'conversations': [
              {
                'id': 5,
                'name': 'Family Chat',
                'family_group_id': 10,
                'family_group_name': 'Family Chat',
                'members_count': 3,
                'typing_users': incomingTyping,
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
            'messages': const [],
            'pinned_messages': const [],
            'server_time': '2026-12-06T00:00:00Z',
            'meta': {
              'current_page': 1,
              'last_page': 1,
              'per_page': 30,
              'total': 0,
              'has_more': false,
            },
          }),
          200,
        );
      }

      if (path.endsWith('/conversations/5/messages/sync')) {
        return http.Response(
          jsonEncode({
            'messages': const [],
            'deleted_message_ids': const [],
            'pinned_messages': const [],
            'typing_users': incomingTyping,
            'server_time': '2026-12-06T00:00:03Z',
          }),
          200,
        );
      }

      if (path.endsWith('/conversations/5/typing') &&
          request.method == 'POST') {
        final decoded = jsonDecode(request.body) as Map<String, dynamic>;
        typingCalls.add(decoded['is_typing'] == true);
        return http.Response(jsonEncode({'is_typing': decoded['is_typing']}), 200);
      }

      if (path.endsWith('/conversations/5/messages') &&
          request.method == 'POST') {
        return http.Response(
          jsonEncode({
            'message': {
              'id': 10,
              'conversation_id': 5,
              'type': 'text',
              'body': 'Hello',
              'sender': {'id': 1, 'name': 'Elena', 'preferred_language': 'en'},
            },
          }),
          201,
        );
      }

      if (path.endsWith('/conversations/5/read')) {
        return http.Response(jsonEncode({'unread_count': 0}), 200);
      }

      if (path.endsWith('/presence/heartbeat') ||
          path.endsWith('/presence/offline')) {
        return http.Response(jsonEncode({'status': 'active'}), 200);
      }

      return http.Response(jsonEncode({'message': 'Not found: $path'}), 404);
    });

    final appState = buildAppState(client);
    await appState.signIn(email: 'elena@example.com', password: 'password123');
    await appState.loadConversations();

    await tester.pumpWidget(FamilyTalkApp(appState: appState));
    await tester.pumpAndSettle();

    // Home preview shows typing indicator
    expect(find.text('John is typing...'), findsOneWidget);

    // Open chatroom
    await tester.tap(find.text('Family Chat'));
    await tester.pumpAndSettle();

    // Empty draft does NOT send typing
    expect(typingCalls, isEmpty);

    // Rapid typing throttles to 1 true request
    final field = find.byType(TextField);
    await tester.enterText(field, 'H');
    await tester.enterText(field, 'He');
    await tester.enterText(field, 'Hel');
    await tester.pump();
    expect(typingCalls, [true]);

    // Clearing draft sends false
    await tester.enterText(field, '');
    await tester.pump();
    expect(typingCalls, [true, false]);

    // Enter text again: inactive (window blur) keeps typing active, while paused clears typing
    await tester.enterText(field, 'Hi');
    await tester.pump();
    expect(typingCalls, [true, false, true]);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(typingCalls.last, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(typingCalls.last, isFalse);

    // Resume -> resumes typing if draft is still present
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(typingCalls.last, isTrue);

    // Poll receives 2 typing users -> "John and Maria are typing..."
    incomingTyping = [
      {'id': 2, 'name': 'John'},
      {'id': 3, 'name': 'Maria'},
    ];
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('John and Maria are typing...'), findsOneWidget);

    // Expired typing disappears on next poll
    incomingTyping = const [];
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('John and Maria are typing...'), findsNothing);

    // Sending message works cleanly
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
  });
}
