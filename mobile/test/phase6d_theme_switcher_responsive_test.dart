import 'package:familytalk/core/theme/app_theme.dart';
import 'package:familytalk/core/widgets/theme_switcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'ThemeSwitcher renders without overflow at 360px and wide viewports in Light and Dark themes',
      (tester) async {
    for (final testCase in [
      (size: const Size(360, 640), mode: ThemeMode.light),
      (size: const Size(360, 640), mode: ThemeMode.dark),
      (size: const Size(800, 600), mode: ThemeMode.light),
    ]) {
      tester.view.physicalSize = testCase.size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      ThemeMode selected = testCase.mode;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: selected,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: StatefulBuilder(
                builder: (context, setState) => ThemeSwitcher(
                  selectedMode: selected,
                  onChanged: (next) => setState(() => selected = next),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('System'), findsNothing);
      expect(find.byType(Switch), findsOneWidget);

      final initialIsDark = testCase.mode == ThemeMode.dark;
      expect(find.text(initialIsDark ? 'Dark' : 'Light'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(selected, initialIsDark ? ThemeMode.light : ThemeMode.dark);
    }
  });
}
