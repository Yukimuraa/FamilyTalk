import 'dart:convert';
import 'dart:typed_data';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/constants/app_languages.dart';
import 'package:familytalk/core/routing/app_router.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/core/theme/app_colors.dart';
import 'package:familytalk/core/widgets/theme_switcher.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/family_groups/data/family_group_repository.dart';
import 'package:familytalk/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';

class _InMemoryThemeStorage implements ThemeStorage {
  ThemeMode stored = ThemeMode.system;
  bool reactionSounds = true;

  @override
  Future<ThemeMode> loadThemeMode() async => stored;

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    stored = mode;
  }

  @override
  Future<bool> loadReactionSoundsEnabled() async => reactionSounds;

  @override
  Future<void> saveReactionSoundsEnabled(bool enabled) async {
    reactionSounds = enabled;
  }
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  // 1x1 transparent PNG bytes
  final validPngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );

  AppState buildSignedInState({
    required MockClient client,
    ThemeStorage? themeStorage,
    AvatarPickerCallback? avatarPicker,
  }) {
    final api = ApiClient(httpClient: client);
    return AppState(
      authRepository: AuthRepository(apiClient: api),
      familyGroupRepository: FamilyGroupRepository(apiClient: api),
      conversationRepository: ConversationRepository(apiClient: api),
      themeStorage: themeStorage ?? _InMemoryThemeStorage(),
      avatarPicker: avatarPicker,
    );
  }

  Future<AppState> signIn(AppState appState) async {
    await appState.signIn(
      email: 'maria@example.com',
      password: 'password123',
    );
    return appState;
  }

  MockClient createDefaultClient({
    String initialName = 'Maria Santos',
    String initialEmail = 'maria@example.com',
    String initialLang = 'en',
  }) {
    var currentName = initialName;
    var currentEmail = initialEmail;
    var currentLang = initialLang;
    String? avatarUrl;
    String? pendingEmail;

    Map<String, dynamic> userJson() => {
          'id': 7,
          'name': currentName,
          'email': currentEmail,
          'preferred_language': currentLang,
          'avatar_url': avatarUrl,
          'pending_email': pendingEmail,
        };

    return MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/api/login') && request.method == 'POST') {
        return http.Response(
          jsonEncode({'token': 'tok-123', 'user': userJson()}),
          200,
        );
      }
      if (path.endsWith('/api/logout') && request.method == 'POST') {
        return http.Response(jsonEncode({'message': 'Logged out'}), 200);
      }
      if (path.endsWith('/api/conversations') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'conversations': [
              {
                'id': 11,
                'name': 'Santos Family',
                'family_group_id': 3,
                'family_group_name': 'Santos Family',
                'members_count': 4,
                'pinned_messages_count': 0,
              },
            ],
          }),
          200,
        );
      }
      if (path.endsWith('/api/user/profile') && request.method == 'PATCH') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        currentName = (body['name'] ?? '').toString().trim();
        return http.Response(jsonEncode({'user': userJson()}), 200);
      }
      if (path.endsWith('/api/user/avatar') && request.method == 'POST') {
        avatarUrl = '/users/7/avatar';
        return http.Response(jsonEncode({'user': userJson()}), 200);
      }
      if (path.endsWith('/api/user/avatar') && request.method == 'DELETE') {
        avatarUrl = null;
        return http.Response(jsonEncode({'user': userJson()}), 200);
      }
      if (path.endsWith('/api/users/7/avatar') && request.method == 'GET') {
        return http.Response.bytes(validPngBytes, 200);
      }
      if (path.endsWith('/api/user/email-change') && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['current_password'] != 'password123') {
          return http.Response(
            jsonEncode({'message': 'Current password is incorrect.'}),
            422,
          );
        }
        pendingEmail = body['email'].toString().trim().toLowerCase();
        return http.Response(jsonEncode({'user': userJson()}), 200);
      }
      if (path.endsWith('/api/user/email-change/verify') &&
          request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['code'] != '654321') {
          return http.Response(
            jsonEncode({'message': 'Invalid verification code.'}),
            422,
          );
        }
        currentEmail = pendingEmail ?? currentEmail;
        pendingEmail = null;
        return http.Response(jsonEncode({'user': userJson()}), 200);
      }
      if (path.endsWith('/api/user/language') && request.method == 'PATCH') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        currentLang = body['preferred_language'].toString();
        return http.Response(jsonEncode({'user': userJson()}), 200);
      }

      return http.Response(jsonEncode({'message': 'Not found'}), 404);
    });
  }

  testWidgets('Profile supports display name edit, validation, and avatar actions',
      (tester) async {
    final client = createDefaultClient();
    final appState = buildSignedInState(
      client: client,
      avatarPicker: () async => (
        bytes: Uint8List.fromList(validPngBytes),
        filename: 'avatar.png',
        mimeType: 'image/png',
      ),
    );
    await signIn(appState);

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.profile,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Maria Santos'), findsWidgets);
    expect(find.text('maria@example.com'), findsWidgets);

    // Edit display name validation + update
    await tester.tap(find.text('Display name'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '   ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Display name cannot be empty.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'Maria Clara');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(appState.userName, 'Maria Clara');
    expect(find.text('Maria Clara'), findsWidgets);

    ScaffoldMessenger.of(tester.element(find.text('Edit photo')))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();

    // Upload avatar then remove avatar
    await tester.tap(find.text('Edit photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload photo'));
    await tester.pumpAndSettle();
    expect(appState.hasAvatar, isTrue);

    ScaffoldMessenger.of(tester.element(find.text('Edit photo')))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();
    expect(appState.hasAvatar, isFalse);
  });

  testWidgets('Profile enforces 2-step email verification before changing email',
      (tester) async {
    final client = createDefaultClient();
    final appState = buildSignedInState(client: client);
    await signIn(appState);

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.profile,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Email address'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'new.maria@example.com');
    await tester.enterText(fields.at(1), 'password123');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();

    // Email must NOT have changed yet
    expect(appState.userEmail, 'maria@example.com');
    expect(appState.pendingEmail, 'new.maria@example.com');
    expect(find.text('Verify new email'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '654321');
    await tester.tap(find.text('Verify email'));
    await tester.pumpAndSettle();

    expect(appState.userEmail, 'new.maria@example.com');
    expect(appState.pendingEmail, isNull);
  });

  testWidgets('Profile navigates to Family conversations and confirms Sign out',
      (tester) async {
    final client = createDefaultClient();
    final appState = buildSignedInState(client: client);
    await signIn(appState);

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.profile,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Family conversations'));
    await tester.pumpAndSettle();

    expect(find.text('JOINED FAMILY GROUPS'), findsOneWidget);
    expect(find.text('Santos Family'), findsOneWidget);
    expect(find.text('4 members'), findsOneWidget);

    // Back to Profile
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Sign out confirmation: cancel keeps user signed in
    await tester.scrollUntilVisible(find.text('Sign out'), 200);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(
      find.text('Are you sure you want to sign out of FamilyTalk?'),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(appState.isAuthenticated, isTrue);

    // Confirm sign out
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(appState.isAuthenticated, isFalse);
  });

  testWidgets(
      'Settings updates language, persists theme, shows About/Privacy/version, and supports Dark mode',
      (tester) async {
    final themeStorage = _InMemoryThemeStorage();
    final client = createDefaultClient();
    final appState = buildSignedInState(
      client: client,
      themeStorage: themeStorage,
    );
    await signIn(appState);

    await tester.pumpWidget(
      MaterialApp(
        themeMode: ThemeMode.dark,
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        home: SettingsScreen(
          appState: appState,
          packageInfoLoader: () async => PackageInfo(
            appName: 'FamilyTalk',
            packageName: 'com.familytalk.app',
            version: '1.2.3',
            buildNumber: '45',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Appearance'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('v1.2.3 (45)'), 200);
    expect(find.text('FamilyTalk'), findsOneWidget);
    expect(find.text('Closer, in every language.'), findsOneWidget);
    expect(find.text('v1.2.3 (45)'), findsOneWidget);

    // Language switch preserves other session properties
    await tester.scrollUntilVisible(find.text('Hiligaynon / Ilonggo'), -200);
    await tester.tap(find.text('Hiligaynon / Ilonggo'));
    await tester.pumpAndSettle();
    expect(appState.selectedLanguage, AppLanguage.hiligaynon);
    expect(appState.userName, 'Maria Santos');
    expect(appState.userEmail, 'maria@example.com');

    // Theme switch toggles Dark <-> Light and persists to ThemeStorage
    await tester.scrollUntilVisible(find.byType(ThemeSwitcher), -200);
    await tester.pumpAndSettle();
    expect(find.text('System'), findsNothing);
    final themeSwitchFinder = find.descendant(
      of: find.byType(ThemeSwitcher),
      matching: find.byType(Switch),
    );
    await tester.tap(themeSwitchFinder);
    await tester.pumpAndSettle();
    expect(appState.themeMode, ThemeMode.dark);
    expect(themeStorage.stored, ThemeMode.dark);

    await tester.tap(themeSwitchFinder);
    await tester.pumpAndSettle();
    expect(appState.themeMode, ThemeMode.light);
    expect(themeStorage.stored, ThemeMode.light);

    // Privacy & About dialogs
    await tester.scrollUntilVisible(find.text('About'), 200);
    await tester.ensureVisible(find.text('Privacy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Privacy'));
    await tester.pumpAndSettle();
    expect(find.text('Privacy'), findsWidgets);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('About'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(find.text('About FamilyTalk'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Avatar upload infers MIME from bytes when picker returns empty mimeType and persists across screen reopens',
      (tester) async {
    var avatarUploaded = false;
    var avatarFetchedWithAuth = false;
    String? uploadedBodyHeader;

    final client = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/api/login') && request.method == 'POST') {
        return http.Response(
          jsonEncode({
            'token': 'tok-persist',
            'user': {
              'id': 7,
              'name': 'Maria Santos',
              'email': 'maria@example.com',
              'preferred_language': 'en',
              'avatar_url': avatarUploaded ? '/users/7/avatar' : null,
              'pending_email': null,
            },
          }),
          200,
        );
      }
      if (path.endsWith('/api/conversations') && request.method == 'GET') {
        return http.Response(jsonEncode({'conversations': []}), 200);
      }
      if (path.endsWith('/api/user/avatar') && request.method == 'POST') {
        expect(request.headers['Authorization'], 'Bearer tok-persist');
        uploadedBodyHeader = latin1.decode(request.bodyBytes);
        avatarUploaded = true;
        return http.Response(
          jsonEncode({
            'user': {
              'id': 7,
              'name': 'Maria Santos',
              'email': 'maria@example.com',
              'preferred_language': 'en',
              'avatar_url': '/users/7/avatar',
              'pending_email': null,
            },
          }),
          200,
        );
      }
      if (path.endsWith('/api/users/7/avatar') && request.method == 'GET') {
        if (request.headers['Authorization'] == 'Bearer tok-persist') {
          avatarFetchedWithAuth = true;
        }
        return http.Response.bytes(validPngBytes, 200);
      }
      return http.Response(jsonEncode({'message': 'Not found'}), 404);
    });

    final appState = buildSignedInState(
      client: client,
      avatarPicker: () async => (
        bytes: Uint8List.fromList(validPngBytes),
        filename: 'blob_without_extension',
        mimeType: '',
      ),
    );
    await signIn(appState);

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.profile,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload photo'));
    await tester.pumpAndSettle();

    expect(avatarUploaded, isTrue);
    expect(appState.hasAvatar, isTrue);
    expect(uploadedBodyHeader, contains('name="avatar"'));
    expect(uploadedBodyHeader, contains('filename="blob_without_extension.png"'));
    expect(uploadedBodyHeader, contains('image/png'));
    expect(find.byType(Image), findsWidgets);

    // Simulate re-signing in / reopening Profile to verify authenticated avatar fetch
    final freshState = buildSignedInState(client: client);
    await signIn(freshState);
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: freshState,
        initialLocation: AppRoutes.profile,
      ),
    );
    await tester.pumpAndSettle();

    expect(avatarFetchedWithAuth, isTrue);
    expect(freshState.avatarBytes, isNotNull);
  });

  testWidgets('Avatar upload surfaces descriptive errors for oversized and server HTML responses',
      (tester) async {
    final htmlErrorClient = MockClient((request) async {
      if (request.url.path.endsWith('/api/login')) {
        return http.Response(
          jsonEncode({
            'token': 'tok-err',
            'user': {
              'id': 7,
              'name': 'Maria Santos',
              'email': 'maria@example.com',
              'preferred_language': 'en',
            },
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/api/conversations')) {
        return http.Response(jsonEncode({'conversations': []}), 200);
      }
      if (request.url.path.endsWith('/api/user/avatar')) {
        return http.Response('<html><body>500 Server Error</body></html>', 500);
      }
      return http.Response('{}', 404);
    });

    final oversizedState = buildSignedInState(
      client: htmlErrorClient,
      avatarPicker: () async => (
        bytes: Uint8List(AppState.maxAvatarBytes + 1),
        filename: 'huge.png',
        mimeType: 'image/png',
      ),
    );
    await signIn(oversizedState);

    await expectLater(
      oversizedState.pickAndUploadAvatar(),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Profile photo must be 5 MB or smaller.',
        ),
      ),
    );

    final serverErrorState = buildSignedInState(
      client: htmlErrorClient,
      avatarPicker: () async => (
        bytes: Uint8List.fromList(validPngBytes),
        filename: 'avatar.png',
        mimeType: 'image/png',
      ),
    );
    await signIn(serverErrorState);

    await expectLater(
      serverErrorState.pickAndUploadAvatar(),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          contains('HTTP 500'),
        ),
      ),
    );
  });

  testWidgets('Light theme uses #F5F7FB main background and #FFFFFF surfaces while Dark theme stays monochrome dark',
      (tester) async {
    expect(FamilyTalkColors.light.background, const Color(0xFFF5F7FB));
    expect(FamilyTalkColors.light.surface, const Color(0xFFFFFFFF));
    expect(FamilyTalkColors.light.secondaryBackground, const Color(0xFFFFFFFF));
    expect(FamilyTalkColors.dark.background, AppColors.black);
    expect(FamilyTalkColors.dark.surface, AppColors.charcoal);

    final client = createDefaultClient();
    final appState = buildSignedInState(client: client);
    await signIn(appState);
    await appState.setThemeMode(ThemeMode.light);

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.profile,
      ),
    );
    await tester.pumpAndSettle();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.backgroundColor, const Color(0xFFF5F7FB));

    // Verify 24px card radius and no dividers inside Profile ACCOUNT card
    final profileCards = tester
        .widgetList<Container>(find.byType(Container))
        .where((c) =>
            c.decoration is BoxDecoration &&
            (c.decoration as BoxDecoration).borderRadius ==
                BorderRadius.circular(24))
        .toList();
    expect(profileCards.length, greaterThanOrEqualTo(3));
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets(
      'Image picker handles cancellation, empty bytes, and JPG/WebP formats cleanly',
      (tester) async {
    final client = createDefaultClient();
    final cancelState = buildSignedInState(
      client: client,
      avatarPicker: () async => null,
    );
    await signIn(cancelState);
    expect(await cancelState.pickAndUploadAvatar(), isFalse);
    expect(cancelState.hasAvatar, isFalse);

    final emptyState = buildSignedInState(
      client: client,
      avatarPicker: () async => (
        bytes: Uint8List(0),
        filename: 'empty.jpg',
        mimeType: 'image/jpeg',
      ),
    );
    await signIn(emptyState);
    await expectLater(
      emptyState.pickAndUploadAvatar(),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'The selected image file is empty.',
        ),
      ),
    );

    // JPEG & WebP magic bytes inference
    final jpegBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
    final jpegState = buildSignedInState(
      client: client,
      avatarPicker: () async => (
        bytes: jpegBytes,
        filename: 'photo',
        mimeType: '',
      ),
    );
    await signIn(jpegState);
    expect(await jpegState.pickAndUploadAvatar(), isTrue);
    expect(jpegState.hasAvatar, isTrue);

    final webpBytes = Uint8List.fromList([
      0x52, 0x49, 0x46, 0x46, // RIFF
      0x24, 0x00, 0x00, 0x00,
      0x57, 0x45, 0x42, 0x50, // WEBP
    ]);
    final webpState = buildSignedInState(
      client: client,
      avatarPicker: () async => (
        bytes: webpBytes,
        filename: 'photo',
        mimeType: '',
      ),
    );
    await signIn(webpState);
    expect(await webpState.pickAndUploadAvatar(), isTrue);
    expect(webpState.hasAvatar, isTrue);
  });

  testWidgets('Settings uses 24px card radius and has no dividers under Language/About/Privacy',
      (tester) async {
    final client = createDefaultClient();
    final appState = buildSignedInState(client: client);
    await signIn(appState);

    await tester.pumpWidget(
      FamilyTalkApp(
        appState: appState,
        initialLocation: AppRoutes.settings,
      ),
    );
    await tester.pumpAndSettle();

    final settingsCards = tester
        .widgetList<Container>(find.byType(Container))
        .where((c) =>
            c.decoration is BoxDecoration &&
            (c.decoration as BoxDecoration).borderRadius ==
                BorderRadius.circular(24))
        .toList();
    expect(settingsCards.length, greaterThanOrEqualTo(3));
    expect(find.byType(Divider), findsNothing);
    expect(find.text('System'), findsNothing);
  });
}
