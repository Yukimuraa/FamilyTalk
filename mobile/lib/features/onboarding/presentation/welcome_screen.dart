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

/// Monochrome Welcome / Onboarding screen introducing FamilyTalk.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Scaffold(
      body: FtResponsiveContainer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppSpacing.md),
                const FtWordmark(),
                const SizedBox(height: AppSpacing.xxl),
                Text(
                  'Closer, in every language.',
                  style: AppTypography.displayLarge(color: colors.primaryText),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'A quiet, personal space for family across the Philippines and the United States to stay connected—in English, Filipino, and Hiligaynon.',
                  style: AppTypography.bodyLarge(color: colors.secondaryText),
                ),
                const SizedBox(height: AppSpacing.xl),
                FtCard(
                  backgroundColor: colors.secondaryBackground,
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _WelcomeFeatureRow(
                        icon: Icons.translate_rounded,
                        title: 'Built for your family’s languages',
                        subtitle:
                            'English, Filipino / Tagalog, and Hiligaynon / Ilonggo.',
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
                        child: Divider(),
                      ),
                      _WelcomeFeatureRow(
                        icon: Icons.lock_outline_rounded,
                        title: 'Private by design',
                        subtitle:
                            'Made only for the people you invite into your circle.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xl),
              child: Column(
                children: [
                  FtButton(
                    label: 'Get Started',
                    onPressed: () => context.push(AppRoutes.register),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Already have an account?',
                        style:
                            AppTypography.bodyMedium(color: colors.secondaryText),
                      ),
                      FtButton(
                        label: 'Sign in',
                        variant: FtButtonVariant.text,
                        fullWidth: false,
                        onPressed: () => context.push(AppRoutes.login),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WelcomeFeatureRow extends StatelessWidget {
  const _WelcomeFeatureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            border: Border.all(color: colors.border),
          ),
          child: Icon(icon, size: 18, color: colors.primaryText),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTypography.labelLarge(color: colors.primaryText),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppTypography.bodyMedium(color: colors.secondaryText),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
