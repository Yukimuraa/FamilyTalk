import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Theme switcher supporting Light, Dark, and System modes with sun/moon icons.
class ThemeSwitcher extends StatelessWidget {
  const ThemeSwitcher({
    super.key,
    required this.selectedMode,
    required this.onChanged,
  });

  final ThemeMode selectedMode;
  final ValueChanged<ThemeMode> onChanged;

  static String labelFor(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => 'Light',
      ThemeMode.dark => 'Dark',
      ThemeMode.system => 'System',
    };
  }

  static IconData iconFor(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => Icons.wb_sunny_outlined,
      ThemeMode.dark => Icons.nightlight_round_outlined,
      ThemeMode.system => Icons.brightness_auto_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    iconFor(selectedMode),
                    size: 18,
                    color: colors.primaryText,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'Appearance',
                    style: AppTypography.titleMedium(color: colors.primaryText),
                  ),
                ],
              ),
              Text(
                'Current: ${labelFor(selectedMode)}',
                style: AppTypography.labelMedium(color: colors.secondaryText),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: colors.secondaryBackground,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            children: [
              for (final mode in [
                ThemeMode.light,
                ThemeMode.dark,
                ThemeMode.system,
              ])
                Expanded(
                  child: _ThemeOptionButton(
                    mode: mode,
                    isSelected: selectedMode == mode,
                    onTap: () => onChanged(mode),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ThemeOptionButton extends StatelessWidget {
  const _ThemeOptionButton({
    required this.mode,
    required this.isSelected,
    required this.onTap,
  });

  final ThemeMode mode;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Semantics(
      selected: isSelected,
      button: true,
      label: '${ThemeSwitcher.labelFor(mode)} theme',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: isSelected ? colors.primaryButton : Colors.transparent,
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                ThemeSwitcher.iconFor(mode),
                size: 16,
                color: isSelected
                    ? colors.primaryButtonText
                    : colors.secondaryText,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  ThemeSwitcher.labelFor(mode),
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelMedium(
                    color: isSelected
                        ? colors.primaryButtonText
                        : colors.secondaryText,
                  ).copyWith(
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
