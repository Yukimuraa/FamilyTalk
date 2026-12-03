import 'dart:async';
import 'dart:convert';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/core/theme/app_theme.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/conversations/data/voice_player_service.dart';
import 'package:familytalk/features/conversations/data/voice_recorder_service.dart';
import 'package:familytalk/features/conversations/presentation/widgets/emoji_picker_sheet.dart';
import 'package:familytalk/features/conversations/presentation/widgets/message_composer.dart';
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

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  test('insertEmojiAtCursor inserts at cursor, replaces selection, and preserves surrounding text', () {
    final controller = TextEditingController(text: 'Hello world');
    controller.selection = const TextSelection.collapsed(offset: 5);

    insertEmojiAtCursor(controller, '😊');
    expect(controller.text, 'Hello😊 world');
    expect(controller.selection.baseOffset, 7);

    insertEmojiAtCursor(controller, '❤️');
    expect(controller.text, 'Hello😊❤️ world');

    // Replace selected range
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
    insertEmojiAtCursor(controller, '👋');
    expect(controller.text, '👋😊❤️ world');

    // Invalid selection appends to end
    controller.selection = const TextSelection.collapsed(offset: -1);
    insertEmojiAtCursor(controller, '🎉');
    expect(controller.text, '👋😊❤️ world🎉');
  });

  testWidgets(
      'Emoji button opens picker, inserts multiple emojis, supports search and category switching in Light and Dark themes',
      (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final controller = TextEditingController(text: 'Kumusta ');
      controller.selection = TextSelection.collapsed(
        offset: controller.text.length,
      );
      int sendCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MessageComposer(
                controller: controller,
                isSending: false,
                onSend: () => sendCalls++,
                createRecorder: () => _TestVoiceRecorder(),
                createPlayer: () => _TestVoicePlayer(),
                onSendVoice: (_) async {},
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byTooltip('Emoji'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(EmojiPicker), findsOneWidget);

      // Tap two emojis and verify neither auto-sends
      await tester.tap(find.text('😀').first);
      await tester.pump();
      await tester.tap(find.text('😄').first);
      await tester.pump();
      expect(controller.text, 'Kumusta 😀😄');
      expect(sendCalls, 0);

      // Category switching (e.g. Animals / Flags icon in tab bar)
      final tabs = find.descendant(
        of: find.byType(TabBar),
        matching: find.byType(Tab),
      );
      expect(tabs, findsWidgets);
      await tester.tap(tabs.at(2));
      await tester.pumpAndSettle();

      // Search inside emoji picker
      await tester.tap(find.byIcon(Icons.search).first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(EmojiPicker),
          matching: find.byType(TextField),
        ),
        'heart',
      );
      await tester.pumpAndSettle();
      expect(find.byType(EmojiPicker), findsOneWidget);

      // Close picker
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      controller.dispose();
    }
  });

  testWidgets(
      'Emojis work in normal messages, persistent replies, and copy action',
      (tester) async {
    String? copiedText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copiedText = (call.arguments as Map)['text']?.toString();
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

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
      if (request.url.path.endsWith('/conversations')) {
        return http.Response(
          jsonEncode({
            'conversations': [
              {
                'id': 10,
                'name': 'Damasing Family',
                'family_group_id': 1,
                'family_group_name': 'Damasing Family',
                'members_count': 2,
              },
            ],
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/conversations/10/messages') &&
          request.method == 'GET') {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'conversation': {
                'id': 10,
                'name': 'Damasing Family',
                'family_group_id': 1,
              },
              'messages': [
                {
                  'id': 1,
                  'conversation_id': 10,
                  'type': 'text',
                  'body': 'Kaon na ta! 🍲😊',
                  'sender': {
                    'id': 2,
                    'name': 'Miguel',
                    'preferred_language': 'hil',
                  },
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
      if (request.url.path.endsWith('/conversations/10/messages') &&
          request.method == 'POST') {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'message': {
                'id': 2,
                'conversation_id': 10,
                'type': 'text',
                'body': payload['body'],
                'reply_to': payload['reply_to_message_id'] == 1
                    ? {
                        'id': 1,
                        'sender_name': 'Miguel',
                        'type': 'text',
                        'preview': 'Kaon na ta! 🍲😊',
                        'is_unsent': false,
                      }
                    : null,
                'sender': {
                  'id': 1,
                  'name': 'Elena Cruz',
                  'preferred_language': 'en',
                },
              },
            }),
          ),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('{}', 404);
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

    // Copy emoji message
    await tester.longPress(find.text('Kaon na ta! 🍲😊'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copiedText, 'Kaon na ta! 🍲😊');

    // Let the floating SnackBar dismiss so it doesn't obscure the composer bar.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // Reply with emoji
    await tester.longPress(find.text('Kaon na ta! 🍲😊'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reply'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Emoji'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('😀').first);
    await tester.pump();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(find.text('You replied to Miguel'), findsOneWidget);
    expect(find.text('😀'), findsOneWidget);
  });
}
