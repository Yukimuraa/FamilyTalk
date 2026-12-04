import 'dart:convert';

import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/routing/app_router.dart';
import 'package:familytalk/core/services/api_client.dart';
import 'package:familytalk/core/services/theme_storage.dart';
import 'package:familytalk/core/theme/app_colors.dart';
import 'package:familytalk/features/authentication/data/auth_repository.dart';
import 'package:familytalk/features/conversations/data/conversation_repository.dart';
import 'package:familytalk/features/family_groups/data/family_group_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'Floating bottom navigation uses provided assets, #4A5DF9 active accent, grayscale inactive, and works in Light and Dark themes across viewports',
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

    final api = ApiClient(baseUrl: 'http://localhost/api', httpClient: client);
    final appState = AppState(
      authRepository: AuthRepository(apiClient: api),
      familyGroupRepository: FamilyGroupRepository(apiClient: api),
      conversationRepository: ConversationRepository(apiClient: api),
      themeStorage: InMemoryThemeStorage(),
    );
    await appState.signIn(email: 'elena@example.com', password: 'password123');

    for (final testCase in [
      (mode: ThemeMode.light, size: const Size(480, 800)),
      (mode: ThemeMode.dark, size: const Size(1200, 800)),
    ]) {
      tester.view.physicalSize = testCase.size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await appState.setThemeMode(testCase.mode);
      await tester.pumpWidget(
        FamilyTalkApp(
          appState: appState,
          initialLocation: AppRoutes.home,
        ),
      );
      await tester.pumpAndSettle();

      // Verify all 3 custom navigation PNG assets are rendered
      final images = tester.widgetList<Image>(find.byType(Image)).toList();
      final assetPaths = images
          .map((img) => img.image)
          .whereType<AssetImage>()
          .map((asset) => asset.assetName)
          .toList();

      expect(assetPaths, contains('assets/icons/navigation/messages.png'));
      expect(assetPaths, contains('assets/icons/navigation/profile.png'));
      expect(assetPaths, contains('assets/icons/navigation/settings.png'));

      // Active icon (Messages) uses #4A5DF9; inactive icons use muted grayscale
      final expectedInactive = testCase.mode == ThemeMode.dark
          ? FamilyTalkColors.dark.secondaryText
          : FamilyTalkColors.light.secondaryText;

      final msgImg = images.firstWhere(
        (img) =>
            img.image is AssetImage &&
            (img.image as AssetImage).assetName ==
                'assets/icons/navigation/messages.png',
      );
      final profileImg = images.firstWhere(
        (img) =>
            img.image is AssetImage &&
            (img.image as AssetImage).assetName ==
                'assets/icons/navigation/profile.png',
      );
      expect(msgImg.color, AppColors.chatAccent);
      expect(profileImg.color, expectedInactive);

      // Tap Profile and verify route + active color switches
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Profile'), findsWidgets);

      final updatedProfileImg = tester.widgetList<Image>(find.byType(Image)).firstWhere(
            (img) =>
                img.image is AssetImage &&
                (img.image as AssetImage).assetName ==
                    'assets/icons/navigation/profile.png',
          );
      expect(updatedProfileImg.color, AppColors.chatAccent);

      // Tap Settings and return to Messages
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Messages').last);
      await tester.pumpAndSettle();
    }
  });
}
