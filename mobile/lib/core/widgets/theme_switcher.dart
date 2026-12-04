import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Light/Dark theme switcher with accessible toggle switch.
class ThemeSwitcher extends StatelessWidget {
  const ThemeSwitcher({
    super.key,
    required this.selectedMode,
    required this.onChanged,
  });

  final ThemeMode selectedMode;
  final ValueChanged<ThemeMode> onChanged;

  bool get _isDark => selectedMode == ThemeMode.dark;

  static String labelFor(ThemeMode mode) {
    return mode == ThemeMode.dark ? 'Dark' : 'Light';
  }

  static IconData iconFor(ThemeMode mode) {
    return mode == ThemeMode.dark
        ? Icons.nightlight_round_outlined
        : Icons.wb_sunny_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final isDark = _isDark;
    final modeLabel = labelFor(isDark ? ThemeMode.dark : ThemeMode.light);

    return Semantics(
      toggled: isDark,
      label: 'Dark mode switch',
      child: InkWell(
        onTap: () => onChanged(isDark ? ThemeMode.light : ThemeMode.dark),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Icon(
                iconFor(isDark ? ThemeMode.dark : ThemeMode.light),
                size: 20,
                color: colors.primaryText,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Appearance',
                      style: AppTypography.titleMedium(color: colors.primaryText),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      modeLabel,
                      style: AppTypography.labelMedium(
                        color: colors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Switch.adaptive(
                value: isDark,
                activeThumbColor: Colors.white,
                activeTrackColor: colors.chatAccent,
                onChanged: (value) =>
                    onChanged(value ? ThemeMode.dark : ThemeMode.light),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
