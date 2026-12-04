import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/constants/app_languages.dart';
import 'package:familytalk/core/routing/app_router.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/reaction_sound_service.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_models.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/conversations/data/voice_player_service.dart';
import 'package:familytalk/features/conversations/data/voice_recorder_service.dart';
import 'package:familytalk/features/conversations/presentation/chat_screen.dart';
import 'package:familytalk/features/family_groups/data/family_group_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SpyReactionSoundPlayer implements ReactionSoundPlayer {
  int playCount = 0;
  bool disposed = false;

  @override
  Future<void> playPop() async {
    playCount += 1;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class _NoopVoicePlayer implements VoicePlayerService {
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

class _NoopVoiceRecorder implements VoiceRecorderService {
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

ChatMessage _buildMessage({
  required int id,
  required int senderId,
  List<MessageReactionSummary> reactions = const [],
  String? myReaction,
  String type = 'text',
  String processingStatus = 'none',
}) {
  return ChatMessage(
    id: id,
    conversationId: 10,
    type: type == 'voice' ? MessageType.voice : MessageType.text,
    body: type == 'voice' ? '' : 'Hello family',
    processingStatus: VoiceProcessingStatus.fromString(processingStatus),
    sender: MessageSender(
      id: senderId,
      name: senderId == 1 ? 'Me' : 'Sister',
      preferredLanguage: AppLanguage.english,
    ),
    reactions: reactions,
    myReaction: myReaction,
  );
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  group('ReactionSoundTracker unit rules', () {
    test('plays only for genuinely new supported reactions from other users', () {
      final tracker = ReactionSoundTracker();

      // 6. Initial history loads with an old reaction -> no sound
      final initial = [
        _buildMessage(
          id: 1,
          senderId: 2,
          reactions: const [MessageReactionSummary(emoji: '👍', count: 1)],
        ),
        _buildMessage(id: 2, senderId: 1),
      ];
      tracker.seed(initial);

      // 7. Polling returns the exact same reaction -> no sound
      expect(tracker.detectNewOtherReaction(initial), isFalse);

      // 1. Another user adds a reaction to another user's message -> sound plays
      final otherAdded = [
        _buildMessage(
          id: 1,
          senderId: 2,
          reactions: const [
            MessageReactionSummary(emoji: '👍', count: 1),
            MessageReactionSummary(emoji: '❤️', count: 1),
          ],
        ),
        _buildMessage(id: 2, senderId: 1),
      ];
      expect(tracker.detectNewOtherReaction(otherAdded), isTrue);
      // Duplicate poll -> no duplicate sound
      expect(tracker.detectNewOtherReaction(otherAdded), isFalse);

      // 2. Another user reacts to the current user's message -> sound plays
      final reactedToMine = [
        otherAdded[0],
        _buildMessage(
          id: 2,
          senderId: 1,
          reactions: const [MessageReactionSummary(emoji: '😂', count: 1)],
        ),
      ];
      expect(tracker.detectNewOtherReaction(reactedToMine), isTrue);

      // 3. Current user adds their own reaction -> no sound
      final myOwnReaction = [
        otherAdded[0],
        _buildMessage(
          id: 2,
          senderId: 1,
          myReaction: '😮',
          reactions: const [
            MessageReactionSummary(emoji: '😂', count: 1),
            MessageReactionSummary(emoji: '😮', count: 1, reactedByMe: true),
          ],
        ),
      ];
      expect(tracker.detectNewOtherReaction(myOwnReaction), isFalse);

      // 5. Existing reaction replaced by another user (😂 -> 😢) -> no sound
      final replaced = [
        otherAdded[0],
        _buildMessage(
          id: 2,
          senderId: 1,
          myReaction: '😮',
          reactions: const [
            MessageReactionSummary(emoji: '😢', count: 1),
            MessageReactionSummary(emoji: '😮', count: 1, reactedByMe: true),
          ],
        ),
      ];
      expect(tracker.detectNewOtherReaction(replaced), isFalse);

      // 4. Reaction removed by another user -> no sound
      final removed = [
        otherAdded[0],
        _buildMessage(
          id: 2,
          senderId: 1,
          myReaction: '😮',
          reactions: const [
            MessageReactionSummary(emoji: '😮', count: 1, reactedByMe: true),
          ],
        ),
      ];
      expect(tracker.detectNewOtherReaction(removed), isFalse);
    });
  });

  group('ChatScreen & Settings reaction sound integration', () {
    testWidgets(
        'plays once when new reaction arrives via polling, respects disable/re-enable, lifecycle, and closed screen',
        (tester) async {
      var pollStep = 0;
      final spyPlayer = _SpyReactionSoundPlayer();
      final storage = InMemoryThemeStorage(ThemeMode.light, true);

      final client = MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/api/login')) {
          return http.Response(
            jsonEncode({
              'token': 'tok-sound',
              'user': {
                'id': 1,
                'name': 'Me',
                'email': 'me@example.com',
                'preferred_language': 'en',
              },
            }),
            200,
          );
        }
        if (path.endsWith('/api/conversations/10/messages')) {
          pollStep += 1;
          // Poll 1: initial load with pending voice message + existing old reaction
          // Poll 2: another user adds ❤️ while conversation is open
          // Poll 3: duplicate poll with same ❤️
          // Poll 4: another user adds 🙏 while app is backgrounded or sounds disabled
          // Poll 5: another user adds 😮 after sounds re-enabled
          final reactionsMsg1 = <Map<String, dynamic>>[
            {'emoji': '👍', 'count': 1, 'reacted_by_me': false},
            if (pollStep >= 2)
              {'emoji': '❤️', 'count': 1, 'reacted_by_me': false},
            if (pollStep >= 4)
              {'emoji': '🙏', 'count': 1, 'reacted_by_me': false},
            if (pollStep >= 5)
              {'emoji': '😮', 'count': 1, 'reacted_by_me': false},
          ];

          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'conversation': {
                  'id': 10,
                  'name': 'Family',
                  'family_group_id': 2,
                },
                'messages': [
                  {
                    'id': 101,
                    'conversation_id': 10,
                    'type': 'voice',
                    'body': '',
                    'processing_status': 'pending',
                    'sender': {
                      'id': 2,
                      'name': 'Sister',
                      'preferred_language': 'en',
                    },
                    'reactions': reactionsMsg1,
                    'my_reaction': null,
                  },
                ],
                'pinned_messages': [],
                'meta': {
                  'current_page': 1,
                  'last_page': 1,
                  'total': 1,
                  'has_more': false,
                },
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 404);
      });

      final api = ApiClient(httpClient: client);
      final appState = AppState(
        authRepository: AuthRepository(apiClient: api),
        familyGroupRepository: FamilyGroupRepository(apiClient: api),
        conversationRepository: ConversationRepository(apiClient: api),
        themeStorage: storage,
        playerFactory: () => _NoopVoicePlayer(),
        recorderFactory: () => _NoopVoiceRecorder(),
        reactionSoundPlayer: spyPlayer,
      );
      await appState.loadSavedTheme();
      await appState.signIn(email: 'me@example.com', password: 'password123');

      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(appState: appState, conversationId: 10),
        ),
      );
      await tester.pumpAndSettle();

      // Initial load -> no sound
      expect(spyPlayer.playCount, 0);

      // 8. Poll 2: new reaction arrives -> plays once
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(spyPlayer.playCount, 1);

      // 7. Poll 3: same reaction -> no duplicate sound
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(spyPlayer.playCount, 1);

      // 11. Disable reaction sounds -> Poll 4 -> no sound
      await appState.setReactionSoundsEnabled(false);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(spyPlayer.playCount, 1);

      // 12. Re-enable reaction sounds -> Poll 5 -> plays
      await appState.setReactionSoundsEnabled(true);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(spyPlayer.playCount, 2);

      // 10. Background app -> no sound on refresh
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      await tester.tap(find.byTooltip('Refresh messages'));
      await tester.pumpAndSettle();
      expect(spyPlayer.playCount, 2);

      // 9. Close conversation -> dispose cancels polling, no sound
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed'))));
      await tester.pump(const Duration(seconds: 4));
      expect(spyPlayer.playCount, 2);
    });

    testWidgets('Settings Reaction sounds defaults ON, toggles, and persists across restarts',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = SharedPrefsThemeStorage();
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/api/login')) {
          return http.Response(
            jsonEncode({
              'token': 'tok-settings',
              'user': {
                'id': 1,
                'name': 'Me',
                'email': 'me@example.com',
                'preferred_language': 'en',
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final appState1 = AppState(
        authRepository: AuthRepository(apiClient: ApiClient(httpClient: client)),
        themeStorage: storage,
        reactionSoundPlayer: _SpyReactionSoundPlayer(),
      );
      await appState1.loadSavedTheme();
      await appState1.signIn(email: 'me@example.com', password: 'password123');
      expect(appState1.reactionSoundsEnabled, isTrue);

      await tester.pumpWidget(
        FamilyTalkApp(
          appState: appState1,
          initialLocation: AppRoutes.settings,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Reaction sounds'), findsOneWidget);
      expect(
        find.text('Play a sound when someone reacts to a message.'),
        findsOneWidget,
      );

      // Toggle Reaction sounds OFF
      await tester.tap(find.text('Reaction sounds'));
      await tester.pumpAndSettle();
      expect(appState1.reactionSoundsEnabled, isFalse);

      // 13. Simulate app restart with new AppState reading SharedPreferences
      final appState2 = AppState(
        themeStorage: SharedPrefsThemeStorage(),
        reactionSoundPlayer: _SpyReactionSoundPlayer(),
      );
      await appState2.loadSavedTheme();
      expect(appState2.reactionSoundsEnabled, isFalse);

      // Re-enable and verify persistence
      await appState2.setReactionSoundsEnabled(true);
      final appState3 = AppState(
        themeStorage: SharedPrefsThemeStorage(),
        reactionSoundPlayer: _SpyReactionSoundPlayer(),
      );
      await appState3.loadSavedTheme();
      expect(appState3.reactionSoundsEnabled, isTrue);
    });
  });
}
