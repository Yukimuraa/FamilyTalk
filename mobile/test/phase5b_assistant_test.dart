import 'dart:async';
import 'dart:convert';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/assistant_models.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/family_groups/data/family_group_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

AppState _createAssistantTestAppState(MockClient client) {
  final api = ApiClient(baseUrl: 'http://localhost/api', httpClient: client);
  return AppState(
    authRepository: AuthRepository(apiClient: api),
    familyGroupRepository: FamilyGroupRepository(apiClient: api),
    conversationRepository: ConversationRepository(apiClient: api),
    themeStorage: InMemoryThemeStorage(),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  test('Assistant models parse valid and malformed JSON safely', () {
    final explain = AssistantExplainResult.fromJson({
      'explanation': 'They are inviting you to eat.',
      'key_phrases': [
        {'phrase': 'Kaon na ta', 'meaning': 'Let us eat now.'},
        'malformed-item',
        {'phrase': '', 'meaning': ''},
      ],
      'mode': 'slang',
      'target_language': 'en',
      'model': 'gemini-3.5-flash-lite',
    });
    expect(explain.explanation, 'They are inviting you to eat.');
    expect(explain.keyPhrases.length, 1);
    expect(explain.keyPhrases.first.phrase, 'Kaon na ta');
    expect(explain.mode, 'slang');

    final emptyExplain = AssistantExplainResult.fromJson(const {});
    expect(emptyExplain.explanation, '');
    expect(emptyExplain.keyPhrases, isEmpty);
    expect(emptyExplain.targetLanguage, 'en');

    final suggest = AssistantSuggestRepliesResult.fromJson({
      'suggestions': [
        {'reply': 'Huo, mauli na ko.', 'tone': 'warm'},
        {'reply': ''},
      ],
      'target_language': 'hil',
    });
    expect(suggest.suggestions.length, 1);
    expect(suggest.suggestions.first.reply, 'Huo, mauli na ko.');
    expect(suggest.targetLanguage, 'hil');

    final rewrite = AssistantRewriteResult.fromJson({
      'rewritten_text': 'Hi! Just checking in.',
      'tone': 'polite',
      'target_language': 'en',
    });
    expect(rewrite.rewrittenText, 'Hi! Just checking in.');
    expect(rewrite.tone, 'polite');
  });

  test('ConversationRepository calls exact assistant endpoints and payloads',
      () async {
    final captured = <Map<String, dynamic>>[];

    final client = MockClient((request) async {
      captured.add({
        'method': request.method,
        'path': request.url.path,
        'body': jsonDecode(request.body),
      });
      if (request.url.path.endsWith('/assistant/explain')) {
        return http.Response(
          jsonEncode({
            'explanation': 'Simple meaning',
            'key_phrases': [],
            'mode': 'simpler',
            'target_language': 'fil',
            'model': 'gemini-3.5-flash-lite',
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/assistant/suggest-replies')) {
        return http.Response(
          jsonEncode({
            'suggestions': [
              {'reply': 'Sige po!', 'tone': 'polite'},
            ],
            'target_language': 'fil',
            'model': 'gemini-3.5-flash-lite',
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'rewritten_text': 'Kamusta po kayo?',
          'tone': 'polite',
          'target_language': 'fil',
          'model': 'gemini-3.5-flash-lite',
        }),
        200,
      );
    });

    final repo = ConversationRepository(
      apiClient: ApiClient(baseUrl: 'http://localhost/api', httpClient: client),
    );

    await repo.explainMessage(
      token: 'tok',
      messageId: 42,
      mode: 'simpler',
      targetLanguage: 'fil',
    );
    await repo.suggestReplies(
      token: 'tok',
      messageId: 42,
      targetLanguage: 'fil',
      tone: 'polite',
    );
    await repo.rewriteDraft(
      token: 'tok',
      conversationId: 7,
      draft: 'Kumusta?',
      tone: 'polite',
      targetLanguage: 'fil',
    );

    expect(captured[0]['path'], '/api/messages/42/assistant/explain');
    expect(captured[0]['body'], {'mode': 'simpler', 'target_language': 'fil'});

    expect(captured[1]['path'], '/api/messages/42/assistant/suggest-replies');
    expect(captured[1]['body'], {'target_language': 'fil', 'tone': 'polite'});

    expect(captured[2]['path'], '/api/conversations/7/assistant/rewrite');
    expect(captured[2]['body'], {
      'draft': 'Kumusta?',
      'tone': 'polite',
      'target_language': 'fil',
    });
  });

  testWidgets(
      'ChatScreen AI assistant supports explain, suggest-replies insertion, rewrite insertion, voice transcript guard, and error states without auto-sending',
      (tester) async {
    var sendMessageCalls = 0;
    var explainCalls = 0;
    var suggestCalls = 0;
    var rewriteCalls = 0;
    Completer<http.Response>? pendingExplain;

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
      if (request.url.path.endsWith('/conversations/5/messages') &&
          request.method == 'GET') {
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
                'processing_status': 'pending',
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
            ],
            'meta': {
              'current_page': 1,
              'last_page': 1,
              'per_page': 30,
              'total': 2,
              'has_more': false,
            },
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/conversations/5/messages') &&
          request.method == 'POST') {
        sendMessageCalls++;
        return http.Response('{}', 201);
      }
      if (request.url.path.endsWith('/messages/1/assistant/explain')) {
        explainCalls++;
        if (pendingExplain != null) {
          return pendingExplain.future;
        }
        return http.Response(
          jsonEncode({
            'explanation': 'She is asking everyone to eat together.',
            'key_phrases': [
              {'phrase': 'Kaon na ta', 'meaning': 'Let us eat now.'},
            ],
            'mode': 'simpler',
            'target_language': 'en',
            'model': 'gemini-3.5-flash-lite',
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/messages/1/assistant/suggest-replies')) {
        suggestCalls++;
        if (suggestCalls == 1) {
          return http.Response(
            jsonEncode({'message': 'Quota exceeded'}),
            429,
          );
        }
        return http.Response(
          jsonEncode({
            'suggestions': [
              {'reply': 'Huo Lola, maabot na kami!', 'tone': 'warm'},
            ],
            'target_language': 'hil',
            'model': 'gemini-3.5-flash-lite',
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/conversations/5/assistant/rewrite')) {
        rewriteCalls++;
        if (rewriteCalls == 1) {
          return http.Response(jsonEncode({'message': 'Timeout'}), 504);
        }
        return http.Response(
          jsonEncode({
            'rewritten_text': 'Hi Lola, I will be right there!',
            'tone': 'polite',
            'target_language': 'en',
            'model': 'gemini-3.5-flash-lite',
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    final appState = _createAssistantTestAppState(client);
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: '/conversations/5',
      ),
    );
    await tester.pumpAndSettle();

    // 1. Pending voice message blocks assistant cleanly without API calls.
    final assistButtons = find.byIcon(Icons.auto_awesome_outlined);
    expect(assistButtons, findsNWidgets(2));
    await tester.tap(assistButtons.at(1));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Voice transcript is not ready yet. Wait for transcription to finish before using AI assistance.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    // 2. Open assistant on text message -> loading & duplicate-request guard.
    pendingExplain = Completer<http.Response>();
    await tester.tap(assistButtons.first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Explain simply'));
    await tester.pump();
    // Second tap while loading must not fire a duplicate HTTP request.
    await tester.tap(find.text('Explain simply'));
    await tester.pump();
    expect(explainCalls, 1);
    expect(find.text('Thinking...'), findsOneWidget);

    pendingExplain.complete(
      http.Response(
        jsonEncode({
          'explanation': 'She is asking everyone to eat together.',
          'key_phrases': [
            {'phrase': 'Kaon na ta', 'meaning': 'Let us eat now.'},
          ],
          'mode': 'simpler',
          'target_language': 'en',
          'model': 'gemini-3.5-flash-lite',
        }),
        200,
      ),
    );
    pendingExplain = null;
    await tester.pumpAndSettle();
    expect(find.text('She is asking everyone to eat together.'), findsOneWidget);
    expect(find.text('Kaon na ta'), findsOneWidget);

    // 3. Suggest replies: 429 error -> Retry -> insert into composer without sending.
    await tester.tap(find.text('Suggest replies'));
    await tester.pumpAndSettle();
    expect(
      find.text('AI assistant rate limit reached. Please wait a moment and try again.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Huo Lola, maabot na kami!'), findsOneWidget);

    await tester.tap(find.text('Huo Lola, maabot na kami!'));
    await tester.pumpAndSettle();
    expect(find.text('Huo Lola, maabot na kami!'), findsOneWidget);
    expect(sendMessageCalls, 0);

    // 4. Draft rewrite: 504 timeout -> Retry -> Use Draft -> no auto-send.
    await tester.tap(find.byTooltip('Rewrite draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Polite'));
    await tester.pump();
    await tester.tap(find.text('Rewrite'));
    await tester.pumpAndSettle();
    expect(find.text('AI assistant timed out. Please try again.'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Hi Lola, I will be right there!'), findsOneWidget);

    await tester.tap(find.text('Use Draft'));
    await tester.pumpAndSettle();
    expect(find.text('Hi Lola, I will be right there!'), findsOneWidget);
    expect(sendMessageCalls, 0);
  });

  testWidgets('Assistant error mapping handles 422 and 503 cleanly',
      (tester) async {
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
                'body': 'Hello',
                'created_at': '2026-12-03T06:00:00Z',
                'sender': {
                  'id': 2,
                  'name': 'Lola Rosa',
                  'preferred_language': 'hil',
                },
              },
            ],
            'meta': {
              'current_page': 1,
              'last_page': 1,
              'per_page': 30,
              'total': 1,
              'has_more': false,
            },
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/assistant/explain')) {
        return http.Response(
          jsonEncode({'message': 'Voice message transcript is not available yet.'}),
          422,
        );
      }
      if (request.url.path.endsWith('/assistant/suggest-replies')) {
        return http.Response(
          jsonEncode({'message': 'Provider unavailable'}),
          503,
        );
      }
      return http.Response('{}', 404);
    });

    final appState = _createAssistantTestAppState(client);
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: '/conversations/5',
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.auto_awesome_outlined).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Explain simply'));
    await tester.pumpAndSettle();
    expect(
      find.text('Voice message transcript is not available yet.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Suggest replies'));
    await tester.pumpAndSettle();
    expect(
      find.text('AI assistant is temporarily unavailable. Please try again.'),
      findsOneWidget,
    );
  });
}
