import 'dart:convert';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/constants/app_languages.dart';
import 'package:familytalk/core/routing/app_router.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/family_groups/data/family_group_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

AppState _createTestAppState({
  MockClient? client,
  ThemeStorage? themeStorage,
}) {
  final storage = themeStorage ?? InMemoryThemeStorage();
  if (client == null) {
    return AppState(themeStorage: storage);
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
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: _createTestAppState(),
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

  testWidgets('ThemeSwitcher updates Light, Dark, System and persists choice',
      (tester) async {
    final storage = InMemoryThemeStorage(ThemeMode.system);
    final appState = _createTestAppState(themeStorage: storage);

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.settings,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Current: System'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(appState.themeMode, ThemeMode.dark);
    expect(find.text('Current: Dark'), findsOneWidget);
    expect(await storage.loadThemeMode(), ThemeMode.dark);

    final darkContext = tester.element(find.text('Appearance'));
    expect(Theme.of(darkContext).brightness, Brightness.dark);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(appState.themeMode, ThemeMode.light);
    expect(find.text('Current: Light'), findsOneWidget);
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

    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Please enter a message before sending.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Maayo man kami, Lola!');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Maayo man kami, Lola!'), findsOneWidget);
  });
}
