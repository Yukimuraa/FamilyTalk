import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../app/app_state.dart';
import '../../../core/services/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/ft_button.dart';
import '../../../core/widgets/ft_card.dart';
import '../../../core/widgets/ft_wordmark.dart';
import '../data/family_group_models.dart';

/// Displays family group details, invitation code, and members with preferred languages.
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

  @override
  Widget build(BuildContext context) {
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
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
                child: Center(child: CircularProgressIndicator()),
              )
            : _errorMessage != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FtBanner(message: _errorMessage!),
                      const SizedBox(height: AppSpacing.md),
                      FtButton(
                        label: 'Try again',
                        variant: FtButtonVariant.secondary,
                        onPressed: _loadDetails,
                      ),
                    ],
                  )
                : group == null
                    ? const FtBanner(message: 'Family group not found.')
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(group.name, style: AppTypography.headlineMedium()),
                          const SizedBox(height: 4),
                          Text(
                            '${group.membersCount} ${group.membersCount == 1 ? 'member' : 'members'}',
                            style: AppTypography.bodyMedium(),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          FtCard(
                            backgroundColor: AppColors.surface,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Invitation code',
                                  style: AppTypography.labelMedium(),
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Row(
                                  children: [
                                    Expanded(
                                      child: SelectableText(
                                        group.invitationCode,
                                        style: AppTypography.titleMedium(
                                          color: AppColors.primaryAccentPressed,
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
                          Text('Members', style: AppTypography.titleMedium()),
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
                      ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member});

  final FamilyMember member;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.secondaryAccentSoft,
              borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
            ),
            alignment: Alignment.center,
            child: Text(
              member.name.isNotEmpty ? member.name[0].toUpperCase() : '?',
              style: AppTypography.labelLarge(),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(member.name, style: AppTypography.labelLarge()),
                const SizedBox(height: 2),
                Text(
                  member.preferredLanguage.label,
                  style: AppTypography.bodyMedium(),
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
                  ? AppColors.primaryAccentSoft
                  : AppColors.surface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              border: Border.all(
                color: member.isOwner
                    ? AppColors.primaryAccent.withValues(alpha: 0.3)
                    : AppColors.border,
              ),
            ),
            child: Text(
              member.isOwner ? 'Owner' : 'Member',
              style: AppTypography.labelMedium(
                color: member.isOwner
                    ? AppColors.primaryAccentPressed
                    : AppColors.secondaryText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
