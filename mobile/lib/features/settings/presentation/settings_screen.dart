import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/app_state.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_header.dart';
import '../../../core/widgets/ft_card.dart';
import '../../../core/widgets/ft_wordmark.dart';
import '../../../core/widgets/theme_switcher.dart';

/// Monochrome Settings screen with Light/Dark/System ThemeSwitcher and language preference.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: const FtWordmark(compact: true),
          ),
          body: FtResponsiveContainer(
            maxWidth: 680,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppHeader(
                  title: 'Settings',
                  subtitle: 'Customize appearance and language.',
                ),
                const SizedBox(height: AppSpacing.lg),
                FtCard(
                  child: ThemeSwitcher(
                    selectedMode: appState.themeMode,
                    onChanged: (mode) => appState.setThemeMode(mode),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                FtCard(
                  padding: EdgeInsets.zero,
                  child: InkWell(
                    onTap: () => context.push(AppRoutes.language),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        children: [
                          Icon(
                            Icons.translate_rounded,
                            size: 20,
                            color: colors.primaryText,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Language',
                                  style: AppTypography.labelLarge(
                                    color: colors.primaryText,
                                  ),
                                ),
                                Text(
                                  appState.selectedLanguage.label,
                                  style: AppTypography.bodyMedium(
                                    color: colors.secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: colors.secondaryText,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                FtCard(
                  backgroundColor: colors.secondaryBackground,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'FamilyTalk',
                        style: AppTypography.labelLarge(
                          color: colors.primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Closer, in every language.',
                        style: AppTypography.bodyMedium(
                          color: colors.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
