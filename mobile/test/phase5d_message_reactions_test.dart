import 'dart:async';
import 'dart:convert';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/core/theme/app_colors.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_models.dart';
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
import 'package:shared_preferences/shared_preferences.dart';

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
    SharedPreferences.setMockInitialValues({});
  });

  test('ChatMessage parses reactions and my_reaction cleanly', () {
    final msg = ChatMessage.fromJson({
      'id': 5,
      'conversation_id': 10,
      'type': 'text',
      'body': 'Hello',
      'my_reaction': '❤️',
      'reactions': [
        {'emoji': '❤️', 'count': 2, 'reacted_by_me': true},
        {'emoji': '😂', 'count': 1, 'reacted_by_me': false},
      ],
      'sender': {'id': 1, 'name': 'Elena', 'preferred_language': 'en'},
    });

    expect(msg.myReaction, '❤️');
    expect(msg.reactions.length, 2);
    expect(msg.reactions[0].emoji, '❤️');
    expect(msg.reactions[0].count, 2);
    expect(msg.reactions[0].reactedByMe, isTrue);
    expect(msg.reactions[1].reactedByMe, isFalse);
  });

  test('ChatMessage handles missing, null, empty, and legacy reactions safely for text and voice', () {
    // 1. Missing reactions key & missing my_reaction (legacy pre-5D text message)
    final legacyText = ChatMessage.fromJson({
      'id': 28,
      'conversation_id': 10,
      'type': 'text',
      'body': 'Legacy text message',
      'sender': {'id': 1, 'name': 'Elena', 'preferred_language': 'en'},
    });
    expect(legacyText.reactions, isEmpty);
    expect(legacyText.myReaction, isNull);

    // 2. Explicit null reactions & null my_reaction
    final nullReactionsText = ChatMessage.fromJson({
      'id': 29,
      'conversation_id': 10,
      'type': 'text',
      'body': 'Null reactions text',
      'my_reaction': null,
      'reactions': null,
      'sender': {'id': 1, 'name': 'Elena', 'preferred_language': 'en'},
    });
    expect(nullReactionsText.reactions, isEmpty);
    expect(nullReactionsText.myReaction, isNull);

    // 3. Empty reactions array & empty my_reaction
    final emptyReactionsVoice = ChatMessage.fromJson({
      'id': 30,
      'conversation_id': 10,
      'type': 'voice',
      'body': null,
      'transcript': 'Legacy voice message',
      'my_reaction': '',
      'reactions': [],
      'audio': {
        'mime_type': 'audio/webm',
        'duration_ms': 1500,
        'size_bytes': 100,
        'url': '/messages/30/audio',
      },
      'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'hil'},
    });
    expect(emptyReactionsVoice.isVoice, isTrue);
    expect(emptyReactionsVoice.reactions, isEmpty);
    expect(emptyReactionsVoice.myReaction, isNull);

    // 4. Legacy voice message with no reactions or my_reaction keys at all
    final legacyVoice = ChatMessage.fromJson({
      'id': 31,
      'conversation_id': 10,
      'type': 'voice',
      'audio_duration_ms': 2000,
      'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'hil'},
    });
    expect(legacyVoice.isVoice, isTrue);
    expect(legacyVoice.reactions, isEmpty);
    expect(legacyVoice.myReaction, isNull);
  });

  testWidgets(
      'ChatScreen renders legacy text and voice messages without reactions key or with null reactions without crashing',
      (tester) async {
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
        return _utf8Json({
          'conversation': {
            'id': 10,
            'name': 'Damasing Family',
            'family_group_id': 1,
          },
          'messages': [
            {
              'id': 28,
              'conversation_id': 10,
              'type': 'text',
              'body': 'Pre-5D text message',
              'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'hil'},
            },
            {
              'id': 29,
              'conversation_id': 10,
              'type': 'voice',
              'transcript': 'Pre-5D voice message',
              'processing_status': 'completed',
              'my_reaction': null,
              'reactions': null,
              'audio': {
                'mime_type': 'audio/webm',
                'duration_ms': 1800,
                'size_bytes': 120,
                'url': '/messages/29/audio',
              },
              'sender': {'id': 1, 'name': 'Elena Cruz', 'preferred_language': 'en'},
            },
          ],
          'meta': {
            'current_page': 1,
            'last_page': 1,
            'total': 2,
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

    expect(find.text('Pre-5D text message'), findsOneWidget);
    expect(find.text('Pre-5D voice message'), findsOneWidget);
  });

  testWidgets(
      'Quick reactions, More emoji picker, reaction pills on text/voice, switching, removing, in-flight guard, and error handling',
      (tester) async {
    int reactionRequests = 0;
    bool failNextReaction = false;
    Completer<void>? slowGate;

    String? textMyReaction;
    final textReactions = <Map<String, dynamic>>[];

    String? voiceMyReaction;
    final voiceReactions = <Map<String, dynamic>>[];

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
        return _utf8Json({
          'conversations': [
            {
              'id': 10,
              'name': 'Damasing Family',
              'family_group_id': 1,
              'family_group_name': 'Damasing Family',
              'members_count': 2,
            },
          ],
        });
      }
      if (request.url.path.endsWith('/conversations/10/messages')) {
        return _utf8Json({
          'conversation': {
            'id': 10,
            'name': 'Damasing Family',
            'family_group_id': 1,
          },
          'messages': [
            {
              'id': 101,
              'conversation_id': 10,
              'type': 'text',
              'body': 'Kaon na ta!',
              'my_reaction': textMyReaction,
              'reactions': textReactions,
              'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'hil'},
            },
            {
              'id': 102,
              'conversation_id': 10,
              'type': 'voice',
              'body': '',
              'transcript': 'Maayong aga!',
              'processing_status': 'completed',
              'my_reaction': voiceMyReaction,
              'reactions': voiceReactions,
              'audio': {
                'mime_type': 'audio/webm',
                'duration_ms': 2000,
                'size_bytes': 128,
                'url': '/messages/102/audio',
              },
              'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'hil'},
            },
          ],
          'pinned_messages': [],
          'meta': {
            'current_page': 1,
            'last_page': 1,
            'total': 2,
            'has_more': false,
          },
        });
      }

      if (request.url.path == '/api/messages/101/reaction' &&
          request.method == 'PUT') {
        reactionRequests++;
        if (slowGate != null) {
          await slowGate.future;
        }
        if (failNextReaction) {
          failNextReaction = false;
          return _utf8Json({'message': 'Unable to save reaction.'}, 500);
        }
        final emoji =
            (jsonDecode(request.body) as Map<String, dynamic>)['emoji']
                .toString();
        if (textMyReaction == emoji) {
          textMyReaction = null;
          textReactions.clear();
        } else {
          textMyReaction = emoji;
          textReactions
            ..clear()
            ..add({'emoji': emoji, 'count': 1, 'reacted_by_me': true});
        }
        return _utf8Json({
          'message': {
            'id': 101,
            'conversation_id': 10,
            'type': 'text',
            'body': 'Kaon na ta!',
            'my_reaction': textMyReaction,
            'reactions': textReactions,
            'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'hil'},
          },
        });
      }

      if (request.url.path == '/api/messages/102/reaction' &&
          request.method == 'PUT') {
        reactionRequests++;
        final emoji =
            (jsonDecode(request.body) as Map<String, dynamic>)['emoji']
                .toString();
        if (voiceMyReaction == emoji) {
          voiceMyReaction = null;
          voiceReactions.clear();
        } else {
          voiceMyReaction = emoji;
          voiceReactions
            ..clear()
            ..add({'emoji': emoji, 'count': 1, 'reacted_by_me': true});
        }
        return _utf8Json({
          'message': {
            'id': 102,
            'conversation_id': 10,
            'type': 'voice',
            'body': '',
            'transcript': 'Maayong aga!',
            'processing_status': 'completed',
            'my_reaction': voiceMyReaction,
            'reactions': voiceReactions,
            'audio': {
              'mime_type': 'audio/webm',
              'duration_ms': 2000,
              'size_bytes': 128,
              'url': '/messages/102/audio',
            },
            'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'hil'},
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
    await appState.loadConversations();

    await tester.pumpWidget(
      FamilyTalkApp(appState: appState, initialLocation: '/conversations/10'),
    );
    await tester.pumpAndSettle();

    // 1. Long-press text message -> quick reaction bar + existing menu items
    await tester.longPress(find.text('Kaon na ta!'));
    await tester.pumpAndSettle();
    expect(find.text('👍'), findsOneWidget);
    expect(find.text('❤️'), findsOneWidget);
    expect(find.text('Reply'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('AI Assistant'), findsOneWidget);

    await tester.tap(find.text('❤️'));
    await tester.pumpAndSettle();
    expect(find.text('❤️'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    // Verify current user's reaction pill uses chatAccent styling
    final pillContainer = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('❤️'),
            matching: find.byType(Container),
          )
          .first,
    );
    final pillDecoration = pillContainer.decoration as BoxDecoration;
    expect(
      (pillDecoration.border as Border).top.color,
      AppColors.chatAccent,
    );

    // 2. Switch reaction via quick bar
    await tester.longPress(find.text('Kaon na ta!'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('😂'));
    await tester.pumpAndSettle();
    expect(find.text('😂'), findsOneWidget);
    expect(find.text('❤️'), findsNothing);

    // 3. In-flight duplicate tap guard on pill
    final beforeGuardCount = reactionRequests;
    slowGate = Completer<void>();
    await tester.tap(find.text('😂'));
    await tester.pump();
    await tester.tap(find.text('😂'));
    await tester.pump();
    expect(reactionRequests, beforeGuardCount + 1);
    slowGate.complete();
    slowGate = null;
    await tester.pumpAndSettle();
    expect(find.text('😂'), findsNothing);

    // 4. More (+) opens existing EmojiPicker and does NOT enter composer
    await tester.longPress(find.text('Maayong aga!'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More reactions'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(EmojiPicker), findsOneWidget);
    await tester.tap(find.text('😀').first);
    await tester.pumpAndSettle();

    expect(find.text('😀'), findsOneWidget);
    final composerField = tester.widget<TextField>(find.byType(TextField).last);
    expect(composerField.controller?.text ?? '', isEmpty);

    // 5. API failure keeps previous state and surfaces error snackbar
    failNextReaction = true;
    await tester.longPress(find.text('Kaon na ta!'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('🙏'));
    await tester.pumpAndSettle();
    expect(find.text('Unable to save reaction.'), findsOneWidget);
    expect(find.text('🙏'), findsNothing);
  });
}
