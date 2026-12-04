import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/constants/app_languages.dart';
import 'package:familytalk/core/routing/app_router.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/core/utils/date_formatters.dart';
import 'package:familytalk/core/widgets/app_avatar.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/conversations/data/voice_player_service.dart';
import 'package:familytalk/features/conversations/data/voice_recorder_service.dart';
import 'package:familytalk/features/conversations/presentation/widgets/message_composer.dart';
import 'package:familytalk/features/conversations/presentation/widgets/voice_waveform.dart';
import 'package:familytalk/features/family_groups/data/family_group_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _FakeVoiceRecorder implements VoiceRecorderService {
  _FakeVoiceRecorder({this.grantPermission = true});

  final bool grantPermission;
  bool cancelled = false;
  bool cleanedUp = false;

  @override
  Future<bool> startRecording() async => grantPermission;

  @override
  Future<RecordedAudio?> stopRecording({required int elapsedMs}) async {
    return RecordedAudio(
      bytes: Uint8List.fromList([1, 2, 3, 4]),
      mimeType: 'audio/webm',
      durationMs: 4000,
      tempPath: 'blob:http://127.0.0.1/fake-audio',
    );
  }

  @override
  Future<void> cancelRecording() async {
    cancelled = true;
  }

  @override
  Future<void> cleanupTemp(String? tempPath) async {
    if (tempPath != null) cleanedUp = true;
  }

  @override
  Future<void> dispose() async {}
}

class _FakeVoicePlayer implements VoicePlayerService {
  _FakeVoicePlayer({this.failOnPlay = false});

  final bool failOnPlay;
  final _controller = StreamController<VoicePlaybackState>.broadcast();
  bool loaded = false;
  bool playing = false;
  bool disposed = false;
  int seekCount = 0;
  Duration? lastSeek;

  @override
  Stream<VoicePlaybackState> get stateStream => _controller.stream;

  @override
  Future<void> loadBytes(Uint8List bytes, String mimeType) async {
    loaded = bytes.isNotEmpty;
    _controller.add(
      const VoicePlaybackState(
        isPlaying: false,
        duration: Duration(seconds: 4),
      ),
    );
  }

  @override
  Future<void> play() async {
    if (failOnPlay) {
      throw VoicePlayerException('Browser blocked playback.');
    }
    playing = true;
    _controller.add(
      const VoicePlaybackState(
        isPlaying: true,
        position: Duration(seconds: 1),
        duration: Duration(seconds: 4),
      ),
    );
  }

  @override
  Future<void> pause() async {
    playing = false;
    _controller.add(
      const VoicePlaybackState(
        isPlaying: false,
        position: Duration(seconds: 1),
        duration: Duration(seconds: 4),
      ),
    );
  }

  void simulateComplete() {
    playing = false;
    _controller.add(
      const VoicePlaybackState(
        isPlaying: false,
        isCompleted: true,
        position: Duration(seconds: 4),
        duration: Duration(seconds: 4),
      ),
    );
  }

  @override
  Future<void> seek(Duration position) async {
    seekCount++;
    lastSeek = position;
  }

  @override
  Future<void> stop() async {
    playing = false;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _controller.close();
  }
}

AppState _createTestAppState({
  MockClient? client,
  ThemeStorage? themeStorage,
  VoiceRecorderService Function()? recorderFactory,
  VoicePlayerService Function()? playerFactory,
}) {
  final storage = themeStorage ?? InMemoryThemeStorage();
  if (client == null) {
    return AppState(
      themeStorage: storage,
      recorderFactory: recorderFactory,
      playerFactory: playerFactory,
    );
  }
  final apiClient = ApiClient(
    httpClient: client,
    baseUrl: 'http://127.0.0.1:8000/api',
  );
  return AppState(
    authRepository: AuthRepository(apiClient: apiClient),
    familyGroupRepository: FamilyGroupRepository(apiClient: apiClient),
    conversationRepository: ConversationRepository(apiClient: apiClient),
    themeStorage: storage,
    recorderFactory: recorderFactory,
    playerFactory: playerFactory,
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Welcome screen displays brand, tagline, and primary actions',
      (tester) async {
    await tester.pumpWidget(FamilyTalkApp(appState: _createTestAppState()));
    await tester.pumpAndSettle();

    expect(find.text('FamilyTalk'), findsOneWidget);
    expect(find.text('Closer, in every language.'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('Welcome navigates to Login and Registration with back navigation',
      (tester) async {
    await tester.pumpWidget(FamilyTalkApp(appState: _createTestAppState()));
    await tester.pumpAndSettle();

    final signInFinder = find.text('Sign in');
    await tester.ensureVisible(signInFinder);
    await tester.tap(signInFinder);
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Closer, in every language.'), findsOneWidget);

    final getStartedFinder = find.text('Get Started');
    await tester.ensureVisible(getStartedFinder);
    await tester.tap(getStartedFinder);
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);
  });

  testWidgets('Login screen validates email and password inputs',
      (tester) async {
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: _createTestAppState(),
        initialLocation: AppRoutes.login,
      ),
    );
    await tester.pumpAndSettle();

    final submitFinder = find.widgetWithText(FilledButton, 'Sign in');
    await tester.ensureVisible(submitFinder);
    await tester.tap(submitFinder);
    await tester.pumpAndSettle();

    expect(find.text('Please enter your email address.'), findsOneWidget);
    expect(find.text('Please enter your password.'), findsOneWidget);
  });

  testWidgets('Forgot password opens placeholder dialog in Light and Dark themes',
      (tester) async {
    var apiCalled = false;
    final client = MockClient((_) async {
      apiCalled = true;
      return http.Response('{}', 500);
    });

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final appState = _createTestAppState(
        client: client,
        themeStorage: InMemoryThemeStorage(mode),
      );
      await appState.loadSavedTheme();

      await tester.pumpWidget(
        FamilyTalkApp(
          appState: appState,
          initialLocation: AppRoutes.login,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();

      expect(
        find.text('Password reset will be available in an upcoming update.'),
        findsOneWidget,
      );
      expect(find.text('OK'), findsOneWidget);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(
        find.text('Password reset will be available in an upcoming update.'),
        findsNothing,
      );
      expect(find.text('Sign in'), findsOneWidget);
      expect(apiCalled, isFalse);
    }
  });

  testWidgets('Register screen validates fields and terms acknowledgement',
      (tester) async {
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: _createTestAppState(),
        initialLocation: AppRoutes.register,
      ),
    );
    await tester.pumpAndSettle();

    final submitButton = find.widgetWithText(FilledButton, 'Create account');
    await tester.ensureVisible(submitButton);
    await tester.tap(submitButton);
    await tester.pumpAndSettle();

    expect(find.text('Please enter your full name.'), findsOneWidget);
    expect(find.text('Please enter your email address.'), findsOneWidget);
    expect(find.text('Please choose a password.'), findsOneWidget);
    expect(
      find.text('Please acknowledge the terms and privacy notice to continue.'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Language selection displays all three languages and updates selection',
      (tester) async {
    final appState = _createTestAppState();
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.language,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('English'), findsOneWidget);
    expect(find.text('Filipino / Tagalog'), findsOneWidget);
    expect(find.text('Hiligaynon / Ilonggo'), findsOneWidget);

    final hiligaynonFinder = find.text('Hiligaynon / Ilonggo');
    await tester.ensureVisible(hiligaynonFinder);
    await tester.tap(hiligaynonFinder);
    await tester.pumpAndSettle();

    final saveFinder = find.widgetWithText(FilledButton, 'Save language');
    await tester.ensureVisible(saveFinder);
    await tester.tap(saveFinder);
    await tester.pumpAndSettle();

    expect(appState.selectedLanguage, AppLanguage.hiligaynon);
  });

  testWidgets('Conversations screen shows empty state, search, and bottom nav',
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
      if (request.url.path.endsWith('/conversations')) {
        return http.Response(jsonEncode({'conversations': []}), 200);
      }
      return http.Response('{}', 404);
    });
    final appState = _createTestAppState(client: client);
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.home,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Messages'), findsWidgets);
    expect(find.text('No conversations yet'), findsOneWidget);
    expect(find.text('Create group'), findsOneWidget);
    expect(find.text('Join with code'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Preferred language'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
  });

  testWidgets('ThemeSwitcher toggles Light and Dark and persists choice',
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
      return http.Response('{}', 404);
    });
    final storage = InMemoryThemeStorage(ThemeMode.system);
    final appState = _createTestAppState(client: client, themeStorage: storage);
    await appState.loadSavedTheme();
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.settings,
      ),
    );
    await tester.pumpAndSettle();

    // Previously saved System defaults safely to Light.
    expect(appState.themeMode, ThemeMode.light);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('System'), findsNothing);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(appState.themeMode, ThemeMode.dark);
    expect(find.text('Dark'), findsOneWidget);
    expect(await storage.loadThemeMode(), ThemeMode.dark);

    final darkContext = tester.element(find.text('Appearance'));
    expect(Theme.of(darkContext).brightness, Brightness.dark);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(appState.themeMode, ThemeMode.light);
    expect(find.text('Light'), findsOneWidget);
    expect(await storage.loadThemeMode(), ThemeMode.light);

    final lightContext = tester.element(find.text('Appearance'));
    expect(Theme.of(lightContext).brightness, Brightness.light);
  });

  testWidgets('Create and Join family group screens validate inputs and call API',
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
              'preferred_language': 'hil',
            },
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/family-groups') &&
          request.method == 'POST') {
        return http.Response(
          jsonEncode({
            'family_group': {
              'id': 10,
              'name': 'Cruz Family',
              'owner_id': 1,
              'invitation_code': 'CRUZ-4829',
              'role': 'owner',
              'members_count': 1,
              'conversation_id': 5,
            },
          }),
          201,
        );
      }
      if (request.url.path.endsWith('/family-groups/join')) {
        return http.Response(
          jsonEncode({
            'family_group': {
              'id': 11,
              'name': 'Santos Family',
              'owner_id': 2,
              'invitation_code': 'SANT-1234',
              'role': 'member',
              'members_count': 2,
              'conversation_id': 6,
            },
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/conversations')) {
        return http.Response(jsonEncode({'conversations': []}), 200);
      }
      return http.Response('{}', 404);
    });

    final appState = _createTestAppState(client: client);
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.createGroup,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Create family group'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter a family group name.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'Cruz Family');
    await tester.tap(find.widgetWithText(FilledButton, 'Create family group'));
    await tester.pumpAndSettle();
    expect(find.text('CRUZ-4829'), findsOneWidget);

    await tester.pumpWidget(
      FamilyTalkApp(
        key: const ValueKey('join-group-app'),
        appState: appState,
        initialLocation: AppRoutes.joinGroup,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Join family group'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter an invitation code.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'SANT-1234');
    await tester.tap(find.widgetWithText(FilledButton, 'Join family group'));
    await tester.pumpAndSettle();
    expect(find.text('You joined Santos Family.'), findsOneWidget);
  });

  testWidgets('Chat screen renders messages, validates empty input, and sends message',
      (tester) async {
    final messages = <Map<String, dynamic>>[
      {
        'id': 1,
        'conversation_id': 5,
        'body': 'Kamusta kamo dira?',
        'created_at': '2026-12-01T02:00:00Z',
        'sender': {
          'id': 2,
          'name': 'Lola Rosa',
          'preferred_language': 'hil',
        },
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
      if (request.url.path.endsWith('/conversations/5/messages') &&
          request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'conversation': {
              'id': 5,
              'name': 'Cruz Family',
              'family_group_id': 10,
            },
            'messages': messages,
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
      if (request.url.path.endsWith('/conversations/5/messages') &&
          request.method == 'POST') {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        final created = {
          'id': 2,
          'conversation_id': 5,
          'body': payload['body'],
          'created_at': '2026-12-01T02:05:00Z',
          'sender': {
            'id': 1,
            'name': 'Elena Cruz',
            'preferred_language': 'en',
          },
        };
        messages.add(created);
        return http.Response(jsonEncode({'message': created}), 201);
      }
      if (request.url.path.endsWith('/conversations')) {
        return http.Response(jsonEncode({'conversations': []}), 200);
      }
      return http.Response('{}', 404);
    });

    final appState = _createTestAppState(client: client);
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: '/conversations/5',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cruz Family'), findsOneWidget);
    expect(find.text('Lola Rosa'), findsOneWidget);
    expect(find.text('Kamusta kamo dira?'), findsOneWidget);

    await tester.tap(find.byType(TextField));
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.text('Please enter a message before sending.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Maayo man kami, Lola!');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Maayo man kami, Lola!'), findsOneWidget);
  });

  testWidgets('Voice recording preview, upload, and playback bubble work',
      (tester) async {
    final recorder = _FakeVoiceRecorder();
    final player = _FakeVoicePlayer();

    final messages = <Map<String, dynamic>>[
      {
        'id': 1,
        'conversation_id': 5,
        'type': 'voice',
        'body': null,
        'created_at': '2026-12-01T02:00:00Z',
        'audio': {
          'mime_type': 'audio/webm',
          'duration_ms': 4000,
          'size_bytes': 1024,
          'url': '/messages/1/audio',
        },
        'sender': {
          'id': 2,
          'name': 'Lola Rosa',
          'preferred_language': 'hil',
        },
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
      if (request.url.path.endsWith('/conversations/5/messages') &&
          request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'conversation': {
              'id': 5,
              'name': 'Cruz Family',
              'family_group_id': 10,
            },
            'messages': messages,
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
      if (request.url.path.endsWith('/messages/1/audio')) {
        return http.Response.bytes([1, 2, 3, 4], 200);
      }
      if (request.url.path.endsWith('/conversations/5/voice-messages')) {
        final created = {
          'id': 2,
          'conversation_id': 5,
          'type': 'voice',
          'body': null,
          'created_at': '2026-12-01T02:05:00Z',
          'audio': {
            'mime_type': 'audio/webm',
            'duration_ms': 4000,
            'size_bytes': 4,
            'url': '/messages/2/audio',
          },
          'sender': {
            'id': 1,
            'name': 'Elena Cruz',
            'preferred_language': 'en',
          },
        };
        messages.add(created);
        return http.Response(jsonEncode({'message': created}), 201);
      }
      if (request.url.path.endsWith('/conversations')) {
        return http.Response(jsonEncode({'conversations': []}), 200);
      }
      return http.Response('{}', 404);
    });

    final appState = _createTestAppState(
      client: client,
      recorderFactory: () => recorder,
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

    expect(find.text('Lola Rosa'), findsOneWidget);
    expect(find.text('0:04'), findsOneWidget);
    expect(find.byType(VoiceWaveform), findsOneWidget);

    // Play received voice message bubble.
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pumpAndSettle();
    expect(player.loaded, isTrue);
    expect(player.playing, isTrue);
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    expect(find.text('0:01'), findsOneWidget);

    // Start recording, stop to preview, and send voice message.
    await tester.tap(find.byIcon(Icons.mic_none_rounded));
    await tester.pump();
    expect(find.text('0:00'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.byType(VoiceWaveform), findsNWidgets(2));

    await tester.tap(find.byIcon(Icons.stop_rounded));
    await tester.pumpAndSettle();
    expect(find.text('0:04'), findsOneWidget);
    expect(find.byType(VoiceWaveform), findsNWidgets(2));

    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(recorder.cleanedUp, isTrue);
    expect(find.text('0:01'), findsOneWidget);
    expect(find.text('0:04'), findsOneWidget);
  });

  testWidgets('Microphone permission denial shows clear error banner',
      (tester) async {
    final recorder = _FakeVoiceRecorder(grantPermission: false);
    final player = _FakeVoicePlayer();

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
            'messages': [],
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
      return http.Response('{}', 404);
    });

    final appState = _createTestAppState(
      client: client,
      recorderFactory: () => recorder,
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

    await tester.tap(find.byIcon(Icons.mic_none_rounded));
    await tester.pumpAndSettle();
    expect(
      find.text('Microphone permission is required to record a voice message.'),
      findsOneWidget,
    );
  });

  testWidgets(
      'VoiceMessageBubble renders pending, processing, completed translation/original, empty, and failed retry states in Light & Dark modes',
      (tester) async {
    final storage = InMemoryThemeStorage(ThemeMode.dark);
    final player = _FakeVoicePlayer();

    final messages = <Map<String, dynamic>>[
      {
        'id': 1,
        'conversation_id': 5,
        'type': 'voice',
        'body': null,
        'transcript': 'Maayong aga sa inyo tanan.',
        'detected_language': 'hil',
        'processing_status': 'completed',
        'processing_error': null,
        'translation': {
          'target_language': 'en',
          'text': 'Good morning to all of you.',
        },
        'translations': {
          'en': 'Good morning to all of you.',
        },
        'created_at': '2026-12-02T02:00:00Z',
        'audio': {
          'mime_type': 'audio/webm',
          'duration_ms': 4000,
          'size_bytes': 1024,
          'url': '/messages/1/audio',
        },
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
        'created_at': '2026-12-02T02:01:00Z',
        'audio': {
          'mime_type': 'audio/webm',
          'duration_ms': 2000,
          'size_bytes': 512,
          'url': '/messages/2/audio',
        },
        'sender': {
          'id': 1,
          'name': 'Elena Cruz',
          'preferred_language': 'en',
        },
      },
      {
        'id': 3,
        'conversation_id': 5,
        'type': 'voice',
        'body': null,
        'processing_status': 'processing',
        'created_at': '2026-12-02T02:02:00Z',
        'audio': {
          'mime_type': 'audio/webm',
          'duration_ms': 3000,
          'size_bytes': 768,
          'url': '/messages/3/audio',
        },
        'sender': {
          'id': 2,
          'name': 'Lola Rosa',
          'preferred_language': 'hil',
        },
      },
      {
        'id': 4,
        'conversation_id': 5,
        'type': 'voice',
        'body': null,
        'processing_status': 'failed',
        'processing_error': 'Temporary provider timeout.',
        'created_at': '2026-12-02T02:03:00Z',
        'audio': {
          'mime_type': 'audio/webm',
          'duration_ms': 3000,
          'size_bytes': 768,
          'url': '/messages/4/audio',
        },
        'sender': {
          'id': 2,
          'name': 'Lola Rosa',
          'preferred_language': 'hil',
        },
      },
      {
        'id': 5,
        'conversation_id': 5,
        'type': 'voice',
        'body': null,
        'transcript': null,
        'processing_status': 'completed',
        'created_at': '2026-12-02T02:04:00Z',
        'audio': {
          'mime_type': 'audio/webm',
          'duration_ms': 1000,
          'size_bytes': 256,
          'url': '/messages/5/audio',
        },
        'sender': {
          'id': 2,
          'name': 'Lola Rosa',
          'preferred_language': 'hil',
        },
      },
    ];

    var retryCalls = 0;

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
            'messages': messages,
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
      if (request.url.path.endsWith('/messages/4/retry-processing')) {
        retryCalls++;
        return http.Response(
          jsonEncode({
            'message': {
              ...messages[3],
              'processing_status': 'pending',
              'processing_error': null,
            },
          }),
          202,
        );
      }
      return http.Response('{}', 404);
    });

    final appState = _createTestAppState(
      client: client,
      themeStorage: storage,
      playerFactory: () => player,
    );
    await appState.loadSavedTheme();
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: '/conversations/5',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Verify Dark mode active.
    final chatContext = tester.element(find.text('Cruz Family'));
    expect(Theme.of(chatContext).brightness, Brightness.dark);

    // Completed translation + Show original toggle.
    expect(find.text('Good morning to all of you.'), findsOneWidget);
    expect(find.text('Maayong aga sa inyo tanan.'), findsNothing);
    await tester.ensureVisible(find.text('Show original'));
    await tester.tap(find.text('Show original'));
    await tester.pump();
    expect(find.text('Maayong aga sa inyo tanan.'), findsOneWidget);

    // Pending, processing, and empty states.
    expect(find.text('Queued for transcription...'), findsOneWidget);
    expect(find.text('Transcribing voice message...'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('No transcript available.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('No transcript available.'), findsOneWidget);

    // Failed state + Retry action.
    await tester.ensureVisible(find.text('Temporary provider timeout.'));
    expect(find.text('Temporary provider timeout.'), findsOneWidget);
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(retryCalls, 1);
    expect(find.text('Temporary provider timeout.'), findsNothing);

    // Switch to Light mode dynamically.
    await appState.setThemeMode(ThemeMode.light);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      Theme.of(tester.element(find.text('Cruz Family'))).brightness,
      Brightness.light,
    );
  });

  testWidgets(
      'Recording preview and VoiceMessageBubble support play, pause, replay, and error surfacing',
      (tester) async {
    final recorder = _FakeVoiceRecorder();
    var playerCall = 0;
    late _FakeVoicePlayer bubblePlayer;
    late _FakeVoicePlayer previewPlayer;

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
                'type': 'voice',
                'body': null,
                'created_at': '2026-12-02T02:00:00Z',
                'audio': {
                  'mime_type': 'audio/webm',
                  'duration_ms': 4000,
                  'size_bytes': 1024,
                  'url': '/messages/1/audio',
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
              'total': 1,
              'has_more': false,
            },
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/messages/1/audio')) {
        return http.Response.bytes([1, 2, 3, 4], 200);
      }
      return http.Response('{}', 404);
    });

    final appState = _createTestAppState(
      client: client,
      recorderFactory: () => recorder,
      playerFactory: () {
        playerCall++;
        if (playerCall == 1) {
          bubblePlayer = _FakeVoicePlayer();
          return bubblePlayer;
        }
        if (playerCall == 2) {
          previewPlayer = _FakeVoicePlayer(failOnPlay: true);
          return previewPlayer;
        }
        previewPlayer = _FakeVoicePlayer();
        return previewPlayer;
      },
    );
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: '/conversations/5',
      ),
    );
    await tester.pumpAndSettle();

    // Bubble: play -> pause -> complete -> replay (seeks to zero).
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pumpAndSettle();
    expect(bubblePlayer.playing, isTrue);

    await tester.tap(find.byIcon(Icons.pause_rounded));
    await tester.pumpAndSettle();
    expect(bubblePlayer.playing, isFalse);

    bubblePlayer.simulateComplete();
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pumpAndSettle();
    expect(bubblePlayer.seekCount, 1);
    expect(bubblePlayer.lastSeek, Duration.zero);
    expect(bubblePlayer.playing, isTrue);
    expect(playerCall, 1);

    // Recording cancel returns to text mode cleanly.
    await tester.tap(find.byIcon(Icons.mic_none_rounded));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);

    // Recording preview: error surfacing, retry play/pause, and completion replay.
    await tester.tap(find.byIcon(Icons.mic_none_rounded));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await tester.pumpAndSettle();

    final composerPlayBtn = find.descendant(
      of: find.byType(MessageComposer),
      matching: find.byIcon(Icons.play_arrow_rounded),
    );
    final composerPauseBtn = find.descendant(
      of: find.byType(MessageComposer),
      matching: find.byIcon(Icons.pause_rounded),
    );

    await tester.tap(composerPlayBtn);
    await tester.pumpAndSettle();
    expect(playerCall, 2);
    expect(previewPlayer.loaded, isTrue);
    expect(previewPlayer.disposed, isTrue);
    expect(find.text('Browser blocked playback.'), findsOneWidget);

    await tester.tap(composerPlayBtn);
    await tester.pumpAndSettle();
    expect(previewPlayer.playing, isTrue);
    expect(composerPauseBtn, findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(MessageComposer),
        matching: find.text('0:01'),
      ),
      findsOneWidget,
    );

    previewPlayer.simulateComplete();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Replay preview'), findsOneWidget);
    await tester.tap(composerPlayBtn);
    await tester.pumpAndSettle();
    expect(previewPlayer.seekCount, 1);
    expect(previewPlayer.lastSeek, Duration.zero);
    expect(previewPlayer.playing, isTrue);
  });

  testWidgets(
      'Chatroom groups consecutive messages, shows incoming avatar once per group, and displays local date/time headers',
      (tester) async {
    final now = DateTime(2026, 12, 3, 14, 0);
    final wednesday = DateTime(2026, 12, 2, 20, 55);
    final older = DateTime(2026, 11, 26, 19, 15);
    expect(
      DateFormatters.formatChatTimestampHeader(wednesday, now: now),
      'WED 8:55 PM',
    );
    expect(
      DateFormatters.formatChatTimestampHeader(older, now: now),
      'NOV 26 AT 7:15 PM',
    );

    final dayOneMsg1 = DateTime.now().subtract(const Duration(days: 2, minutes: 5));
    final dayOneMsg2 = DateTime.now().subtract(const Duration(days: 2));
    final todayOutgoing = DateTime.now();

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
                'body': 'First message',
                'created_at': dayOneMsg1.toUtc().toIso8601String(),
                'sender': {
                  'id': 2,
                  'name': 'Lola Rosa',
                  'preferred_language': 'hil',
                },
              },
              {
                'id': 2,
                'conversation_id': 5,
                'type': 'text',
                'body': 'Second grouped message',
                'created_at': dayOneMsg2.toUtc().toIso8601String(),
                'sender': {
                  'id': 2,
                  'name': 'Lola Rosa',
                  'preferred_language': 'hil',
                },
              },
              {
                'id': 3,
                'conversation_id': 5,
                'type': 'text',
                'body': 'My outgoing reply',
                'created_at': todayOutgoing.toUtc().toIso8601String(),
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
      return http.Response('{}', 404);
    });

    final appState = _createTestAppState(client: client);
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: '/conversations/5',
      ),
    );
    await tester.pumpAndSettle();

    // 1 AppBar avatar + 1 incoming group avatar (not repeated for msg 2 or outgoing msg 3).
    expect(find.byType(AppAvatar), findsNWidgets(2));
    expect(find.text('Lola Rosa'), findsOneWidget);
    expect(
      find.text(DateFormatters.formatChatTimestampHeader(dayOneMsg1)),
      findsOneWidget,
    );
    expect(
      find.text(DateFormatters.formatChatTimestampHeader(todayOutgoing)),
      findsOneWidget,
    );
  });
}
