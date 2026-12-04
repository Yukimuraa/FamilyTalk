import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/app_state.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../conversations/data/conversation_models.dart';

/// Dedicated page displaying joined family groups and conversations.
class FamilyConversationsScreen extends StatefulWidget {
  const FamilyConversationsScreen({
    super.key,
    required this.appState,
  });

  final AppState appState;

  @override
  State<FamilyConversationsScreen> createState() =>
      _FamilyConversationsScreenState();
}

class _FamilyConversationsScreenState extends State<FamilyConversationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          widget.appState.isAuthenticated &&
          widget.appState.conversations.isEmpty &&
          !widget.appState.isLoadingConversations) {
        widget.appState.loadConversations();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final conversations = widget.appState.conversations;
        final isLoading = widget.appState.isLoadingConversations;
        final error = widget.appState.conversationsError;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Family conversations'),
            actions: [
              IconButton(
                tooltip: 'Join group',
                onPressed: () => context.push(AppRoutes.joinGroup),
                icon: const Icon(Icons.group_add_outlined, size: 20),
              ),
              IconButton(
                tooltip: 'Create group',
                onPressed: () => context.push(AppRoutes.createGroup),
                icon: const Icon(Icons.add_rounded, size: 22),
              ),
            ],
          ),
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: widget.appState.loadConversations,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.xl,
                ),
                children: [
                  Text(
                    'JOINED FAMILY GROUPS',
                    style: AppTypography.labelMedium(color: colors.secondaryText),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Open a conversation or inspect group details and invite codes.',
                    style: AppTypography.bodyMedium(color: colors.secondaryText),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (isLoading && conversations.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (error != null && conversations.isEmpty)
                    _StateCard(
                      icon: Icons.error_outline,
                      title: 'Could not load family groups',
                      subtitle: error,
                      actionLabel: 'Retry',
                      onAction: widget.appState.loadConversations,
                    )
                  else if (conversations.isEmpty)
                    _StateCard(
                      icon: Icons.forum_outlined,
                      title: 'No family conversations yet',
                      subtitle:
                          'Create a new family group or join one using an invite code.',
                      actionLabel: 'Create group',
                      onAction: () => context.push(AppRoutes.createGroup),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: colors.border),
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < conversations.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: colors.border,
                              ),
                            _ConversationGroupRow(
                              conversation: conversations[i],
                              onOpenChat: () => context.push(
                                '/conversations/${conversations[i].id}',
                                extra: conversations[i],
                              ),
                              onOpenGroupInfo: conversations[i].familyGroupId > 0
                                  ? () => context.push(
                                        '/groups/${conversations[i].familyGroupId}',
                                      )
                                  : null,
                            ),
                          ],
                        ],
                      ),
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

class _ConversationGroupRow extends StatelessWidget {
  const _ConversationGroupRow({
    required this.conversation,
    required this.onOpenChat,
    this.onOpenGroupInfo,
  });

  final ConversationSummary conversation;
  final VoidCallback onOpenChat;
  final VoidCallback? onOpenGroupInfo;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final title = conversation.familyGroupName.isNotEmpty
        ? conversation.familyGroupName
        : conversation.name;
    final count = conversation.membersCount;
    final subtitle = '$count ${count == 1 ? 'member' : 'members'}';

    return InkWell(
      onTap: onOpenChat,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 2,
        ),
        child: Row(
          children: [
            AppAvatar(name: title, size: 38),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMedium(color: colors.primaryText)
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTypography.labelMedium(color: colors.secondaryText),
                  ),
                ],
              ),
            ),
            if (onOpenGroupInfo != null)
              IconButton(
                tooltip: 'Group details',
                onPressed: onOpenGroupInfo,
                icon: Icon(
                  Icons.info_outline,
                  size: 18,
                  color: colors.secondaryText,
                ),
              ),
            Icon(
              Icons.chevron_right,
              size: 18,
              color: colors.secondaryText,
            ),
          ],
        ),
      ),
    );
  }
}

class _StateCard extends StatelessWidget {
  const _StateCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          Icon(icon, size: 28, color: colors.secondaryText),
          const SizedBox(height: AppSpacing.sm),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTypography.titleMedium(color: colors.primaryText),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: AppTypography.bodyMedium(color: colors.secondaryText),
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            onPressed: onAction,
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}
