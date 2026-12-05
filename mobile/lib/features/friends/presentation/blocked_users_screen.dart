import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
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
import '../data/friend_models.dart';

/// Monochrome Blocked Users management screen.
class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final Set<int> _busyUserIds = {};
  String? _actionError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.appState.isAuthenticated) {
        widget.appState.loadBlockedUsers();
      }
    });
  }

  Future<void> _confirmAndUnblock(PublicUserSummary user) async {
    if (_busyUserIds.contains(user.id)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Unblock ${user.name}?'),
        content: const Text(
          'They will be able to find your profile and send a new friend request. Previous friendship will not be automatically restored.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Unblock'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _busyUserIds.add(user.id);
      _actionError = null;
    });

    try {
      await widget.appState.unblockUser(user.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${user.name} was unblocked.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _actionError = e.message);
    } finally {
      if (mounted) {
        setState(() => _busyUserIds.remove(user.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final appState = widget.appState;
        final blocked = appState.blockedUsers;

        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: 'Back',
              onPressed: () => context.pop(),
            ),
            title: const Text('Blocked Users'),
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh blocked users',
                onPressed: appState.isLoadingBlockedUsers
                    ? null
                    : appState.loadBlockedUsers,
              ),
            ],
          ),
          body: FtResponsiveContainer(
            maxWidth: 680,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_actionError != null) ...[
                  FtBanner(message: _actionError!),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (appState.isLoadingBlockedUsers && blocked.isEmpty)
                  const LoadingState(message: 'Loading blocked users...')
                else if (appState.blockedUsersError != null && blocked.isEmpty)
                  ErrorState(
                    message: appState.blockedUsersError!,
                    retryLabel: 'Try again',
                    onRetry: appState.loadBlockedUsers,
                  )
                else if (blocked.isEmpty)
                  const EmptyState(
                    icon: Icons.block_outlined,
                    title: 'No blocked users',
                    description:
                        'Accounts you block will appear here. You can unblock them at any time.',
                  )
                else
                  Column(
                    children: [
                      for (final user in blocked)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Builder(
                                builder: (context) {
                                  final cached =
                                      appState.cachedUserAvatarBytes(user.id);
                                  if (user.avatarUrl != null &&
                                      cached == null) {
                                    unawaited(
                                      appState.fetchUserAvatarBytes(user.id),
                                    );
                                  }
                                  return AppAvatar(
                                    name: user.name,
                                    size: 42,
                                    imageBytes: cached,
                                  );
                                },
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      user.name,
                                      style: AppTypography.labelLarge(
                                        color: colors.primaryText,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      user.preferredLanguage.label,
                                      style: AppTypography.bodyMedium(
                                        color: colors.secondaryText,
                                      ).copyWith(fontSize: 12.5),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              FtButton(
                                label: 'Unblock',
                                variant: FtButtonVariant.secondary,
                                fullWidth: false,
                                isLoading: _busyUserIds.contains(user.id),
                                onPressed: _busyUserIds.contains(user.id)
                                    ? null
                                    : () => _confirmAndUnblock(user),
                              ),
                            ],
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
