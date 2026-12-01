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
import '../data/family_group_models.dart';

/// Monochrome screen to join a family group via invitation code.
class JoinFamilyGroupScreen extends StatefulWidget {
  const JoinFamilyGroupScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<JoinFamilyGroupScreen> createState() => _JoinFamilyGroupScreenState();
}

class _JoinFamilyGroupScreenState extends State<JoinFamilyGroupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();

  FamilyGroup? _joinedGroup;
  String? _errorMessage;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _errorMessage = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    try {
      final group = await widget.appState.joinFamilyGroup(
        invitationCode: _codeController.text,
      );
      if (!mounted) return;
      setState(() => _joinedGroup = group);
    } on ApiException catch (e) {
      if (!mounted) return;
      final detailed =
          e.fieldErrors.isNotEmpty ? e.fieldErrors.values.first : e.message;
      setState(() => _errorMessage = detailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final isBusy = widget.appState.isBusy;
        final joined = _joinedGroup;

        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: 'Back',
              onPressed: isBusy ? null : () => context.pop(),
            ),
          ),
          body: FtResponsiveContainer(
            child: joined != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FtBanner(
                        message: 'You joined ${joined.name}.',
                        isError: false,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        joined.name,
                        style: AppTypography.headlineMedium(
                          color: colors.primaryText,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        '${joined.membersCount} ${joined.membersCount == 1 ? 'member' : 'members'} in this family group.',
                        style: AppTypography.bodyLarge(
                          color: colors.secondaryText,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      if (joined.conversationId != null) ...[
                        FtButton(
                          label: 'Open conversation',
                          onPressed: () => context.go(
                            '/conversations/${joined.conversationId}',
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                      FtButton(
                        label: 'Back to messages',
                        variant: FtButtonVariant.secondary,
                        onPressed: () => context.go(AppRoutes.home),
                      ),
                    ],
                  )
                : Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Join a family group',
                          style: AppTypography.headlineMedium(
                            color: colors.primaryText,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Enter the invitation code shared by a family member.',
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
                          controller: _codeController,
                          label: 'Invitation code',
                          hintText: 'e.g., ABCD-EFGH',
                          textInputAction: TextInputAction.done,
                          enabled: !isBusy,
                          onFieldSubmitted: (_) => _submit(),
                          validator: (value) {
                            final trimmed = value?.trim() ?? '';
                            if (trimmed.isEmpty) {
                              return 'Please enter an invitation code.';
                            }
                            if (trimmed.length < 4) {
                              return 'Invitation code is too short.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        FtButton(
                          label: 'Join family group',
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
