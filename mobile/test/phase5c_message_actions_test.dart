import 'dart:async';
import 'dart:convert';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/conversations/data/voice_player_service.dart';
import 'package:familytalk/features/family_groups/data/family_group_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _TestVoicePlayer implements VoicePlayerService {
  final _controller = StreamController<VoicePlaybackState>.broadcast();
  int playCalls = 0;

  @override
  Stream<VoicePlaybackState> get stateStream => _controller.stream;

  @override
  Future<void> loadBytes(Uint8List bytes, String mimeType) async {}

  @override
  Future<void> play() async {
    playCalls++;
    _controller.add(
      const VoicePlaybackState(
        isPlaying: true,
        duration: Duration(seconds: 3),
      ),
    );
  }

  @override
  Future<void> pause() async {
    _controller.add(const VoicePlaybackState(isPlaying: false));
  }

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

AppState _createActionsTestAppState({
  required MockClient client,
  VoicePlayerService Function()? playerFactory,
}) {
  final api = ApiClient(baseUrl: 'http://localhost/api', httpClient: client);
  return AppState(
    authRepository: AuthRepository(apiClient: api),
    familyGroupRepository: FamilyGroupRepository(apiClient: api),
    conversationRepository: ConversationRepository(apiClient: api),
    themeStorage: InMemoryThemeStorage(),
    playerFactory: playerFactory ?? () => _TestVoicePlayer(),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'MessageActionsMenu supports long-press, More submenu, Unsend visibility, Copy, Reply, AI Assistant, and voice playback isolation',
      (tester) async {
    String? copiedClipboardText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copiedClipboardText = (call.arguments as Map)['text']?.toString();
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final player = _TestVoicePlayer();
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/login')) {
        return http.Response(
          jsonEncode({
            'token': 'test-token',
            'user': {
              'id': 1,
              'name': 'Elena Cruz',
              'email': 'elena@example.com',
              'preferred_language': 'en',
            },
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/conversations/5/messages')) {
        return http.Response(
          jsonEncode({
            'conversation': {
              'id': 5,
              'name': 'Cruz Family',
              'family_group_id': 10,
            },
            'messages': [
              {
                'id': 1,
                'conversation_id': 5,
                'type': 'text',
                'body': 'Kaon na ta!',
                'created_at': '2026-12-03T06:00:00Z',
                'sender': {
                  'id': 2,
                  'name': 'Lola Rosa',
                  'preferred_language': 'hil',
                },
              },
              {
                'id': 2,
                'conversation_id': 5,
                'type': 'voice',
                'body': null,
                'transcript': 'Maayong hapon sa inyo.',
                'detected_language': 'hil',
                'processing_status': 'completed',
                'translation': {
                  'target_language': 'en',
                  'text': 'Good afternoon to you.',
                },
                'created_at': '2026-12-03T06:01:00Z',
                'audio': {
                  'mime_type': 'audio/webm',
                  'duration_ms': 3000,
                  'size_bytes': 1024,
                  'url': '/messages/2/audio',
                },
                'sender': {
                  'id': 2,
                  'name': 'Lola Rosa',
                  'preferred_language': 'hil',
                },
              },
              {
                'id': 3,
                'conversation_id': 5,
                'type': 'voice',
                'body': null,
                'processing_status': 'pending',
                'created_at': '2026-12-03T06:02:00Z',
                'audio': {
                  'mime_type': 'audio/webm',
                  'duration_ms': 2000,
                  'size_bytes': 512,
                  'url': '/messages/3/audio',
                },
                'sender': {
                  'id': 1,
                  'name': 'Elena Cruz',
                  'preferred_language': 'en',
                },
              },
            ],
            'meta': {
              'current_page': 1,
              'last_page': 1,
              'per_page': 30,
              'total': 3,
              'has_more': false,
            },
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/audio')) {
        return http.Response.bytes([1, 2, 3, 4], 200);
      }
      return http.Response('{}', 404);
    });

    final appState = _createActionsTestAppState(
      client: client,
      playerFactory: () => player,
    );
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: '/conversations/5',
      ),
    );
    await tester.pumpAndSettle();

    // 1. Long-press incoming text message -> Main menu + More submenu (no Unsend).
    await tester.longPress(find.text('Kaon na ta!'));
    await tester.pumpAndSettle();
    expect(find.text('Reply'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Set reminder'), findsOneWidget);
    expect(find.text('AI Assistant'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Forward'), findsOneWidget);
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('Pin'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Unsend'), findsNothing);

    // Tapping a pending backend action shows "Coming in the next stage".
    await tester.tap(find.text('Pin'));
    await tester.pumpAndSettle();
    expect(find.text('Coming in the next stage'), findsOneWidget);

    // 2. Copy text message.
    await tester.longPress(find.text('Kaon na ta!'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copiedClipboardText, 'Kaon na ta!');
    expect(find.text('Copied'), findsOneWidget);

    // 3. Copy completed voice message -> copies original transcript, NOT translation.
    await tester.longPress(find.text('Good afternoon to you.'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copiedClipboardText, 'Maayong hapon sa inyo.');

    // 4. Outgoing pending voice message -> Unsend visible, Copy explains missing transcript.
    await tester.longPress(find.text('0:02'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Unsend'), findsOneWidget);

    await tester.tap(find.text('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(find.text('No transcript available to copy yet.'), findsOneWidget);

    // 5. Reply quote preview and cancellation.
    await tester.longPress(find.text('Kaon na ta!'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reply'));
    await tester.pumpAndSettle();
    expect(find.text('Replying to Lola Rosa'), findsOneWidget);

    await tester.tap(find.byTooltip('Cancel reply'));
    await tester.pumpAndSettle();
    expect(find.text('Replying to Lola Rosa'), findsNothing);

    // 6. AI Assistant action from menu opens MessageAssistantSheet for that message.
    await tester.longPress(find.text('Kaon na ta!'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI Assistant'));
    await tester.pumpAndSettle();
    expect(find.text('Conversation Assistant'), findsOneWidget);
    expect(find.text('Explain simply'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    // 7. Voice playback tap still works without opening menu.
    expect(player.playCalls, 0);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await tester.pumpAndSettle();
    expect(player.playCalls, 1);
    expect(find.text('Reply'), findsNothing);
    expect(find.text('Copy'), findsNothing);
  });
}
