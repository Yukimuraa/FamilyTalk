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
      (size: const Size(800, 600), mode: ThemeMode.system),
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
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Dark'), findsOneWidget);
      expect(find.text('System'), findsOneWidget);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(selected, ThemeMode.dark);
      expect(find.text('Current: Dark'), findsOneWidget);

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(selected, ThemeMode.light);
      expect(find.text('Current: Light'), findsOneWidget);
    }
  });
}
