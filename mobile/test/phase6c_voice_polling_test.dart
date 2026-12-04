import 'dart:async';
import 'dart:convert';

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
import 'package:flutter/services.dart';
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
  Future<void> dispose() async {
    await _controller.close();
  }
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

http.Response _utf8Json(Object data, [int status = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(data)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'ChatScreen polls pending voice messages, preserves reactions, stops when completed, and respects app lifecycle',
      (tester) async {
    int fetchCount = 0;
    String status = 'pending';
    String? transcript;
    Map<String, dynamic>? translation;

    final client = MockClient((request) async {
      if (request.url.path.endsWith('/login')) {
        return _utf8Json({
          'token': 'test-token',
          'user': {
            'id': 1,
            'name': 'Elena Cruz',
            'email': 'elena@example.com',
            'preferred_language': 'en',
          },
        });
      }
      if (request.url.path.endsWith('/conversations')) {
        return _utf8Json({'conversations': []});
      }
      if (request.url.path.endsWith('/conversations/10/messages')) {
        fetchCount++;
        if (fetchCount == 2) {
          status = 'processing';
        } else if (fetchCount >= 3) {
          status = 'completed';
          transcript = 'Maayong aga sa inyo!';
          translation = {
            'target_language': 'en',
            'text': 'Good morning to you!',
          };
        }
        return _utf8Json({
          'conversation': {
            'id': 10,
            'name': 'Damasing Family',
            'family_group_id': 1,
          },
          'messages': [
            {
              'id': 501,
              'conversation_id': 10,
              'type': 'voice',
              'body': '',
              'transcript': transcript,
              'processing_status': status,
              'translation': translation,
              'my_reaction': '❤️',
              'reactions': [
                {'emoji': '❤️', 'count': 1, 'reacted_by_me': true},
              ],
              'audio': {
                'mime_type': 'audio/webm',
                'duration_ms': 2500,
                'size_bytes': 128,
                'url': '/messages/501/audio',
              },
              'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'hil'},
            },
          ],
          'pinned_messages': [],
          'meta': {
            'current_page': 1,
            'last_page': 1,
            'total': 1,
            'has_more': false,
          },
        });
      }
      return _utf8Json({}, 404);
    });

    final api = ApiClient(baseUrl: 'http://localhost/api', httpClient: client);
    final appState = AppState(
      authRepository: AuthRepository(apiClient: api),
      familyGroupRepository: FamilyGroupRepository(apiClient: api),
      conversationRepository: ConversationRepository(apiClient: api),
      themeStorage: InMemoryThemeStorage(),
      recorderFactory: () => _TestVoiceRecorder(),
      playerFactory: () => _TestVoicePlayer(),
    );

    await appState.signIn(email: 'elena@example.com', password: 'password123');
    await tester.pumpWidget(
      FamilyTalkApp(appState: appState, initialLocation: '/conversations/10'),
    );
    await tester.pumpAndSettle();

    expect(fetchCount, 1);
    expect(find.text('❤️'), findsOneWidget);

    // Pause lifecycle -> no polling while app is inactive
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 4));
    expect(fetchCount, 1);

    // Resume lifecycle (paused -> hidden -> inactive -> resumed) -> polling resumes
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 50));
    expect(fetchCount, 2);

    // Next 3s tick completes processing -> transcript/translation appear & reaction preserved
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 50));
    expect(fetchCount, 3);
    expect(find.text('Good morning to you!'), findsOneWidget);
    expect(find.text('❤️'), findsOneWidget);

    // Further ticks do NOT poll because no pending/processing voice messages remain
    await tester.pump(const Duration(seconds: 6));
    expect(fetchCount, 3);
  });
}
