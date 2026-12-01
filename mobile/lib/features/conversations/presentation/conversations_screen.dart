import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/app_state.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/widgets/ft_button.dart';
import '../../../core/widgets/ft_card.dart';
import '../../../core/widgets/ft_wordmark.dart';
import '../data/conversation_models.dart';

/// Main Conversations ("Messages") screen for Phase 2.
class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.appState.isAuthenticated) {
        widget.appState.loadConversations();
      }
    });
  }

  Future<void> _signOut() async {
    await widget.appState.signOut();
    if (!mounted) return;
    context.go(AppRoutes.welcome);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final appState = widget.appState;
        final conversations = appState.conversations;

        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: const FtWordmark(compact: true),
            actions: [
              if (appState.isAuthenticated)
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: 'Refresh conversations',
                  onPressed: appState.isLoadingConversations
                      ? null
                      : () => appState.loadConversations(),
                ),
              TextButton(
                onPressed: appState.isBusy ? null : _signOut,
                child: Text(
                  'Sign out',
                  style: AppTypography.labelMedium(color: AppColors.secondaryText),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
          ),
          body: FtResponsiveContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Messages', style: AppTypography.headlineMedium()),
                          const SizedBox(height: 4),
                          Text(
                            'Hello, ${appState.userName}',
                            style: AppTypography.bodyMedium(),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: () => context.push(AppRoutes.language),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.language_rounded,
                              size: 16,
                              color: AppColors.primaryAccent,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              appState.selectedLanguage.label,
                              style: AppTypography.labelMedium(
                                color: AppColors.primaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    SizedBox(
                      width: 200,
                      child: FtButton(
                        label: 'Create group',
                        icon: Icons.group_add_outlined,
                        onPressed: appState.isAuthenticated
                            ? () => context.push(AppRoutes.createGroup)
                            : null,
                      ),
                    ),
                    SizedBox(
                      width: 200,
                      child: FtButton(
                        label: 'Join with code',
                        variant: FtButtonVariant.secondary,
                        icon: Icons.vpn_key_outlined,
                        onPressed: appState.isAuthenticated
                            ? () => context.push(AppRoutes.joinGroup)
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                if (appState.conversationsError != null) ...[
                  FtBanner(message: appState.conversationsError!),
                  const SizedBox(height: AppSpacing.sm),
                  FtButton(
                    label: appState.sessionExpired
                        ? 'Sign in again'
                        : 'Try again',
                    variant: FtButtonVariant.secondary,
                    onPressed: () {
                      if (appState.sessionExpired) {
                        appState.clearSessionExpiredFlag();
                        context.go(AppRoutes.login);
                      } else {
                        appState.loadConversations();
                      }
                    },
                  ),
                ] else if (appState.isLoadingConversations &&
                    conversations.isEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ] else if (conversations.isEmpty) ...[
                  FtCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.xl,
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: AppColors.secondaryAccentSoft,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusMd),
                            border: Border.all(
                              color: AppColors.secondaryAccent
                                  .withValues(alpha: 0.4),
                            ),
                          ),
                          child: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            color: AppColors.primaryText,
                            size: 24,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'No conversations yet',
                          style: AppTypography.titleMedium(),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Create a private family group or join one using an invitation code to start messaging.',
                          style: AppTypography.bodyMedium(),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  for (final conversation in conversations) ...[
                    _ConversationTile(
                      conversation: conversation,
                      onTap: () => context.push(
                        '/conversations/${conversation.id}',
                        extra: conversation,
                      ),
                      onOpenDetails: () => context.push(
                        '/groups/${conversation.familyGroupId}',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.onTap,
    required this.onOpenDetails,
  });

  final ConversationSummary conversation;
  final VoidCallback onTap;
  final VoidCallback onOpenDetails;

  @override
  Widget build(BuildContext context) {
    final latest = conversation.latestMessage;
    final previewText = latest != null
        ? '${latest.sender.name}: ${latest.body}'
        : 'No messages yet. Tap to say hello.';
    final timestamp = DateFormatters.formatConversationTime(
      latest?.createdAt ?? conversation.lastMessageAt ?? conversation.createdAt,
    );

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      child: FtCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primaryAccentSoft,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(
                  color: AppColors.primaryAccent.withValues(alpha: 0.25),
                ),
              ),
              child: const Icon(
                Icons.forum_outlined,
                color: AppColors.primaryAccent,
                size: 20,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          conversation.name,
                          style: AppTypography.titleMedium(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        timestamp,
                        style: AppTypography.labelMedium(
                          color: AppColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    previewText,
                    style: AppTypography.bodyMedium(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        '${conversation.membersCount} ${conversation.membersCount == 1 ? 'member' : 'members'}',
                        style: AppTypography.labelMedium(
                          color: AppColors.mutedText,
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: onOpenDetails,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Text(
                            'Group info',
                            style: AppTypography.labelMedium(
                              color: AppColors.primaryAccent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
