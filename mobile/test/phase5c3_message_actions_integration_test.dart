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
  Future<void> dispose() async {
    await _controller.close();
  }
}

class _TestVoiceRecorder implements VoiceRecorderService {
  @override
  Future<bool> startRecording() async => true;

  @override
  Future<RecordedAudio?> stopRecording({required int elapsedMs}) async =>
      RecordedAudio(
        bytes: Uint8List.fromList([1, 2, 3, 4]),
        mimeType: 'audio/webm',
        durationMs: elapsedMs > 0 ? elapsedMs : 2500,
      );

  @override
  Future<void> cancelRecording() async {}

  @override
  Future<void> cleanupTemp(String? tempPath) async {}

  @override
  Future<void> dispose() async {}
}

AppState _createTestAppState({
  required MockClient client,
}) {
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

Future<void> _signInAndOpenChat(
  WidgetTester tester,
  AppState appState,
) async {
  await appState.signIn(email: 'elena@example.com', password: 'password123');
  await appState.loadConversations();

  await tester.pumpWidget(
    FamilyTalkApp(
      appState: appState,
      initialLocation: '/conversations/10',
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  test('ChatMessage, MessagePage, and ConversationSummary parse Phase 5C-2 fields', () {
    final page = MessagePage.fromJson({
      'conversation': {
        'id': 10,
        'name': 'Damasing Family',
        'family_group_id': 1,
      },
      'messages': [
        {
          'id': 50,
          'conversation_id': 10,
          'type': 'text',
          'body': 'Yes, coming now!',
          'is_unsent': false,
          'is_pinned': true,
          'pinned_at': '2026-12-03T12:00:00Z',
          'pinned_by': {'id': 2, 'name': 'Miguel'},
          'reply_to': {
            'id': 49,
            'sender_name': 'Lola Rosa',
            'type': 'voice',
            'preview': 'Kaon na ta.',
            'is_unsent': false,
          },
          'sender': {'id': 1, 'name': 'Elena', 'preferred_language': 'en'},
          'created_at': '2026-12-03T11:59:00Z',
        },
        {
          'id': 51,
          'conversation_id': 10,
          'type': 'text',
          'body': 'This message was unsent.',
          'is_unsent': true,
          'is_pinned': false,
          'reply_to': {
            'id': 48,
            'sender_name': 'Miguel',
            'type': 'text',
            'preview': 'Original message unavailable.',
            'is_unsent': false,
          },
          'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'fil'},
          'created_at': '2026-12-03T12:01:00Z',
        },
      ],
      'pinned_messages': [
        {
          'id': 50,
          'conversation_id': 10,
          'type': 'text',
          'body': 'Yes, coming now!',
          'is_pinned': true,
          'sender': {'id': 1, 'name': 'Elena', 'preferred_language': 'en'},
        },
      ],
      'meta': {'current_page': 1, 'last_page': 1, 'total': 2, 'has_more': false},
    });

    expect(page.messages.length, 2);
    expect(page.pinnedMessages.length, 1);
    expect(page.messages[0].isPinned, isTrue);
    expect(page.messages[0].pinnedBy?.name, 'Miguel');
    expect(page.messages[0].replyTo?.senderName, 'Lola Rosa');
    expect(page.messages[0].replyTo?.isVoice, isTrue);
    expect(page.messages[0].replyTo?.preview, 'Kaon na ta.');
    expect(page.messages[1].isUnsent, isTrue);
    expect(page.messages[1].replyTo?.preview, 'Original message unavailable.');

    final summary = ConversationSummary.fromJson({
      'id': 10,
      'name': 'Damasing Family',
      'family_group_id': 1,
      'family_group_name': 'Damasing Family',
      'members_count': 3,
      'pinned_messages_count': 2,
    });
    expect(summary.pinnedMessagesCount, 2);
  });

  test('ConversationRepository sends reply_to_message_id for both text and voice', () async {
    int? capturedTextReplyId;
    String? capturedVoiceReplyId;

    final client = MockClient((request) async {
      if (request.url.path == '/api/conversations/10/messages') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        capturedTextReplyId = body['reply_to_message_id'] as int?;
        return http.Response(
          jsonEncode({
            'message': {
              'id': 101,
              'conversation_id': 10,
              'type': 'text',
              'body': body['body'],
              'reply_to': {
                'id': 50,
                'sender_name': 'Miguel',
                'type': 'text',
                'preview': 'Hello',
                'is_unsent': false,
              },
              'sender': {'id': 1, 'name': 'Elena', 'preferred_language': 'en'},
            },
          }),
          201,
        );
      }

      if (request.url.path == '/api/conversations/10/voice-messages') {
        final match = RegExp(
          r'name="reply_to_message_id"\r\n\r\n(\d+)',
        ).firstMatch(request.body);
        capturedVoiceReplyId = match?.group(1);
        return http.Response(
          jsonEncode({
            'message': {
              'id': 102,
              'conversation_id': 10,
              'type': 'voice',
              'body': '',
              'audio': {
                'mime_type': 'audio/webm',
                'duration_ms': 2000,
                'size_bytes': 4,
                'url': '/messages/102/audio',
              },
              'reply_to': {
                'id': 50,
                'sender_name': 'Miguel',
                'type': 'text',
                'preview': 'Hello',
                'is_unsent': false,
              },
              'sender': {'id': 1, 'name': 'Elena', 'preferred_language': 'en'},
            },
          }),
          201,
        );
      }
      return http.Response('{}', 404);
    });

    final repo = ConversationRepository(
      apiClient: ApiClient(baseUrl: 'http://localhost/api', httpClient: client),
    );

    final textReply = await repo.sendMessage(
      token: 'tok',
      conversationId: 10,
      body: 'Replying!',
      replyToMessageId: 50,
    );
    expect(capturedTextReplyId, 50);
    expect(textReply.replyTo?.senderName, 'Miguel');

    final voiceReply = await repo.sendVoiceMessage(
      token: 'tok',
      conversationId: 10,
      audioBytes: Uint8List.fromList([1, 2, 3, 4]),
      mimeType: 'audio/webm',
      durationMs: 2000,
      replyToMessageId: 50,
    );
    expect(capturedVoiceReplyId, '50');
    expect(voiceReply.replyTo?.id, 50);
  });

  testWidgets(
      'Persistent replies render after refresh, and unsent/unavailable replies render safely',
      (tester) async {
    final storedMessages = <Map<String, dynamic>>[
      {
        'id': 10,
        'conversation_id': 10,
        'type': 'text',
        'body': 'Dinner is ready!',
        'is_unsent': false,
        'is_pinned': false,
        'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'fil'},
        'created_at': '2026-12-03T10:00:00Z',
      },
      {
        'id': 11,
        'conversation_id': 10,
        'type': 'text',
        'body': 'Got it!',
        'is_unsent': false,
        'is_pinned': false,
        'reply_to': {
          'id': 9,
          'sender_name': 'Lola Rosa',
          'type': 'text',
          'preview': 'This message was unsent.',
          'is_unsent': true,
        },
        'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'fil'},
        'created_at': '2026-12-03T10:01:00Z',
      },
    ];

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
                'pinned_messages_count': 0,
              },
            ],
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/conversations/10/messages') &&
          request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'conversation': {
              'id': 10,
              'name': 'Damasing Family',
              'family_group_id': 1,
            },
            'messages': storedMessages,
            'pinned_messages': [],
            'meta': {'current_page': 1, 'last_page': 1, 'total': storedMessages.length, 'has_more': false},
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/conversations/10/messages') &&
          request.method == 'POST') {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        final created = {
          'id': 12,
          'conversation_id': 10,
          'type': 'text',
          'body': payload['body'],
          'is_unsent': false,
          'is_pinned': false,
          'reply_to': payload['reply_to_message_id'] == 10
              ? {
                  'id': 10,
                  'sender_name': 'Miguel',
                  'type': 'text',
                  'preview': 'Dinner is ready!',
                  'is_unsent': false,
                }
              : null,
          'sender': {'id': 1, 'name': 'Elena Cruz', 'preferred_language': 'en'},
          'created_at': '2026-12-03T10:02:00Z',
        };
        storedMessages.add(created);
        return http.Response(jsonEncode({'message': created}), 201);
      }
      return http.Response('{}', 404);
    });

    final appState = _createTestAppState(client: client);
    await _signInAndOpenChat(tester, appState);

    expect(find.text('This message was unsent.'), findsOneWidget);

    // Trigger Reply on Miguel's message
    await tester.longPress(find.text('Dinner is ready!'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reply'));
    await tester.pumpAndSettle();

    expect(find.text('Replying to Miguel'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'Be right there!');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    expect(find.text('You replied to Miguel'), findsOneWidget);
    expect(find.text('Be right there!'), findsOneWidget);

    // Refresh conversation and confirm reply quote persists
    await tester.tap(find.byTooltip('Refresh messages'));
    await tester.pumpAndSettle();
    expect(find.text('You replied to Miguel'), findsOneWidget);
  });

  testWidgets(
      'Pin/Unpin, Delete for me, Unsend with 15-min error, Forward, Report validation, and Reminder validation',
      (tester) async {
    bool isPinned = false;
    bool reportSubmitted = false;
    String? forwardedDestId;
    String? reminderNote;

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
                'pinned_messages_count': isPinned ? 1 : 0,
              },
              {
                'id': 20,
                'name': 'Weekend Plans',
                'family_group_id': 2,
                'family_group_name': 'Weekend Plans',
                'members_count': 2,
                'pinned_messages_count': 0,
              },
            ],
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/conversations/10/messages') &&
          request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'conversation': {
              'id': 10,
              'name': 'Damasing Family',
              'family_group_id': 1,
            },
            'messages': [
              {
                'id': 200,
                'conversation_id': 10,
                'type': 'text',
                'body': 'Other user message',
                'is_unsent': false,
                'is_pinned': isPinned,
                'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'fil'},
                'created_at': '2026-12-03T10:00:00Z',
              },
              {
                'id': 201,
                'conversation_id': 10,
                'type': 'text',
                'body': 'My own message',
                'is_unsent': false,
                'is_pinned': false,
                'sender': {'id': 1, 'name': 'Elena Cruz', 'preferred_language': 'en'},
                'created_at': '2026-12-03T10:01:00Z',
              },
              {
                'id': 202,
                'conversation_id': 10,
                'type': 'text',
                'body': 'Old message past window',
                'is_unsent': false,
                'is_pinned': false,
                'sender': {'id': 1, 'name': 'Elena Cruz', 'preferred_language': 'en'},
                'created_at': '2026-12-03T09:00:00Z',
              },
            ],
            'pinned_messages': [],
            'meta': {'current_page': 1, 'last_page': 1, 'total': 3, 'has_more': false},
          }),
          200,
        );
      }

      if (request.url.path == '/api/messages/200/pin' && request.method == 'POST') {
        isPinned = true;
        return http.Response(
          jsonEncode({
            'message': {
              'id': 200,
              'conversation_id': 10,
              'type': 'text',
              'body': 'Other user message',
              'is_unsent': false,
              'is_pinned': true,
              'pinned_by': {'id': 1, 'name': 'Elena Cruz'},
              'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'fil'},
            },
          }),
          200,
        );
      }

      if (request.url.path == '/api/messages/200/pin' && request.method == 'DELETE') {
        isPinned = false;
        return http.Response(
          jsonEncode({
            'message': {
              'id': 200,
              'conversation_id': 10,
              'type': 'text',
              'body': 'Other user message',
              'is_unsent': false,
              'is_pinned': false,
              'pinned_by': null,
              'sender': {'id': 2, 'name': 'Miguel', 'preferred_language': 'fil'},
            },
          }),
          200,
        );
      }

      if (request.url.path == '/api/messages/200/forward') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        forwardedDestId = body['destination_conversation_id']?.toString();
        return http.Response(
          jsonEncode({
            'message': {
              'id': 300,
              'conversation_id': 20,
              'type': 'text',
              'body': 'Other user message',
              'sender': {'id': 1, 'name': 'Elena Cruz', 'preferred_language': 'en'},
            },
          }),
          201,
        );
      }

      if (request.url.path == '/api/messages/200/report') {
        if (reportSubmitted) {
          return http.Response(
            jsonEncode({'message': 'You have already reported this message.'}),
            422,
          );
        }
        reportSubmitted = true;
        return http.Response(
          jsonEncode({
            'report': {
              'id': 1,
              'message_id': 200,
              'reason': 'spam',
            },
          }),
          201,
        );
      }

      if (request.url.path == '/api/messages/200/reminders') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        reminderNote = body['note']?.toString();
        return http.Response(
          jsonEncode({
            'reminder': {
              'id': 1,
              'message_id': 200,
              'remind_at': body['remind_at'],
              'note': reminderNote,
            },
          }),
          201,
        );
      }

      if (request.url.path == '/api/messages/201/unsend') {
        return http.Response(
          jsonEncode({
            'message': {
              'id': 201,
              'conversation_id': 10,
              'type': 'text',
              'body': 'This message was unsent.',
              'is_unsent': true,
              'is_pinned': false,
              'sender': {'id': 1, 'name': 'Elena Cruz', 'preferred_language': 'en'},
            },
          }),
          200,
        );
      }

      if (request.url.path == '/api/messages/202/unsend') {
        return http.Response(
          jsonEncode({
            'message': 'Messages can only be unsent within 15 minutes.',
          }),
          422,
        );
      }

      if (request.url.path == '/api/messages/200' && request.method == 'DELETE') {
        return http.Response(
          jsonEncode({
            'message': 'Message deleted for you.',
            'deleted_message_id': 200,
          }),
          200,
        );
      }

      return http.Response('{}', 404);
    });

    final appState = _createTestAppState(client: client);
    await _signInAndOpenChat(tester, appState);

    // 1. Pin other user's message & verify Unsend is NOT shown for other user's message
    await tester.longPress(find.text('Other user message'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Unsend'), findsNothing);
    await tester.tap(find.text('Pin'));
    await tester.pumpAndSettle();
    expect(find.text('Pinned message'), findsOneWidget);

    // Unpin from pinned bar
    await tester.tap(find.byTooltip('Unpin message'));
    await tester.pumpAndSettle();
    expect(find.text('Pinned message'), findsNothing);

    // 2. Forward to Weekend Plans
    await tester.longPress(find.text('Other user message'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forward'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekend Plans').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm forward'), findsOneWidget);
    await tester.tap(find.text('Forward'));
    await tester.pumpAndSettle();
    expect(forwardedDestId, '20');

    // 3. Report validation (must select a reason) + submit
    await tester.longPress(find.text('Other user message'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit report'));
    await tester.pumpAndSettle();
    expect(find.text('Please select a reason for reporting.'), findsOneWidget);

    await tester.tap(find.text('Spam'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit report'));
    await tester.pumpAndSettle();
    expect(reportSubmitted, isTrue);

    // 4. Reminder dialog (shows notification-not-implemented note and saves)
    await tester.longPress(find.text('Other user message'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set reminder'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Push notification delivery is not implemented yet'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).last, 'Call Miguel');
    await tester.tap(find.text('Save reminder'));
    await tester.pumpAndSettle();
    expect(reminderNote, 'Call Miguel');

    // 5. Unsend own message
    await tester.longPress(find.text('My own message'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unsend'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Unsend'));
    await tester.pumpAndSettle();
    expect(find.text('This message was unsent.'), findsOneWidget);

    // 6. Unsend past 15-min window shows backend error
    await tester.longPress(find.text('Old message past window'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unsend'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Unsend'));
    await tester.pumpAndSettle();
    expect(
      find.text('Messages can only be unsent within 15 minutes.'),
      findsOneWidget,
    );

    // 7. Delete for me removes message from current user's view
    await tester.longPress(find.text('Other user message'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Other family members will still see their copy'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Delete for me'));
    await tester.pumpAndSettle();
    expect(find.text('Other user message'), findsNothing);
  });
}
