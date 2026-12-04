import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/app_state.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/services/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/ft_button.dart';
import '../../../core/widgets/ft_card.dart';
import '../../../core/widgets/ft_text_field.dart';
import '../../../core/widgets/ft_wordmark.dart';
import 'reset_password_link_screen.dart';

/// Phase D New Password screen connected to `POST /api/reset-password`.
class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({
    super.key,
    required this.appState,
    required this.args,
  });

  final AppState appState;
  final ResetPasswordLinkArgs? args;

  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  late String _token = (widget.args?.token ?? '').trim();
  late String _email = (widget.args?.email ?? '').trim();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isSubmitting = false;
  bool _tokenInvalid = false;
  bool _resetSucceeded = false;
  String? _errorMessage;

  bool get _hasValidArgs => _token.isNotEmpty && _email.isNotEmpty;

  @override
  void dispose() {
    _token = '';
    _email = '';
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting || !_hasValidArgs) return;
    setState(() => _errorMessage = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSubmitting = true);
    try {
      await widget.appState.resetPassword(
        email: _email,
        token: _token,
        password: _passwordController.text,
        passwordConfirmation: _confirmController.text,
      );
      if (!mounted) return;
      _token = '';
      _email = '';
      _passwordController.clear();
      _confirmController.clear();
      setState(() {
        _isSubmitting = false;
        _resetSucceeded = true;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 429) {
        setState(() {
          _isSubmitting = false;
          _errorMessage =
              'Too many password reset attempts. Please wait a minute and try again.';
        });
        return;
      }

      final isTokenOrEmailFailure = e.statusCode == 422 &&
          (e.fieldErrors.containsKey('token') ||
              e.fieldErrors.containsKey('email'));
      if (isTokenOrEmailFailure) {
        _token = '';
        _email = '';
        setState(() {
          _isSubmitting = false;
          _tokenInvalid = true;
        });
        return;
      }

      final passwordError = e.fieldErrors['password'];
      setState(() {
        _isSubmitting = false;
        _errorMessage = passwordError ?? e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage =
            'Unable to reset your password right now. Please try again.';
      });
    }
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
        child: _buildBody(colors),
      ),
    );
  }

  Widget _buildBody(FamilyTalkColors colors) {
    if (_resetSucceeded) {
      return FtCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              size: 28,
              color: colors.chatAccent,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Password updated!',
              style: AppTypography.headlineMedium(color: colors.primaryText),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Your FamilyTalk password has been successfully changed. You can now sign in using your new password.',
              style: AppTypography.bodyLarge(color: colors.secondaryText),
            ),
            const SizedBox(height: AppSpacing.lg),
            FtButton(
              label: 'Continue to Login',
              onPressed: () => context.go(AppRoutes.login),
            ),
          ],
        ),
      );
    }

    if (_tokenInvalid) {
      return FtCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.link_off_rounded,
              size: 28,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Reset link expired or invalid',
              style: AppTypography.headlineMedium(color: colors.primaryText),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'This password reset link is no longer valid. Request a new password reset link to continue.',
              style: AppTypography.bodyLarge(color: colors.secondaryText),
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
      );
    }

    if (!_hasValidArgs) {
      return FtCard(
        child: Column(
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
              style: AppTypography.headlineMedium(color: colors.primaryText),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'This password reset link is incomplete or invalid. Request a new password reset link to continue.',
              style: AppTypography.bodyLarge(color: colors.secondaryText),
            ),
            const SizedBox(height: AppSpacing.lg),
            FtButton(
              label: 'Request a New Link',
              onPressed: () => context.go(AppRoutes.forgotPassword),
            ),
          ],
        ),
      );
    }

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Create new password',
            style: AppTypography.headlineMedium(color: colors.primaryText),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Choose a strong password for your FamilyTalk account.',
            style: AppTypography.bodyLarge(color: colors.secondaryText),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Minimum 8 characters.',
            style: AppTypography.labelMedium(color: colors.secondaryText),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_errorMessage != null) ...[
            FtBanner(message: _errorMessage!),
            const SizedBox(height: AppSpacing.md),
          ],
          FtTextField(
            controller: _passwordController,
            label: 'New password',
            hintText: 'Minimum 8 characters',
            obscureText: _obscurePassword,
            keyboardType: TextInputType.visiblePassword,
            textInputAction: TextInputAction.next,
            enabled: !_isSubmitting,
            autofillHints: const [AutofillHints.newPassword],
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 20,
                color: colors.secondaryText,
              ),
              tooltip: _obscurePassword ? 'Show password' : 'Hide password',
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Please enter a new password.';
              }
              if (value.length < 8) {
                return 'Password must be at least 8 characters.';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.md),
          FtTextField(
            controller: _confirmController,
            label: 'Confirm new password',
            hintText: 'Re-enter your new password',
            obscureText: _obscureConfirm,
            keyboardType: TextInputType.visiblePassword,
            textInputAction: TextInputAction.done,
            enabled: !_isSubmitting,
            autofillHints: const [AutofillHints.newPassword],
            onFieldSubmitted: (_) => _submit(),
            suffixIcon: IconButton(
              icon: Icon(
                _obscureConfirm
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 20,
                color: colors.secondaryText,
              ),
              tooltip: _obscureConfirm ? 'Show password' : 'Hide password',
              onPressed: () =>
                  setState(() => _obscureConfirm = !_obscureConfirm),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Please confirm your new password.';
              }
              if (value != _passwordController.text) {
                return 'Passwords do not match.';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          FtButton(
            label: 'Reset Password',
            isLoading: _isSubmitting,
            onPressed: _isSubmitting ? null : _submit,
          ),
          const SizedBox(height: AppSpacing.sm),
          Center(
            child: FtButton(
              label: 'Back to Login',
              variant: FtButtonVariant.text,
              fullWidth: false,
              onPressed:
                  _isSubmitting ? null : () => context.go(AppRoutes.login),
            ),
          ),
        ],
      ),
    );
  }
}
