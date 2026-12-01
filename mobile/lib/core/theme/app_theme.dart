import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

/// Monochrome Material 3 Light and Dark themes for FamilyTalk.
abstract final class AppTheme {
  static ThemeData get light => _buildTheme(
        brightness: Brightness.light,
        palette: FamilyTalkColors.light,
      );

  static ThemeData get dark => _buildTheme(
        brightness: Brightness.dark,
        palette: FamilyTalkColors.dark,
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required FamilyTalkColors palette,
  }) {
    final isDark = brightness == Brightness.dark;
    final textTheme = AppTypography.buildTextTheme(
      primaryText: palette.primaryText,
      secondaryText: palette.secondaryText,
    );

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: palette.primaryButton,
      onPrimary: palette.primaryButtonText,
      secondary: palette.secondaryText,
      onSecondary: palette.background,
      error: palette.primaryText,
      onError: palette.background,
      surface: palette.surface,
      onSurface: palette.primaryText,
      outline: palette.border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: palette.background,
      colorScheme: colorScheme,
      extensions: [palette],
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        foregroundColor: palette.primaryText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppTypography.titleMedium(color: palette.primaryText),
        iconTheme: IconThemeData(color: palette.primaryText),
      ),
      dividerTheme: DividerThemeData(
        color: palette.border,
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.background,
        indicatorColor: palette.secondaryBackground,
        elevation: 0,
        height: 64,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return AppTypography.labelMedium(
            color: selected ? palette.primaryText : palette.secondaryText,
          ).copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? palette.primaryText : palette.secondaryText,
            size: 22,
          );
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
        ),
        side: BorderSide(color: palette.border, width: 1.5),
        checkColor: WidgetStatePropertyAll(palette.primaryButtonText),
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.primaryButton;
          }
          return palette.background;
        }),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.primaryText,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? AppColors.white : AppColors.nearBlack,
        contentTextStyle: AppTypography.bodyMedium(
          color: isDark ? AppColors.nearBlack : AppColors.white,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
      ),
    );
  }
}
