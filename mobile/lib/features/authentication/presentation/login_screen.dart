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

/// Monochrome Login screen for existing FamilyTalk members.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _rememberMe = false;
  bool _needsVerification = false;
  bool _isResendingVerification = false;
  String? _statusMessage;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _errorMessage = null;
      _statusMessage = null;
      _needsVerification = false;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;

    try {
      await widget.appState.signIn(
        email: _emailController.text,
        password: _passwordController.text,
        rememberMe: _rememberMe,
      );
      if (!mounted) return;
      context.go(AppRoutes.home);
    } on ApiException catch (e) {
      if (!mounted) return;
      final unverified = e.statusCode == 403 &&
          e.fieldErrors['code'] == 'email_not_verified';
      setState(() {
        _needsVerification = unverified;
        _errorMessage = unverified
            ? 'Please verify your email address before logging in.'
            : e.message;
      });
    }
  }

  Future<void> _resendVerification() async {
    if (_isResendingVerification) return;
    final email = _emailController.text.trim();
    if (email.isEmpty) return;

    setState(() {
      _isResendingVerification = true;
      _statusMessage = null;
    });

    try {
      final message =
          await widget.appState.resendVerificationEmail(email: email);
      if (!mounted) return;
      setState(() {
        _isResendingVerification = false;
        _statusMessage = message;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isResendingVerification = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isResendingVerification = false;
        _errorMessage = 'Unable to resend verification email right now.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final isBusy = widget.appState.isBusy;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back',
          onPressed: isBusy ? null : () => context.pop(),
        ),
      ),
      body: FtResponsiveContainer(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome back',
                style: AppTypography.headlineMedium(color: colors.primaryText),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Sign in to continue with your family.',
                style: AppTypography.bodyLarge(color: colors.secondaryText),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (_errorMessage != null) ...[
                FtBanner(message: _errorMessage!),
                const SizedBox(height: AppSpacing.sm),
              ],
              if (_statusMessage != null) ...[
                FtBanner(message: _statusMessage!, isError: false),
                const SizedBox(height: AppSpacing.sm),
              ],
              if (_needsVerification) ...[
                FtButton(
                  label: 'Resend verification email',
                  variant: FtButtonVariant.secondary,
                  isLoading: _isResendingVerification,
                  onPressed:
                      _isResendingVerification ? null : _resendVerification,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              FtTextField(
                controller: _emailController,
                label: 'Email',
                hintText: 'you@example.com',
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                enabled: !isBusy,
                autofillHints: const [AutofillHints.email],
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) return 'Please enter your email address.';
                  if (!trimmed.contains('@') || !trimmed.contains('.')) {
                    return 'Please enter a valid email address.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              FtTextField(
                controller: _passwordController,
                label: 'Password',
                hintText: 'Enter your password',
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                enabled: !isBusy,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _submit(),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                    color: colors.secondaryText,
                  ),
                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                  onPressed: () {
                    setState(() => _obscurePassword = !_obscurePassword);
                  },
                ),
                validator: (value) {
                  if ((value ?? '').isEmpty) {
                    return 'Please enter your password.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: AppSpacing.xs,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    onTap: isBusy
                        ? null
                        : () => setState(() => _rememberMe = !_rememberMe),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: _rememberMe,
                          onChanged: isBusy
                              ? null
                              : (val) =>
                                  setState(() => _rememberMe = val ?? false),
                        ),
                        Text(
                          'Remember me',
                          style: AppTypography.bodyMedium(
                            color: colors.secondaryText,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                      ],
                    ),
                  ),
                  FtButton(
                    label: 'Forgot password?',
                    variant: FtButtonVariant.text,
                    fullWidth: false,
                    onPressed: isBusy
                        ? null
                        : () => context.push(AppRoutes.forgotPassword),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              ListenableBuilder(
                listenable: widget.appState,
                builder: (context, _) {
                  return FtButton(
                    label: 'Sign in',
                    isLoading: widget.appState.isBusy,
                    onPressed: _submit,
                  );
                },
              ),
              const SizedBox(height: AppSpacing.md),
              Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'New to FamilyTalk?',
                      style:
                          AppTypography.bodyMedium(color: colors.secondaryText),
                    ),
                    FtButton(
                      label: 'Create account',
                      variant: FtButtonVariant.text,
                      fullWidth: false,
                      onPressed: isBusy
                          ? null
                          : () => context.pushReplacement(AppRoutes.register),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
