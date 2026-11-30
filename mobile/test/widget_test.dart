import 'package:familytalk/app/app.dart';
import 'package:familytalk/app/app_state.dart';
import 'package:familytalk/core/constants/app_languages.dart';
import 'package:familytalk/core/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Welcome screen displays brand, tagline, and primary actions', (tester) async {
    await tester.pumpWidget(FamilyTalkApp(appState: AppState()));
    await tester.pumpAndSettle();

    expect(find.text('FamilyTalk'), findsOneWidget);
    expect(find.text('Closer, in every language.'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('Welcome navigates to Login and Registration with back navigation', (tester) async {
    await tester.pumpWidget(FamilyTalkApp(appState: AppState()));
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

  testWidgets('Login screen validates email and password inputs', (tester) async {
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: AppState(),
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

  testWidgets('Register screen validates fields and terms acknowledgement', (tester) async {
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: AppState(),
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

  testWidgets('Language selection displays all three languages and updates selection', (tester) async {
    final appState = AppState();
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

  testWidgets('Home screen shows empty conversation placeholder without fake messages', (tester) async {
    await tester.pumpWidget(
      FamilyTalkApp(
        appState: AppState(),
        initialLocation: AppRoutes.home,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hello, Family Member'), findsOneWidget);
    expect(find.text('No conversations yet'), findsOneWidget);
    expect(find.text('Preferred language'), findsOneWidget);
  });
}
