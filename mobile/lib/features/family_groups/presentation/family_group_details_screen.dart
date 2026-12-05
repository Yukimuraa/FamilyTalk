import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../app/app_state.dart';
import '../../../core/services/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../core/widgets/ft_button.dart';
import '../../../core/widgets/ft_card.dart';
import '../../../core/widgets/ft_wordmark.dart';
import '../../../core/widgets/state_views.dart';
import '../data/family_group_models.dart';

/// Monochrome Family Group Details screen showing invitation code and members.
class FamilyGroupDetailsScreen extends StatefulWidget {
  const FamilyGroupDetailsScreen({
    super.key,
    required this.appState,
    required this.groupId,
  });

  final AppState appState;
  final int groupId;

  @override
  State<FamilyGroupDetailsScreen> createState() =>
      _FamilyGroupDetailsScreenState();
}

class _FamilyGroupDetailsScreenState extends State<FamilyGroupDetailsScreen> {
  FamilyGroup? _group;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final group = await widget.appState.fetchFamilyGroupDetails(widget.groupId);
      if (!mounted) return;
      setState(() {
        _group = group;
        _isLoading = false;
      });
      if (group.avatarUrl != null) {
        unawaited(widget.appState.fetchGroupAvatarBytes(group.id));
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Invitation code copied to clipboard.')),
    );
  }

  Future<void> _openEditGroupDialog(FamilyGroup group) async {
    final currentAvatarBytes =
        widget.appState.cachedGroupAvatarBytes(group.id);
    final updated = await showDialog<FamilyGroup>(
      context: context,
      builder: (dialogContext) => _EditGroupProfileDialog(
        appState: widget.appState,
        group: group,
        initialAvatarBytes: currentAvatarBytes,
      ),
    );

    if (updated != null && mounted) {
      setState(() => _group = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Group profile updated.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final group = _group;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back',
          onPressed: () => context.pop(),
        ),
        title: const Text('Family group'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh group details',
            onPressed: _isLoading ? null : _loadDetails,
          ),
        ],
      ),
      body: FtResponsiveContainer(
        child: _isLoading
            ? const LoadingState(message: 'Loading group details...')
            : _errorMessage != null
                ? ErrorState(
                    message: _errorMessage!,
                    retryLabel: 'Try again',
                    onRetry: _loadDetails,
                  )
                : group == null
                    ? const FtBanner(message: 'Family group not found.')
                    : AnimatedBuilder(
                        animation: widget.appState,
                        builder: (context, _) {
                          final groupAvatarBytes =
                              widget.appState.cachedGroupAvatarBytes(group.id);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  AppAvatar(
                                    name: group.name,
                                    size: 64,
                                    imageBytes: groupAvatarBytes,
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          group.name,
                                          style: AppTypography.headlineMedium(
                                            color: colors.primaryText,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${group.membersCount} ${group.membersCount == 1 ? 'member' : 'members'}',
                                          style: AppTypography.bodyMedium(
                                            color: colors.secondaryText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (group.canManageProfile) ...[
                                    const SizedBox(width: AppSpacing.sm),
                                    FtButton(
                                      label: 'Edit group',
                                      variant: FtButtonVariant.secondary,
                                      fullWidth: false,
                                      icon: Icons.edit_outlined,
                                      onPressed: () =>
                                          _openEditGroupDialog(group),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: AppSpacing.lg),
                          FtCard(
                            backgroundColor: colors.secondaryBackground,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Invitation code',
                                  style: AppTypography.labelMedium(
                                    color: colors.secondaryText,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Row(
                                  children: [
                                    Expanded(
                                      child: SelectableText(
                                        group.invitationCode,
                                        style: AppTypography.titleMedium(
                                          color: colors.primaryText,
                                        ).copyWith(letterSpacing: 1.4),
                                      ),
                                    ),
                                    FtButton(
                                      label: 'Copy',
                                      variant: FtButtonVariant.secondary,
                                      fullWidth: false,
                                      icon: Icons.copy_rounded,
                                      onPressed: () =>
                                          _copyCode(group.invitationCode),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          Text(
                            'Members',
                            style: AppTypography.titleMedium(
                              color: colors.primaryText,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          FtCard(
                            padding: EdgeInsets.zero,
                            child: Column(
                              children: [
                                for (var i = 0; i < group.members.length; i++) ...[
                                  if (i > 0) const Divider(),
                                  _MemberRow(member: group.members[i]),
                                ],
                              ],
                            ),
                          ),
                          if (group.conversationId != null) ...[
                            const SizedBox(height: AppSpacing.lg),
                            FtButton(
                              label: 'Open conversation',
                              onPressed: () => context.push(
                                '/conversations/${group.conversationId}',
                              ),
                            ),
                          ],
                        ],
                      );
                        },
                      ),
      ),
    );
  }
}

class _EditGroupProfileDialog extends StatefulWidget {
  const _EditGroupProfileDialog({
    required this.appState,
    required this.group,
    this.initialAvatarBytes,
  });

  final AppState appState;
  final FamilyGroup group;
  final Uint8List? initialAvatarBytes;

  @override
  State<_EditGroupProfileDialog> createState() =>
      _EditGroupProfileDialogState();
}

class _EditGroupProfileDialogState extends State<_EditGroupProfileDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  PickedImageData? _pendingImage;
  bool _removeAvatar = false;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.group.name);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_isSaving) return;
    setState(() => _error = null);
    try {
      final picked = await widget.appState.pickImage(
        ImageSource.gallery,
        maxBytes: AppState.maxAvatarBytes,
        sizeErrorMessage: 'Group photo must be 5 MB or smaller.',
        defaultBaseName: 'group-avatar',
      );
      if (!mounted || picked == null) return;
      setState(() {
        _pendingImage = picked;
        _removeAvatar = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _save() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final nextName = _nameController.text.trim();
    final nameChanged = nextName != widget.group.name;
    final hasImageChange = _pendingImage != null || _removeAvatar;

    if (!nameChanged && !hasImageChange) {
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      FamilyGroup latest = widget.group;
      if (nameChanged) {
        latest = await widget.appState.updateFamilyGroupProfile(
          groupId: widget.group.id,
          name: nextName,
        );
      }
      if (_pendingImage != null) {
        latest = await widget.appState.uploadFamilyGroupAvatar(
          groupId: widget.group.id,
          bytes: _pendingImage!.bytes,
          filename: _pendingImage!.filename,
          mimeType: _pendingImage!.mimeType,
        );
      } else if (_removeAvatar && widget.group.avatarUrl != null) {
        latest = await widget.appState.deleteFamilyGroupAvatar(
          groupId: widget.group.id,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(latest);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isSaving = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final previewBytes = _removeAvatar
        ? null
        : (_pendingImage?.bytes ?? widget.initialAvatarBytes);
    final hasPhoto = previewBytes != null;

    return AlertDialog(
      backgroundColor: colors.background,
      title: Text(
        'Edit group profile',
        style: AppTypography.titleMedium(color: colors.primaryText),
      ),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_error != null) ...[
                  FtBanner(message: _error!),
                  const SizedBox(height: AppSpacing.md),
                ],
                AppAvatar(
                  name: _nameController.text.trim().isEmpty
                      ? widget.group.name
                      : _nameController.text.trim(),
                  size: 76,
                  imageBytes: previewBytes,
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  alignment: WrapAlignment.center,
                  children: [
                    FtButton(
                      label: hasPhoto ? 'Change photo' : 'Upload photo',
                      variant: FtButtonVariant.secondary,
                      fullWidth: false,
                      icon: Icons.photo_library_outlined,
                      onPressed: _isSaving ? null : _pickPhoto,
                    ),
                    if (hasPhoto)
                      FtButton(
                        label: 'Remove',
                        variant: FtButtonVariant.secondary,
                        fullWidth: false,
                        onPressed: _isSaving
                            ? null
                            : () => setState(() {
                                  _pendingImage = null;
                                  _removeAvatar = true;
                                }),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _nameController,
                  enabled: !_isSaving,
                  maxLength: 100,
                  decoration: const InputDecoration(
                    labelText: 'Group name',
                    hintText: 'Enter family group name',
                  ),
                  validator: (value) {
                    final trimmed = (value ?? '').trim();
                    if (trimmed.length < 2) {
                      return 'Group name must be at least 2 characters.';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _save,
          child: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member});

  final FamilyMember member;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          AppAvatar(name: member.name, size: 38),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.name,
                  style: AppTypography.labelLarge(color: colors.primaryText),
                ),
                const SizedBox(height: 2),
                Text(
                  member.preferredLanguage.label,
                  style: AppTypography.bodyMedium(color: colors.secondaryText),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: member.isOwner
                  ? colors.primaryButton
                  : colors.secondaryBackground,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              border: Border.all(
                color: member.isOwner ? colors.primaryButton : colors.border,
              ),
            ),
            child: Text(
              member.isOwner ? 'Owner' : 'Member',
              style: AppTypography.labelMedium(
                color: member.isOwner
                    ? colors.primaryButtonText
                    : colors.secondaryText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
