import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/core/widgets/app_avatar.dart';
import 'package:familytalk/core/widgets/ft_card.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/conversations/data/voice_player_service.dart';
import 'package:familytalk/features/conversations/data/voice_recorder_service.dart';
import 'package:familytalk/features/conversations/presentation/conversations_screen.dart';
import 'package:familytalk/features/conversations/presentation/widgets/image_message_bubble.dart';
import 'package:familytalk/features/family_groups/data/family_group_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';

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
  Future<void> dispose() async => _controller.close();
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
  GoogleFonts.config.allowRuntimeFetching = false;

  final validPngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );

  AppState buildAppState({
    required MockClient client,
    ChatImagePickerCallback? chatImagePicker,
  }) {
    final api = ApiClient(baseUrl: 'http://localhost/api', httpClient: client);
    return AppState(
      authRepository: AuthRepository(apiClient: api),
      familyGroupRepository: FamilyGroupRepository(apiClient: api),
      conversationRepository: ConversationRepository(apiClient: api),
      themeStorage: InMemoryThemeStorage(),
      recorderFactory: () => _TestVoiceRecorder(),
      playerFactory: () => _TestVoicePlayer(),
      chatImagePicker: chatImagePicker,
    );
  }

  MockClient createMockBackend({
    String role = 'owner',
    String initialGroupName = 'Santos Family',
    bool initiallyHasGroupAvatar = true,
  }) {
    var groupName = initialGroupName;
    String? groupAvatarUrl =
        initiallyHasGroupAvatar ? '/family-groups/10/avatar' : null;
    final messages = <Map<String, dynamic>>[];
    var nextMessageId = 100;

    Map<String, dynamic> groupJson() => {
          'id': 10,
          'name': groupName,
          'owner_id': 1,
          'invitation_code': 'FAM1-2345',
          'avatar_url': groupAvatarUrl,
          'role': role,
          'members_count': 2,
          'conversation_id': 5,
          'members': [
            {
              'id': 1,
              'name': 'Elena',
              'preferred_language': 'en',
              'role': role,
            },
          ],
        };

    return MockClient((request) async {
      final path = request.url.path;

      if (path.endsWith('/login')) {
        return http.Response(
          jsonEncode({
            'token': 'tok-123',
            'user': {
              'id': 1,
              'name': 'Elena',
              'email': 'elena@example.com',
              'preferred_language': 'en',
            },
          }),
          200,
        );
      }

      if (path.endsWith('/conversations') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'conversations': [
              {
                'id': 5,
                'name': groupName,
                'family_group_id': 10,
                'family_group_name': groupName,
                'family_group_avatar_url': groupAvatarUrl,
                'members_count': 2,
                'pinned_messages_count': 0,
                'latest_message': messages.isEmpty ? null : messages.last,
              },
            ],
          }),
          200,
        );
      }

      if (path.endsWith('/conversations/5/messages') &&
          request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'conversation': {
              'id': 5,
              'name': groupName,
              'family_group_id': 10,
            },
            'messages': messages,
            'pinned_messages': const [],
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

      if (path.endsWith('/conversations/5/image-messages') &&
          request.method == 'POST') {
        final msg = {
          'id': ++nextMessageId,
          'conversation_id': 5,
          'type': 'image',
          'body': '',
          'is_unsent': false,
          'is_pinned': false,
          'reactions': const [],
          'image': {
            'mime_type': 'image/png',
            'size_bytes': validPngBytes.length,
            'url': '/messages/$nextMessageId/image',
          },
          'sender': {
            'id': 1,
            'name': 'Elena',
            'preferred_language': 'en',
          },
        };
        messages.add(msg);
        return http.Response(jsonEncode({'message': msg}), 201);
      }

      if (RegExp(r'/messages/\d+/image$').hasMatch(path) &&
          request.method == 'GET') {
        return http.Response.bytes(
          validPngBytes,
          200,
          headers: {'content-type': 'image/png'},
        );
      }

      if (path.endsWith('/family-groups/10') && request.method == 'GET') {
        return http.Response(
          jsonEncode({'family_group': groupJson()}),
          200,
        );
      }

      if (path.endsWith('/family-groups/10') && request.method == 'PATCH') {
        final decoded = jsonDecode(request.body) as Map<String, dynamic>;
        groupName = (decoded['name'] ?? groupName).toString();
        return http.Response(
          jsonEncode({'family_group': groupJson()}),
          200,
        );
      }

      if (path.endsWith('/family-groups/10/avatar') &&
          request.method == 'POST') {
        groupAvatarUrl = '/family-groups/10/avatar';
        return http.Response(
          jsonEncode({'family_group': groupJson()}),
          200,
        );
      }

      if (path.endsWith('/family-groups/10/avatar') &&
          request.method == 'GET') {
        if (groupAvatarUrl == null) {
          return http.Response(jsonEncode({'message': 'Not found'}), 404);
        }
        return http.Response.bytes(
          validPngBytes,
          200,
          headers: {'content-type': 'image/png'},
        );
      }

      return http.Response(jsonEncode({'message': 'Not found: $path'}), 404);
    });
  }

  testWidgets(
      'Composer shows camera, gallery, mic; previews and sends image; opens zoom viewer',
      (tester) async {
    ImageSource? pickedSource;
    final client = createMockBackend();
    final appState = buildAppState(
      client: client,
      chatImagePicker: (source) async {
        pickedSource = source;
        return (
          bytes: Uint8List.fromList(validPngBytes),
          filename: 'family.png',
          mimeType: 'image/png',
        );
      },
    );

    await appState.signIn(email: 'elena@example.com', password: 'password123');
    await appState.loadConversations();

    await tester.pumpWidget(FamilyTalkApp(appState: appState));
    await tester.pumpAndSettle();

    // Open conversation
    await tester.tap(find.text('Santos Family'));
    await tester.pumpAndSettle();

    // Camera, gallery, and mic buttons are present beside each other
    expect(find.byTooltip('Take photo'), findsOneWidget);
    expect(find.byTooltip('Choose photo'), findsOneWidget);
    expect(find.byTooltip('Record voice message'), findsOneWidget);

    // Tap gallery icon -> opens preview with Cancel and Send
    await tester.tap(find.byTooltip('Choose photo'));
    await tester.pumpAndSettle();
    expect(pickedSource, ImageSource.gallery);
    expect(find.text('Ready to send photo'), findsOneWidget);
    expect(find.byTooltip('Cancel photo'), findsOneWidget);

    // Cancel clears preview
    await tester.tap(find.byTooltip('Cancel photo'));
    await tester.pumpAndSettle();
    expect(find.text('Ready to send photo'), findsNothing);

    // Tap camera icon -> sends image message
    await tester.tap(find.byTooltip('Take photo'));
    await tester.pumpAndSettle();
    expect(pickedSource, ImageSource.camera);
    expect(find.text('Ready to send photo'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    // ImageMessageBubble renders the uploaded image
    expect(find.byType(ImageMessageBubble), findsOneWidget);
    final imageFinder = find.descendant(
      of: find.byType(ImageMessageBubble),
      matching: find.byType(Image),
    );
    expect(imageFinder, findsOneWidget);

    // Tapping image opens full-screen ImageViewerScreen with InteractiveViewer
    await tester.tap(imageFinder);
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewerScreen), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);

    await tester.tap(find.byTooltip('Close image viewer'));
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewerScreen), findsNothing);
  });

  testWidgets(
      'Home group avatar is borderless while Group Info edits propagate across Home and Chat',
      (tester) async {
    final client = createMockBackend(
      role: 'owner',
      initialGroupName: 'Santos Family',
      initiallyHasGroupAvatar: true,
    );
    final appState = buildAppState(
      client: client,
      chatImagePicker: (source) async => (
        bytes: Uint8List.fromList(validPngBytes),
        filename: 'new_group.png',
        mimeType: 'image/png',
      ),
    );

    await appState.signIn(email: 'elena@example.com', password: 'password123');
    await appState.loadConversations();

    await tester.pumpWidget(FamilyTalkApp(appState: appState));
    await tester.pumpAndSettle();

    // Home conversation list uses borderless group avatar (no AppAvatar),
    // and flat rows without FtCard or Divider lines.
    expect(find.byType(ConversationsScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ConversationsScreen),
        matching: find.byType(AppAvatar),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(ConversationsScreen),
        matching: find.byType(FtCard),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(ConversationsScreen),
        matching: find.byType(Divider),
      ),
      findsNothing,
    );

    // Open Group info from Home
    await tester.tap(find.text('Group info'));
    await tester.pumpAndSettle();

    // Owner sees Edit group button and bordered AppAvatar
    expect(find.byType(AppAvatar), findsWidgets);
    expect(find.text('Edit group'), findsOneWidget);

    await tester.tap(find.text('Edit group'));
    await tester.pumpAndSettle();

    expect(find.text('Edit group profile'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Group name'),
      'Damasing Clan',
    );
    await tester.tap(find.text('Change photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // Updated name appears in Group Info
    expect(find.text('Damasing Clan'), findsOneWidget);

    // Navigate back to Home -> updated group name appears on Home
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Damasing Clan'), findsOneWidget);

    // Open conversation -> ChatScreen header displays updated name
    await tester.tap(find.text('Damasing Clan'));
    await tester.pumpAndSettle();
    expect(find.text('Damasing Clan'), findsOneWidget);
  });

  testWidgets('Non-owner member does not see Edit group button', (tester) async {
    final client = createMockBackend(role: 'member');
    final appState = buildAppState(client: client);

    await appState.signIn(email: 'elena@example.com', password: 'password123');
    await appState.loadConversations();

    await tester.pumpWidget(FamilyTalkApp(appState: appState));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Group info'));
    await tester.pumpAndSettle();

    expect(find.text('Santos Family'), findsOneWidget);
    expect(find.text('Edit group'), findsNothing);
  });
}
