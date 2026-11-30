import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/app_state.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/ft_button.dart';
import '../../../core/widgets/ft_card.dart';
import '../../../core/widgets/ft_wordmark.dart';

/// Phase 1 Main App Placeholder screen shown after onboarding/authentication.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.appState});

  final AppState appState;

  Future<void> _signOut(BuildContext context) async {
    await appState.signOut();
    if (!context.mounted) return;
    context.go(AppRoutes.welcome);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final language = appState.selectedLanguage;

        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: const FtWordmark(compact: true),
            actions: [
              TextButton(
                onPressed: appState.isBusy ? null : () => _signOut(context),
                child: Text(
                  'Sign out',
                  style: AppTypography.labelMedium(color: AppColors.secondaryText),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
          ),
          body: FtResponsiveContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hello, ${appState.userName}',
                  style: AppTypography.headlineMedium(),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Your FamilyTalk space is ready.',
                  style: AppTypography.bodyLarge(color: AppColors.secondaryText),
                ),
                const SizedBox(height: AppSpacing.lg),
                InkWell(
                  onTap: () => context.push(AppRoutes.language),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  child: FtCard(
                    backgroundColor: AppColors.surface,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: const Icon(
                            Icons.language_rounded,
                            size: 18,
                            color: AppColors.primaryAccent,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Preferred language',
                                style: AppTypography.labelMedium(),
                              ),
                              Text(
                                language.label,
                                style: AppTypography.labelLarge(),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.secondaryText,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                FtCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.xl,
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: AppColors.secondaryAccentSoft,
                          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(
                            color: AppColors.secondaryAccent.withValues(alpha: 0.4),
                          ),
                        ),
                        child: const Icon(
                          Icons.chat_bubble_outline_rounded,
                          color: AppColors.primaryText,
                          size: 24,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'No conversations yet',
                        style: AppTypography.titleMedium(),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Family messaging, voice notes, and language translation will appear here in the next phase.',
                        style: AppTypography.bodyMedium(),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      FtButton(
                        label: 'Change language preference',
                        variant: FtButtonVariant.secondary,
                        onPressed: () => context.push(AppRoutes.language),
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
