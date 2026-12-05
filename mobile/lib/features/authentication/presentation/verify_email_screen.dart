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
import '../../../core/widgets/ft_wordmark.dart';

/// Email verification screen supporting both post-registration pending state
/// and verification-link query parameters (`id`, `hash`, `expires`, `signature`).
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({
    super.key,
    required this.appState,
    this.email,
    this.id,
    this.hash,
    this.expires,
    this.signature,
  });

  final AppState appState;
  final String? email;
  final String? id;
  final String? hash;
  final String? expires;
  final String? signature;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  bool _isVerifyingLink = false;
  bool _isCheckingStatus = false;
  bool _isResending = false;
  bool _verified = false;
  bool _linkExpiredOrInvalid = false;
  String? _statusMessage;
  String? _errorMessage;

  late final String _email = (widget.email ?? '').trim();
  late final String _id = (widget.id ?? '').trim();
  late final String _hash = (widget.hash ?? '').trim();
  late final String _expires = (widget.expires ?? '').trim();
  late final String _signature = (widget.signature ?? '').trim();

  bool get _hasVerificationLinkParams =>
      _id.isNotEmpty ||
      _hash.isNotEmpty ||
      _expires.isNotEmpty ||
      _signature.isNotEmpty;

  bool get _hasCompleteLinkParams =>
      _id.isNotEmpty &&
      _hash.isNotEmpty &&
      _expires.isNotEmpty &&
      _signature.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_hasVerificationLinkParams || _email.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _verifyFromLink();
        }
      });
    }
  }

  String _maskEmail(String raw) {
    final trimmed = raw.trim();
    final parts = trimmed.split('@');
    if (parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty) {
      return trimmed;
    }
    final local = parts[0];
    final prefix = local.length <= 2 ? local[0] : local.substring(0, 2);
    return '$prefix***@${parts[1]}';
  }

  Future<void> _verifyFromLink() async {
    if (_isVerifyingLink) return;
    if (!_hasCompleteLinkParams) {
      setState(() {
        _linkExpiredOrInvalid = true;
        _errorMessage =
            'This verification link is incomplete or invalid. Please request a new verification email.';
      });
      return;
    }

    setState(() {
      _isVerifyingLink = true;
      _errorMessage = null;
      _statusMessage = null;
    });

    try {
      final message = await widget.appState.verifyEmail(
        id: _id,
        hash: _hash,
        expires: _expires,
        signature: _signature,
      );
      if (!mounted) return;
      setState(() {
        _isVerifyingLink = false;
        _verified = true;
        _statusMessage =
            message.isNotEmpty ? message : 'Your email has been verified successfully.';
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isVerifyingLink = false;
        _linkExpiredOrInvalid = true;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isVerifyingLink = false;
        _linkExpiredOrInvalid = true;
        _errorMessage = 'Unable to verify your email right now. Please try again.';
      });
    }
  }

  Future<void> _checkStatus() async {
    if (_isCheckingStatus || _email.isEmpty) return;
    setState(() {
      _isCheckingStatus = true;
      _errorMessage = null;
      _statusMessage = null;
    });

    try {
      final isVerified =
          await widget.appState.checkEmailVerificationStatus(email: _email);
      if (!mounted) return;
      if (isVerified) {
        setState(() {
          _isCheckingStatus = false;
          _verified = true;
          _statusMessage =
              'Your email address has been verified. You can now sign in to FamilyTalk.';
        });
      } else {
        setState(() {
          _isCheckingStatus = false;
          _errorMessage =
              'Your email is not verified yet. Please check your inbox and click the verification link.';
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isCheckingStatus = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCheckingStatus = false;
        _errorMessage = 'Unable to check verification status right now.';
      });
    }
  }

  Future<void> _resendEmail() async {
    if (_isResending || _email.isEmpty) return;
    setState(() {
      _isResending = true;
      _errorMessage = null;
      _statusMessage = null;
    });

    try {
      final message =
          await widget.appState.resendVerificationEmail(email: _email);
      if (!mounted) return;
      setState(() {
        _isResending = false;
        _statusMessage = message;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isResending = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isResending = false;
        _errorMessage = 'Unable to resend verification email right now.';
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
        child: FtCard(
          child: _buildContent(colors),
        ),
      ),
    );
  }

  Widget _buildContent(FamilyTalkColors colors) {
    if (_isVerifyingLink) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: CircularProgressIndicator(),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Verifying your email...',
            style: AppTypography.titleMedium(color: colors.primaryText),
          ),
        ],
      );
    }

    if (_verified) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.verified_outlined,
            size: 28,
            color: colors.chatAccent,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Email verified!',
            style: AppTypography.headlineMedium(color: colors.primaryText),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Your email has been verified successfully.',
            style: AppTypography.bodyLarge(color: colors.secondaryText),
          ),
          const SizedBox(height: AppSpacing.lg),
          FtButton(
            label: 'Continue to Login',
            onPressed: () => context.go(AppRoutes.login),
          ),
        ],
      );
    }

    if (_linkExpiredOrInvalid) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.link_off_rounded,
            size: 28,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Verification link invalid or expired',
            style: AppTypography.headlineMedium(color: colors.primaryText),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            _errorMessage ??
                'This verification link is no longer valid. Please request a new verification email.',
            style: AppTypography.bodyLarge(color: colors.secondaryText),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: AppSpacing.md),
            FtBanner(message: _statusMessage!, isError: false),
          ],
          const SizedBox(height: AppSpacing.lg),
          if (_email.isNotEmpty) ...[
            FtButton(
              label: 'Resend email',
              isLoading: _isResending,
              onPressed: _isResending ? null : _resendEmail,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          FtButton(
            label: 'Back to Login',
            variant: _email.isNotEmpty
                ? FtButtonVariant.secondary
                : FtButtonVariant.primary,
            onPressed: () => context.go(AppRoutes.login),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.mark_email_unread_outlined,
          size: 28,
          color: colors.chatAccent,
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Verify your email',
          style: AppTypography.headlineMedium(color: colors.primaryText),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          _email.isNotEmpty
              ? 'We sent a verification email to ${_maskEmail(_email)}. Click the link in the email to activate your account.'
              : 'We sent a verification email to your address. Click the link in the email to activate your account.',
          style: AppTypography.bodyLarge(color: colors.secondaryText),
        ),
        if (_statusMessage != null) ...[
          const SizedBox(height: AppSpacing.md),
          FtBanner(message: _statusMessage!, isError: false),
        ],
        if (_errorMessage != null) ...[
          const SizedBox(height: AppSpacing.md),
          FtBanner(message: _errorMessage!),
        ],
        const SizedBox(height: AppSpacing.lg),
        if (_email.isNotEmpty) ...[
          FtButton(
            label: "I've verified my email",
            isLoading: _isCheckingStatus,
            onPressed: (_isCheckingStatus || _isResending) ? null : _checkStatus,
          ),
          const SizedBox(height: AppSpacing.sm),
          FtButton(
            label: 'Resend email',
            variant: FtButtonVariant.secondary,
            isLoading: _isResending,
            onPressed: (_isResending || _isCheckingStatus) ? null : _resendEmail,
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        Center(
          child: FtButton(
            label: 'Back to Login',
            variant: FtButtonVariant.text,
            fullWidth: false,
            onPressed: () => context.go(AppRoutes.login),
          ),
        ),
      ],
    );
  }
}
