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

/// Monochrome Registration screen for creating a new FamilyTalk account.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _acceptedTerms = false;
  bool _showTermsError = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _errorMessage = null;
      _showTermsError = !_acceptedTerms;
    });

    final formValid = _formKey.currentState?.validate() ?? false;
    if (!formValid || !_acceptedTerms) return;

    try {
      final registeredEmail = await widget.appState.register(
        name: _nameController.text,
        email: _emailController.text,
        password: _passwordController.text,
        passwordConfirmation: _confirmPasswordController.text,
      );
      if (!mounted) return;
      context.go(
        Uri(
          path: AppRoutes.verifyEmail,
          queryParameters: {'email': registeredEmail},
        ).toString(),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      final detailedMessage = e.fieldErrors.isNotEmpty
          ? e.fieldErrors.values.first
          : e.message;
      setState(() => _errorMessage = detailedMessage);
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
                'Create your account',
                style: AppTypography.headlineMedium(color: colors.primaryText),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Set up your profile before choosing your preferred language.',
                style: AppTypography.bodyLarge(color: colors.secondaryText),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (_errorMessage != null) ...[
                FtBanner(message: _errorMessage!),
                const SizedBox(height: AppSpacing.md),
              ],
              FtTextField(
                controller: _nameController,
                label: 'Full name',
                hintText: 'Maria Santos',
                textInputAction: TextInputAction.next,
                enabled: !isBusy,
                autofillHints: const [AutofillHints.name],
                validator: (value) {
                  if ((value?.trim() ?? '').isEmpty) {
                    return 'Please enter your full name.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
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
                hintText: 'At least 8 characters',
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.next,
                enabled: !isBusy,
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
                  onPressed: () {
                    setState(() => _obscurePassword = !_obscurePassword);
                  },
                ),
                validator: (value) {
                  final text = value ?? '';
                  if (text.isEmpty) return 'Please choose a password.';
                  if (text.length < 8) {
                    return 'Password must be at least 8 characters.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              FtTextField(
                controller: _confirmPasswordController,
                label: 'Confirm password',
                hintText: 'Re-enter your password',
                obscureText: _obscureConfirm,
                textInputAction: TextInputAction.done,
                enabled: !isBusy,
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
                  onPressed: () {
                    setState(() => _obscureConfirm = !_obscureConfirm);
                  },
                ),
                validator: (value) {
                  if ((value ?? '').isEmpty) {
                    return 'Please confirm your password.';
                  }
                  if (value != _passwordController.text) {
                    return 'Passwords do not match.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              InkWell(
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                onTap: isBusy
                    ? null
                    : () {
                        setState(() {
                          _acceptedTerms = !_acceptedTerms;
                          if (_acceptedTerms) _showTermsError = false;
                        });
                      },
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: _acceptedTerms,
                      onChanged: isBusy
                          ? null
                          : (val) {
                              setState(() {
                                _acceptedTerms = val ?? false;
                                if (_acceptedTerms) _showTermsError = false;
                              });
                            },
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          'I acknowledge the FamilyTalk Terms of Use and Privacy Notice.',
                          style: AppTypography.bodyMedium(
                            color: colors.secondaryText,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_showTermsError)
                Padding(
                  padding: const EdgeInsets.only(left: 12, top: 4),
                  child: Text(
                    'Please acknowledge the terms and privacy notice to continue.',
                    style: AppTypography.labelMedium(color: colors.primaryText),
                  ),
                ),
              const SizedBox(height: AppSpacing.lg),
              ListenableBuilder(
                listenable: widget.appState,
                builder: (context, _) {
                  return FtButton(
                    label: 'Create account',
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
                      'Already have an account?',
                      style:
                          AppTypography.bodyMedium(color: colors.secondaryText),
                    ),
                    FtButton(
                      label: 'Sign in',
                      variant: FtButtonVariant.text,
                      fullWidth: false,
                      onPressed: isBusy
                          ? null
                          : () => context.pushReplacement(AppRoutes.login),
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
