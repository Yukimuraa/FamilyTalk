import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/ft_button.dart';
import '../../../core/widgets/ft_card.dart';
import '../../../core/widgets/ft_wordmark.dart';

/// In-memory route arguments handed off from [ResetPasswordLinkScreen] to Phase D's New Password screen.
@immutable
class ResetPasswordLinkArgs {
  const ResetPasswordLinkArgs({
    required this.token,
    required this.email,
  });

  final String token;
  final String email;
}

/// Phase C password-reset link preparation screen.
///
/// Validates that `token` and `email` query parameters are present and non-empty
/// in memory without exposing them in the UI, logging them, or persisting them.
class ResetPasswordLinkScreen extends StatefulWidget {
  const ResetPasswordLinkScreen({
    super.key,
    required this.token,
    required this.email,
  });

  final String? token;
  final String? email;

  @override
  State<ResetPasswordLinkScreen> createState() =>
      _ResetPasswordLinkScreenState();
}

class _ResetPasswordLinkScreenState extends State<ResetPasswordLinkScreen> {
  late final String _token = (widget.token ?? '').trim();
  late final String _email = (widget.email ?? '').trim();

  bool get _hasValidShape => _token.isNotEmpty && _email.isNotEmpty;

  void _continueToNewPassword() {
    if (!_hasValidShape) return;
    context.go(
      AppRoutes.newPassword,
      extra: ResetPasswordLinkArgs(
        token: _token,
        email: _email,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const FtWordmark(compact: true),
      ),
      body: FtResponsiveContainer(
        child: FtCard(
          child: _hasValidShape
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.lock_reset_outlined,
                      size: 28,
                      color: colors.chatAccent,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Reset your password',
                      style: AppTypography.headlineMedium(
                        color: colors.primaryText,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Your password reset link is ready. Continue to create a new password.',
                      style: AppTypography.bodyLarge(
                        color: colors.secondaryText,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    FtButton(
                      label: 'Continue',
                      onPressed: _continueToNewPassword,
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.link_off_rounded,
                      size: 28,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Invalid reset link',
                      style: AppTypography.headlineMedium(
                        color: colors.primaryText,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'This password reset link is incomplete or invalid. Request a new password reset link to continue.',
                      style: AppTypography.bodyLarge(
                        color: colors.secondaryText,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    FtButton(
                      label: 'Request a New Link',
                      onPressed: () => context.go(AppRoutes.forgotPassword),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Center(
                      child: FtButton(
                        label: 'Back to Login',
                        variant: FtButtonVariant.text,
                        fullWidth: false,
                        onPressed: () => context.go(AppRoutes.login),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
