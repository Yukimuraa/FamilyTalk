import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/app_state.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/services/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_avatar.dart';

/// Minimal, editorial Profile screen with editable identity, 2-step email verification,
/// preferred language, family conversations entry, and confirmed sign out.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.appState,
  });

  final AppState appState;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.appState.isAuthenticated) return;
      widget.appState.loadAvatar();
      if (widget.appState.conversations.isEmpty &&
          !widget.appState.isLoadingConversations) {
        widget.appState.loadConversations();
      }
    });
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    final errorColor = Theme.of(context).colorScheme.error;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? errorColor : null,
        ),
      );
  }

  Future<void> _showAvatarSheet() async {
    final colors = context.ftColors;
    final errorColor = Theme.of(context).colorScheme.error;
    final hasAvatar = widget.appState.hasAvatar;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: Icon(
                    Icons.photo_library_outlined,
                    color: colors.primaryText,
                  ),
                  title: Text(
                    hasAvatar ? 'Change photo' : 'Upload photo',
                    style: AppTypography.bodyMedium(color: colors.primaryText),
                  ),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    try {
                      final picked = await widget.appState.pickAndUploadAvatar();
                      if (picked) {
                        _showMessage('Profile photo updated.');
                      }
                    } on ApiException catch (e) {
                      _showMessage(e.message, isError: true);
                    } catch (e, st) {
                      if (kDebugMode) {
                        debugPrint('[ProfileScreen] Avatar upload error: $e\n$st');
                      }
                      _showMessage(
                        'Unable to upload profile photo. Please try again.',
                        isError: true,
                      );
                    }
                  },
                ),
                if (hasAvatar)
                  ListTile(
                    leading: Icon(
                      Icons.delete_outline,
                      color: errorColor,
                    ),
                    title: Text(
                      'Remove photo',
                      style: AppTypography.bodyMedium(color: errorColor),
                    ),
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      try {
                        await widget.appState.removeAvatar();
                        _showMessage('Profile photo removed.');
                      } on ApiException catch (e) {
                        _showMessage(e.message, isError: true);
                      } catch (_) {
                        _showMessage(
                          'Unable to remove profile photo.',
                          isError: true,
                        );
                      }
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showEditNameDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _EditNameDialog(
        initialName: widget.appState.userName,
        onSave: widget.appState.updateProfileName,
        onSuccess: () => _showMessage('Display name updated.'),
      ),
    );
  }

  Future<void> _showEmailChangeDialog({bool startOnVerify = false}) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _EmailChangeDialog(
        appState: widget.appState,
        startOnVerify: startOnVerify,
        onSuccess: () => _showMessage('Email address updated.'),
      ),
    );
  }

  Future<void> _confirmSignOut() async {
    final errorColor = Theme.of(context).colorScheme.error;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Sign out'),
          content: const Text(
            'Are you sure you want to sign out of FamilyTalk?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: errorColor,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Sign out'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      final revokedOnServer = await widget.appState.signOut();
      if (!revokedOnServer) {
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Signed out locally, but server token revocation could not be confirmed.',
              ),
            ),
          );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final errorColor = Theme.of(context).colorScheme.error;

    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final lang = widget.appState.selectedLanguage;
        final pendingEmail = widget.appState.pendingEmail;
        final groupCount = widget.appState.conversations.length;

        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.xxl * 2 + AppSpacing.lg,
              ),
              children: [
                Text(
                  'Profile',
                  style: AppTypography.headlineMedium(color: colors.primaryText),
                ),
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: colors.border),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: _showAvatarSheet,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            AppAvatar(
                              name: widget.appState.userName,
                              size: 56,
                              inverted: true,
                              imageBytes: widget.appState.avatarBytes,
                            ),
                            Positioned(
                              right: -2,
                              bottom: -2,
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: colors.chatAccent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colors.surface,
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.camera_alt_outlined,
                                  size: 11,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.appState.userName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.titleMedium(
                                color: colors.primaryText,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.appState.userEmail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.labelMedium(
                                color: colors.secondaryText,
                              ),
                            ),
                            if (pendingEmail != null) ...[
                              const SizedBox(height: 6),
                              GestureDetector(
                                onTap: () => _showEmailChangeDialog(
                                  startOnVerify: true,
                                ),
                                child: Text(
                                  'Verify pending: $pendingEmail',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.labelMedium(
                                    color: colors.chatAccent,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: _showAvatarSheet,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Edit photo',
                          style: AppTypography.labelMedium(
                            color: colors.chatAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'ACCOUNT',
                  style: AppTypography.labelMedium(color: colors.secondaryText),
                ),
                const SizedBox(height: AppSpacing.sm),
                _SectionCard(
                  children: [
                    _ProfileRow(
                      icon: Icons.person_outline,
                      label: 'Display name',
                      value: widget.appState.userName,
                      trailingIcon: Icons.edit_outlined,
                      onTap: _showEditNameDialog,
                    ),
                    _ProfileRow(
                      icon: Icons.mail_outline,
                      label: 'Email address',
                      value: pendingEmail != null
                          ? '${widget.appState.userEmail} · Pending verification'
                          : widget.appState.userEmail,
                      trailingIcon: Icons.edit_outlined,
                      onTap: () => _showEmailChangeDialog(
                        startOnVerify: pendingEmail != null,
                      ),
                    ),
                    _ProfileRow(
                      icon: Icons.translate_outlined,
                      label: 'Preferred language',
                      value: lang.label,
                      trailingIcon: Icons.chevron_right,
                      onTap: () => context.push(AppRoutes.language),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'FAMILY',
                  style: AppTypography.labelMedium(color: colors.secondaryText),
                ),
                const SizedBox(height: AppSpacing.sm),
                _SectionCard(
                  children: [
                    _ProfileRow(
                      icon: Icons.forum_outlined,
                      label: 'Family conversations',
                      value:
                          '$groupCount ${groupCount == 1 ? 'group' : 'groups'}',
                      trailingIcon: Icons.chevron_right,
                      onTap: () =>
                          context.push(AppRoutes.familyConversations),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                _SectionCard(
                  children: [
                    InkWell(
                      onTap: widget.appState.isBusy ? null : _confirmSignOut,
                      borderRadius: BorderRadius.circular(24),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.sm + 4,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.logout_rounded,
                              size: 18,
                              color: errorColor,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Text(
                                widget.appState.isBusy
                                    ? 'Signing out...'
                                    : 'Sign out',
                                style: AppTypography.bodyMedium(
                                  color: errorColor,
                                ).copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: children,
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.trailingIcon,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final IconData trailingIcon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 3,
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: colors.secondaryText),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppTypography.labelMedium(color: colors.secondaryText),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMedium(color: colors.primaryText),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Icon(trailingIcon, size: 18, color: colors.secondaryText),
          ],
        ),
      ),
    );
  }
}

class _EditNameDialog extends StatefulWidget {
  const _EditNameDialog({
    required this.initialName,
    required this.onSave,
    required this.onSuccess,
  });

  final String initialName;
  final Future<void> Function(String name) onSave;
  final VoidCallback onSuccess;

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );
  String? _errorText;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = 'Display name cannot be empty.');
      return;
    }
    setState(() {
      _saving = true;
      _errorText = null;
    });
    try {
      await widget.onSave(trimmed);
      if (mounted) {
        Navigator.of(context).pop();
      }
      widget.onSuccess();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _errorText = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _errorText = 'Unable to update display name.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit display name'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: 'Display name',
          errorText: _errorText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving...' : 'Save'),
        ),
      ],
    );
  }
}

class _EmailChangeDialog extends StatefulWidget {
  const _EmailChangeDialog({
    required this.appState,
    required this.startOnVerify,
    required this.onSuccess,
  });

  final AppState appState;
  final bool startOnVerify;
  final VoidCallback onSuccess;

  @override
  State<_EmailChangeDialog> createState() => _EmailChangeDialogState();
}

class _EmailChangeDialogState extends State<_EmailChangeDialog> {
  late final TextEditingController _emailController = TextEditingController(
    text: widget.startOnVerify ? (widget.appState.pendingEmail ?? '') : '',
  );
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();

  late bool _awaitingCode =
      widget.startOnVerify && widget.appState.pendingEmail != null;
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_awaitingCode) {
      final email = _emailController.text.trim();
      final password = _passwordController.text;
      if (email.isEmpty || !email.contains('@')) {
        setState(() => _errorText = 'Enter a valid email address.');
        return;
      }
      if (password.isEmpty) {
        setState(() => _errorText = 'Enter your current password.');
        return;
      }
      setState(() {
        _submitting = true;
        _errorText = null;
      });
      try {
        await widget.appState.requestEmailChange(
          email: email,
          currentPassword: password,
        );
        if (mounted) {
          setState(() {
            _submitting = false;
            _awaitingCode = true;
          });
        }
      } on ApiException catch (e) {
        if (mounted) {
          setState(() {
            _submitting = false;
            _errorText = e.message;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _submitting = false;
            _errorText = 'Unable to send verification code.';
          });
        }
      }
      return;
    }

    final code = _codeController.text.trim();
    if (code.length != 6) {
      setState(() => _errorText = 'Enter the 6-digit verification code.');
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      await widget.appState.verifyEmailChange(code);
      if (mounted) {
        Navigator.of(context).pop();
      }
      widget.onSuccess();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = 'Unable to verify code.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final pending = widget.appState.pendingEmail;

    return AlertDialog(
      title: Text(
        _awaitingCode ? 'Verify new email' : 'Change email address',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _awaitingCode
                  ? 'Enter the 6-digit verification code sent to ${pending ?? _emailController.text.trim()}.'
                  : 'Enter your new email address and current password. Your email will not change until verified.',
              style: AppTypography.bodyMedium(color: colors.secondaryText),
            ),
            const SizedBox(height: AppSpacing.md),
            if (!_awaitingCode) ...[
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'New email address',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Current password',
                ),
              ),
            ] else ...[
              TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: '6-digit verification code',
                  counterText: '',
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _submitting
                      ? null
                      : () {
                          setState(() {
                            _awaitingCode = false;
                            _errorText = null;
                          });
                        },
                  child: const Text('Use a different email'),
                ),
              ),
            ],
            if (_errorText != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _errorText!,
                style: AppTypography.labelMedium(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: Text(
            _submitting
                ? 'Please wait...'
                : (_awaitingCode ? 'Verify email' : 'Send code'),
          ),
        ),
      ],
    );
  }
}
