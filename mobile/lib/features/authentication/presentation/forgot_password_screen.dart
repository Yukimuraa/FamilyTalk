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

/// Monochrome Forgot Password screen with neutral email recovery confirmation.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({
    super.key,
    required this.appState,
  });

  final AppState appState;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();

  bool _isSubmitting = false;
  bool _submitted = false;
  String? _submittedEmail;
  String? _errorMessage;

  static final RegExp _emailRegex = RegExp(
    r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
  );

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() => _errorMessage = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final email = _emailController.text.trim();
    setState(() => _isSubmitting = true);

    try {
      await widget.appState.requestPasswordReset(email: email);
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitted = true;
        _submittedEmail = email;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      final fieldError = e.fieldErrors['email'];
      setState(() {
        _isSubmitting = false;
        _errorMessage = fieldError ?? e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage =
            'Unable to process your request right now. Please try again.';
      });
    }
  }

  void _backToLogin() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back to Login',
          onPressed: _isSubmitting ? null : _backToLogin,
        ),
      ),
      body: FtResponsiveContainer(
        child: _submitted ? _buildSuccessState(colors) : _buildFormState(colors),
      ),
    );
  }

  Widget _buildFormState(FamilyTalkColors colors) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Forgot password?',
            style: AppTypography.headlineMedium(color: colors.primaryText),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            "Don't worry. Enter your email address and we'll send you a link to reset your password.",
            style: AppTypography.bodyLarge(color: colors.secondaryText),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_errorMessage != null) ...[
            FtBanner(message: _errorMessage!),
            const SizedBox(height: AppSpacing.md),
          ],
          FtTextField(
            controller: _emailController,
            label: 'Email address',
            hintText: 'you@example.com',
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            enabled: !_isSubmitting,
            autofillHints: const [AutofillHints.email],
            onFieldSubmitted: (_) => _submit(),
            validator: (value) {
              final trimmed = value?.trim() ?? '';
              if (trimmed.isEmpty) return 'Please enter your email address.';
              if (!_emailRegex.hasMatch(trimmed)) {
                return 'Please enter a valid email address.';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          FtButton(
            label: 'Send Reset Link',
            isLoading: _isSubmitting,
            onPressed: _isSubmitting ? null : _submit,
          ),
          const SizedBox(height: AppSpacing.sm),
          Center(
            child: FtButton(
              label: 'Back to Login',
              variant: FtButtonVariant.text,
              fullWidth: false,
              onPressed: _isSubmitting ? null : _backToLogin,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessState(FamilyTalkColors colors) {
    return FtCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.mark_email_read_outlined,
            size: 28,
            color: colors.chatAccent,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Check your email',
            style: AppTypography.headlineMedium(color: colors.primaryText),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            "If an account exists for this email address, you'll receive a password reset link shortly.",
            style: AppTypography.bodyLarge(color: colors.secondaryText),
          ),
          if (_submittedEmail != null && _submittedEmail!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              child: Text(
                _submittedEmail!,
                style: AppTypography.bodyMedium(color: colors.primaryText)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          FtButton(
            label: 'Back to Login',
            onPressed: () => context.go(AppRoutes.login),
          ),
          const SizedBox(height: AppSpacing.xs),
          Center(
            child: FtButton(
              label: 'Try another email',
              variant: FtButtonVariant.text,
              fullWidth: false,
              onPressed: () {
                setState(() {
                  _submitted = false;
                  _errorMessage = null;
                });
              },
            ),
          ),
        ],
      ),
    );
  }
}
