import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/app_state.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/widgets/app_header.dart';
import '../../../core/widgets/ft_button.dart';
import '../../../core/widgets/ft_wordmark.dart';
import '../../../core/widgets/state_views.dart';
import '../data/conversation_models.dart';

/// Monochrome Conversations ("Messages") screen with search and family group actions.
class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen>
    with WidgetsBindingObserver {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isAppActive = true;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.appState.isAuthenticated) {
        widget.appState.loadConversations();
        _syncPollingState();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (_isAppActive == active) return;
    _isAppActive = active;
    if (active) {
      _syncPollingState();
      if (state == AppLifecycleState.resumed &&
          widget.appState.isAuthenticated &&
          (ModalRoute.of(context)?.isCurrent ?? true)) {
        unawaited(widget.appState.refreshConversationsSilently());
      }
    } else {
      _stopPolling();
    }
  }

  void _syncPollingState() {
    if (!mounted || !_isAppActive || !widget.appState.isAuthenticated) {
      _stopPolling();
      return;
    }
    if (_pollTimer != null && _pollTimer!.isActive) {
      return;
    }
    _pollTimer = Timer.periodic(AppState.homePollInterval, (_) {
      if (!mounted || !_isAppActive || !widget.appState.isAuthenticated) {
        _stopPolling();
        return;
      }
      final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
      if (!isCurrentRoute) return;
      unawaited(widget.appState.refreshConversationsSilently());
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  @override
  void dispose() {
    _stopPolling();
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final appState = widget.appState;
        final allConversations = appState.conversations;
        final query = _searchQuery.trim().toLowerCase();
        final filtered = query.isEmpty
            ? allConversations
            : allConversations.where((c) {
                final nameMatch = c.name.toLowerCase().contains(query);
                final msgMatch =
                    c.latestMessage?.body.toLowerCase().contains(query) ??
                        false;
                return nameMatch || msgMatch;
              }).toList();

        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: const FtWordmark(compact: true),
            actions: [
              if (appState.isAuthenticated) ...[
                IconButton(
                  icon: const Icon(Icons.people_outline_rounded),
                  tooltip: 'Friends',
                  onPressed: () => context.push(AppRoutes.friends),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: 'Refresh conversations',
                  onPressed: appState.isLoadingConversations
                      ? null
                      : () => appState.loadConversations(),
                ),
              ],
            ],
          ),
          body: FtResponsiveContainer(
            maxWidth: 680,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppHeader(
                  title: 'Messages',
                  subtitle: 'Hello, ${appState.userName}',
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val),
                  style: AppTypography.bodyLarge(color: colors.primaryText),
                  decoration: InputDecoration(
                    hintText: 'Search conversations',
                    hintStyle:
                        AppTypography.bodyLarge(color: colors.secondaryText),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: colors.secondaryText,
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: colors.secondaryText,
                            ),
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: colors.secondaryBackground,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide(color: colors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide(color: colors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide(color: colors.primaryText),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    SizedBox(
                      width: 190,
                      child: FtButton(
                        label: 'Create group',
                        icon: Icons.add_rounded,
                        onPressed: appState.isAuthenticated
                            ? () => context.push(AppRoutes.createGroup)
                            : null,
                      ),
                    ),
                    SizedBox(
                      width: 190,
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
                if (appState.conversationsError != null)
                  ErrorState(
                    message: appState.conversationsError!,
                    retryLabel: appState.sessionExpired
                        ? 'Sign in again'
                        : 'Try again',
                    onRetry: () {
                      if (appState.sessionExpired) {
                        appState.clearSessionExpiredFlag();
                        context.go(AppRoutes.login);
                      } else {
                        appState.loadConversations();
                      }
                    },
                  )
                else if (appState.isLoadingConversations &&
                    allConversations.isEmpty)
                  const LoadingState(message: 'Loading conversations...')
                else if (allConversations.isEmpty)
                  const EmptyState(
                    icon: Icons.chat_bubble_outline_rounded,
                    title: 'No conversations yet',
                    description:
                        'Create a private family group or join one using an invitation code to start messaging.',
                  )
                else if (filtered.isEmpty)
                  const EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No matching conversations',
                    description: 'Try a different search term.',
                  )
                else
                  Column(
                    children: [
                      for (var i = 0; i < filtered.length; i++)
                        Builder(
                          builder: (context) {
                            final conv = filtered[i];
                            if (conv.familyGroupAvatarUrl != null &&
                                widget.appState.cachedGroupAvatarBytes(
                                        conv.familyGroupId) ==
                                    null) {
                              unawaited(widget.appState
                                  .fetchGroupAvatarBytes(conv.familyGroupId));
                            }
                            return _ConversationRow(
                              conversation: conv,
                              displayName: widget.appState
                                      .groupNameOverride(conv.familyGroupId) ??
                                  conv.name,
                              avatarBytes: widget.appState
                                  .cachedGroupAvatarBytes(conv.familyGroupId),
                              onTap: () => context.push(
                                '/conversations/${conv.id}',
                                extra: conv,
                              ),
                              onOpenDetails: () => context.push(
                                '/groups/${conv.familyGroupId}',
                              ),
                            );
                          },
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

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({
    required this.conversation,
    required this.displayName,
    this.avatarBytes,
    required this.onTap,
    required this.onOpenDetails,
  });

  final ConversationSummary conversation;
  final String displayName;
  final Uint8List? avatarBytes;
  final VoidCallback onTap;
  final VoidCallback onOpenDetails;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final latest = conversation.latestMessage;
    final isTyping = conversation.typingUsers.isNotEmpty;
    final previewText = isTyping
        ? TypingParticipant.formatSummary(conversation.typingUsers)
        : latest == null
            ? 'No messages yet. Tap to say hello.'
            : latest.isUnsent
                ? '${latest.sender.name}: This message was unsent.'
                : latest.isVoice
                    ? '${latest.sender.name}: Voice message · ${DateFormatters.formatDuration(latest.audio?.durationMs ?? 0)}'
                    : latest.isImage
                        ? '${latest.sender.name}: Sent a photo'
                        : '${latest.sender.name}: ${latest.body}';
    final timestamp = DateFormatters.formatConversationTime(
      latest?.createdAt ?? conversation.lastMessageAt ?? conversation.createdAt,
    );

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: 13,
        ),
        child: Row(
          children: [
            _HomeGroupAvatar(
              name: displayName,
              imageBytes: avatarBytes,
              size: 48,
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
                          displayName,
                          style: AppTypography.titleMedium(
                            color: colors.primaryText,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        timestamp,
                        style: AppTypography.labelMedium(
                          color: conversation.unreadCount > 0
                              ? colors.chatAccent
                              : colors.secondaryText,
                        ).copyWith(
                          fontWeight: conversation.unreadCount > 0
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      if (conversation.unreadCount > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.chatAccent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            conversation.unreadCount > 99
                                ? '99+'
                                : '${conversation.unreadCount}',
                            style: AppTypography.labelMedium(
                              color: colors.chatAccentText,
                            ).copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    previewText,
                    style: AppTypography.bodyMedium(color: colors.secondaryText),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        '${conversation.membersCount} ${conversation.membersCount == 1 ? 'member' : 'members'}',
                        style: AppTypography.labelMedium(
                          color: colors.secondaryText,
                        ).copyWith(fontSize: 11.5),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: onOpenDetails,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusSm),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Text(
                            'Group info',
                            style: AppTypography.labelMedium(
                              color: colors.primaryText,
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

/// Borderless Messenger-style group avatar used exclusively on the Home conversation list.
class _HomeGroupAvatar extends StatelessWidget {
  const _HomeGroupAvatar({
    required this.name,
    this.imageBytes,
    this.size = 48,
  });

  final String name;
  final Uint8List? imageBytes;
  final double size;

  String get _initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.secondaryBackground,
        shape: BoxShape.circle,
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: imageBytes != null
          ? Image.memory(
              imageBytes!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Text(
                _initials,
                style: AppTypography.labelLarge(color: colors.primaryText)
                    .copyWith(fontSize: size * 0.36),
              ),
            )
          : Text(
              _initials,
              style: AppTypography.labelLarge(color: colors.primaryText)
                  .copyWith(fontSize: size * 0.36),
            ),
    );
  }
}
