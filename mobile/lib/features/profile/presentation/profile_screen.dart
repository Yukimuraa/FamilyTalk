import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/app_state.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../core/widgets/app_header.dart';
import '../../../core/widgets/ft_button.dart';
import '../../../core/widgets/ft_card.dart';
import '../../../core/widgets/ft_wordmark.dart';

/// Monochrome Profile screen showing user identity, language, and sign out.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.appState});

  final AppState appState;

  Future<void> _signOut(BuildContext context) async {
    await appState.signOut();
    if (!context.mounted) return;
    context.go(AppRoutes.welcome);
  }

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
                const AppHeader(title: 'Profile'),
                const SizedBox(height: AppSpacing.lg),
                FtCard(
                  child: Row(
                    children: [
                      AppAvatar(
                        name: appState.userName,
                        size: 60,
                        inverted: true,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              appState.userName,
                              style: AppTypography.titleMedium(
                                color: colors.primaryText,
                              ),
                            ),
                            if (appState.userEmail.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                appState.userEmail,
                                style: AppTypography.bodyMedium(
                                  color: colors.secondaryText,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                FtCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      InkWell(
                        onTap: () => context.push(AppRoutes.language),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Row(
                            children: [
                              Icon(
                                Icons.language_rounded,
                                size: 20,
                                color: colors.primaryText,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Preferred language',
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
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Row(
                          children: [
                            Icon(
                              Icons.groups_outlined,
                              size: 20,
                              color: colors.primaryText,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Family conversations',
                                style: AppTypography.labelLarge(
                                  color: colors.primaryText,
                                ),
                              ),
                            ),
                            Text(
                              '${appState.conversations.length}',
                              style: AppTypography.titleMedium(
                                color: colors.primaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                if (appState.isAuthenticated)
                  FtButton(
                    label: 'Sign out',
                    variant: FtButtonVariant.secondary,
                    isLoading: appState.isBusy,
                    onPressed: () => _signOut(context),
                  )
                else
                  FtButton(
                    label: 'Sign in',
                    onPressed: () => context.go(AppRoutes.login),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
