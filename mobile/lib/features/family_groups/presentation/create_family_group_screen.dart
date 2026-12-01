import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../data/family_group_models.dart';

/// Monochrome screen to create a new private family group.
class CreateFamilyGroupScreen extends StatefulWidget {
  const CreateFamilyGroupScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<CreateFamilyGroupScreen> createState() =>
      _CreateFamilyGroupScreenState();
}

class _CreateFamilyGroupScreenState extends State<CreateFamilyGroupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  FamilyGroup? _createdGroup;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _errorMessage = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    try {
      final group = await widget.appState.createFamilyGroup(
        name: _nameController.text,
      );
      if (!mounted) return;
      setState(() => _createdGroup = group);
    } on ApiException catch (e) {
      if (!mounted) return;
      final detailed =
          e.fieldErrors.isNotEmpty ? e.fieldErrors.values.first : e.message;
      setState(() => _errorMessage = detailed);
    }
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Invitation code copied to clipboard.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final isBusy = widget.appState.isBusy;
        final created = _createdGroup;

        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: 'Back',
              onPressed: isBusy ? null : () => context.pop(),
            ),
          ),
          body: FtResponsiveContainer(
            child: created != null
                ? _CreatedGroupView(
                    group: created,
                    onCopyCode: () => _copyCode(created.invitationCode),
                    onOpenChat: created.conversationId != null
                        ? () => context.go(
                              '/conversations/${created.conversationId}',
                            )
                        : null,
                    onDone: () => context.go(AppRoutes.home),
                  )
                : Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Create a family group',
                          style: AppTypography.headlineMedium(
                            color: colors.primaryText,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Start a private space for your family. You will receive an invitation code to share with loved ones.',
                          style: AppTypography.bodyLarge(
                            color: colors.secondaryText,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        if (_errorMessage != null) ...[
                          FtBanner(message: _errorMessage!),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        FtTextField(
                          controller: _nameController,
                          label: 'Family group name',
                          hintText: 'e.g., Santos Family',
                          textInputAction: TextInputAction.done,
                          enabled: !isBusy,
                          onFieldSubmitted: (_) => _submit(),
                          validator: (value) {
                            final trimmed = value?.trim() ?? '';
                            if (trimmed.isEmpty) {
                              return 'Please enter a family group name.';
                            }
                            if (trimmed.length < 2) {
                              return 'Group name must be at least 2 characters.';
                            }
                            if (trimmed.length > 100) {
                              return 'Group name must be 100 characters or fewer.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        FtButton(
                          label: 'Create family group',
                          isLoading: isBusy,
                          onPressed: _submit,
                        ),
                      ],
                    ),
                  ),
          ),
        );
      },
    );
  }
}

class _CreatedGroupView extends StatelessWidget {
  const _CreatedGroupView({
    required this.group,
    required this.onCopyCode,
    required this.onDone,
    this.onOpenChat,
  });

  final FamilyGroup group;
  final VoidCallback onCopyCode;
  final VoidCallback? onOpenChat;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FtBanner(
          message:
              'Family group created. Share this code with family members you want to invite.',
          isError: false,
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          group.name,
          style: AppTypography.headlineMedium(color: colors.primaryText),
        ),
        const SizedBox(height: AppSpacing.md),
        FtCard(
          backgroundColor: colors.secondaryBackground,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Invitation code',
                style: AppTypography.labelMedium(color: colors.secondaryText),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      group.invitationCode,
                      style: AppTypography.headlineMedium(
                        color: colors.primaryText,
                      ).copyWith(letterSpacing: 1.5),
                    ),
                  ),
                  FtButton(
                    label: 'Copy',
                    variant: FtButtonVariant.secondary,
                    fullWidth: false,
                    icon: Icons.copy_rounded,
                    onPressed: onCopyCode,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        if (onOpenChat != null) ...[
          FtButton(
            label: 'Open conversation',
            onPressed: onOpenChat,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        FtButton(
          label: 'Back to messages',
          variant: FtButtonVariant.secondary,
          onPressed: onDone,
        ),
      ],
    );
  }
}
