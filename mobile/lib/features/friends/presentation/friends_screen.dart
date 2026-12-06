import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/app_state.dart';
import '../../../core/routing/app_router.dart';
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

/// Monochrome Friends screen for searching users and managing friend requests.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen>
    with WidgetsBindingObserver {
  final _searchController = TextEditingController();
  Timer? _debounce;
  Timer? _presenceTimer;
  bool _isAppActive = true;

  String _activeQuery = '';
  bool _isSearching = false;
  String? _searchError;
  List<PublicUserSummary> _searchResults = const [];

  final Set<int> _busyUserIds = {};
  final Set<int> _busyRequestIds = {};
  String? _actionError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.appState.isAuthenticated) {
        widget.appState.loadFriendRequests();
        widget.appState.refreshFriendsPresence();
        _syncPresencePolling();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (_isAppActive == active) return;
    _isAppActive = active;
    if (active) {
      if (widget.appState.isAuthenticated) {
        unawaited(widget.appState.refreshFriendsPresence());
      }
      _syncPresencePolling();
    } else {
      _stopPresencePolling();
    }
  }

  void _syncPresencePolling() {
    if (!mounted || !_isAppActive || !widget.appState.isAuthenticated) {
      _stopPresencePolling();
      return;
    }
    if (_presenceTimer != null && _presenceTimer!.isActive) return;
    _presenceTimer = Timer.periodic(AppState.presenceRefreshInterval, (_) {
      if (!mounted || !_isAppActive || !widget.appState.isAuthenticated) {
        _stopPresencePolling();
        return;
      }
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      unawaited(widget.appState.refreshFriendsPresence());
    });
  }

  void _stopPresencePolling() {
    _presenceTimer?.cancel();
    _presenceTimer = null;
  }

  @override
  void dispose() {
    _stopPresencePolling();
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String raw) {
    final trimmed = raw.trim();
    _debounce?.cancel();

    if (trimmed.isEmpty) {
      setState(() {
        _activeQuery = '';
        _isSearching = false;
        _searchError = null;
        _searchResults = const [];
      });
      return;
    }

    if (trimmed.length < 2) {
      setState(() {
        _activeQuery = trimmed;
        _isSearching = false;
        _searchError = null;
        _searchResults = const [];
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 350), () {
      _runSearch(trimmed);
    });
  }

  Future<void> _runSearch(String query) async {
    if (!mounted || !widget.appState.isAuthenticated) return;
    setState(() {
      _activeQuery = query;
      _isSearching = true;
      _searchError = null;
    });

    try {
      final results = await widget.appState.searchUsers(query);
      if (!mounted || _searchController.text.trim() != query) return;
      setState(() {
        _searchResults = results;
        _isSearching = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _searchError = e.message;
        _isSearching = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searchError = 'Unable to search users right now.';
        _isSearching = false;
      });
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      widget.appState.loadFriendRequests(),
      widget.appState.refreshFriendsPresence(),
    ]);
    final q = _searchController.text.trim();
    if (q.length >= 2) {
      await _runSearch(q);
    }
  }

  Future<void> _sendRequest(PublicUserSummary user) async {
    if (_busyUserIds.contains(user.id)) return;
    setState(() {
      _busyUserIds.add(user.id);
      _actionError = null;
    });

    try {
      final created = await widget.appState.sendFriendRequest(user.id);
      if (!mounted) return;
      setState(() {
        _searchResults = _searchResults
            .map((item) => item.id == user.id
                ? item.copyWith(
                    relationshipStatus: FriendRelationshipStatus.requestSent,
                    friendRequestId: created.id,
                  )
                : item)
            .toList();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _actionError = e.message);
    } finally {
      if (mounted) {
        setState(() => _busyUserIds.remove(user.id));
      }
    }
  }

  Future<void> _handleRequestAction(
    int requestId,
    Future<void> Function(int id) action,
    FriendRelationshipStatus nextSearchStatus,
  ) async {
    if (_busyRequestIds.contains(requestId)) return;
    setState(() {
      _busyRequestIds.add(requestId);
      _actionError = null;
    });

    try {
      await action(requestId);
      if (!mounted) return;
      setState(() {
        _searchResults = _searchResults
            .map((item) => item.friendRequestId == requestId
                ? item.copyWith(relationshipStatus: nextSearchStatus)
                : item)
            .toList();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _actionError = e.message);
    } finally {
      if (mounted) {
        setState(() => _busyRequestIds.remove(requestId));
      }
    }
  }

  Future<void> _confirmAndRemoveFriend(PublicUserSummary friend) async {
    if (_busyUserIds.contains(friend.id)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${friend.name}?'),
        content: const Text(
          'You will no longer be friends, but your existing messages and shared family groups will remain intact.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _busyUserIds.add(friend.id);
      _actionError = null;
    });

    try {
      await widget.appState.removeFriend(friend.id);
      if (!mounted) return;
      setState(() {
        _searchResults = _searchResults
            .map((item) => item.id == friend.id
                ? item.copyWith(relationshipStatus: FriendRelationshipStatus.none)
                : item)
            .toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${friend.name} was removed from Friends.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _actionError = e.message);
    } finally {
      if (mounted) {
        setState(() => _busyUserIds.remove(friend.id));
      }
    }
  }

  Future<void> _confirmAndBlockUser(PublicUserSummary user) async {
    if (_busyUserIds.contains(user.id)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Block ${user.name}?'),
        content: const Text(
          'Blocking will remove your friendship, cancel any pending friend requests, and prevent new direct messages between you.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Block'),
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
      await widget.appState.blockUser(user.id);
      if (!mounted) return;
      setState(() {
        _searchResults =
            _searchResults.where((item) => item.id != user.id).toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${user.name} was blocked.')),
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
        final incoming = appState.incomingFriendRequests;
        final sent = appState.sentFriendRequests;
        final friends = appState.friends;

        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: 'Back',
              onPressed: () => context.pop(),
            ),
            title: const Text('Friends'),
            actions: [
              IconButton(
                icon: const Icon(Icons.block_outlined),
                tooltip: 'Blocked Users',
                onPressed: () => context.push(AppRoutes.blockedUsers),
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh friends',
                onPressed: appState.isLoadingFriendRequests ? null : _refreshAll,
              ),
            ],
          ),
          body: FtResponsiveContainer(
            maxWidth: 680,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  style: AppTypography.bodyLarge(color: colors.primaryText),
                  decoration: InputDecoration(
                    hintText: 'Search by name or email',
                    hintStyle:
                        AppTypography.bodyLarge(color: colors.secondaryText),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: colors.secondaryText,
                    ),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: colors.secondaryText,
                            ),
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              _onSearchChanged('');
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
                if (_actionError != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  FtBanner(message: _actionError!),
                ],
                if (_activeQuery.length >= 2) ...[
                  const SizedBox(height: AppSpacing.lg),
                  _SectionHeader(
                    title: 'Search Results',
                    count: _searchResults.length,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (_isSearching)
                    const LoadingState(message: 'Searching users...')
                  else if (_searchError != null)
                    ErrorState(
                      message: _searchError!,
                      retryLabel: 'Try again',
                      onRetry: () => _runSearch(_activeQuery),
                    )
                  else if (_searchResults.isEmpty)
                    const EmptyState(
                      icon: Icons.person_search_outlined,
                      title: 'No users found',
                      description:
                          'Try searching by full display name or exact email address.',
                    )
                  else
                    Column(
                      children: [
                        for (final user in _searchResults)
                          _SearchResultRow(
                            appState: appState,
                            user: user,
                            isBusy: _busyUserIds.contains(user.id) ||
                                (user.friendRequestId != null &&
                                    _busyRequestIds
                                        .contains(user.friendRequestId)),
                            onAddFriend: () => _sendRequest(user),
                            onAccept: user.friendRequestId != null
                                ? () => _handleRequestAction(
                                      user.friendRequestId!,
                                      appState.acceptFriendRequest,
                                      FriendRelationshipStatus.friends,
                                    )
                                : null,
                          ),
                      ],
                    ),
                ],
                const SizedBox(height: AppSpacing.lg),
                if (appState.isLoadingFriendRequests &&
                    incoming.isEmpty &&
                    sent.isEmpty &&
                    friends.isEmpty)
                  const LoadingState(message: 'Loading friend requests...')
                else if (appState.friendRequestsError != null &&
                    incoming.isEmpty &&
                    sent.isEmpty)
                  ErrorState(
                    message: appState.friendRequestsError!,
                    retryLabel: 'Try again',
                    onRetry: appState.loadFriendRequests,
                  )
                else ...[
                  _SectionHeader(
                    title: 'Incoming Requests',
                    count: incoming.length,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (incoming.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'No incoming friend requests.',
                        style: AppTypography.bodyMedium(
                          color: colors.secondaryText,
                        ),
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (final req in incoming)
                          _IncomingRequestRow(
                            appState: appState,
                            request: req,
                            isBusy: _busyRequestIds.contains(req.id),
                            onAccept: () => _handleRequestAction(
                              req.id,
                              appState.acceptFriendRequest,
                              FriendRelationshipStatus.friends,
                            ),
                            onDecline: () => _handleRequestAction(
                              req.id,
                              appState.declineFriendRequest,
                              FriendRelationshipStatus.none,
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: AppSpacing.lg),
                  _SectionHeader(
                    title: 'Sent Requests',
                    count: sent.length,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (sent.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'No sent friend requests.',
                        style: AppTypography.bodyMedium(
                          color: colors.secondaryText,
                        ),
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (final req in sent)
                          _SentRequestRow(
                            appState: appState,
                            request: req,
                            isBusy: _busyRequestIds.contains(req.id),
                            onCancel: () => _handleRequestAction(
                              req.id,
                              appState.cancelFriendRequest,
                              FriendRelationshipStatus.none,
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: AppSpacing.lg),
                  _SectionHeader(
                    title: 'Friends',
                    count: friends.length,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (friends.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'No friends yet. Search by name or email to connect.',
                        style: AppTypography.bodyMedium(
                          color: colors.secondaryText,
                        ),
                      ),
                    )
                  else
                    for (final friend in friends)
                      _FriendRow(
                        appState: appState,
                        friend: friend,
                        isBusy: _busyUserIds.contains(friend.id),
                        onRemoveFriend: () => _confirmAndRemoveFriend(friend),
                        onBlockUser: () => _confirmAndBlockUser(friend),
                      ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    return Row(
      children: [
        Text(
          title,
          style: AppTypography.titleMedium(color: colors.primaryText),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: colors.secondaryBackground,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.border),
          ),
          child: Text(
            '$count',
            style: AppTypography.labelMedium(color: colors.secondaryText),
          ),
        ),
      ],
    );
  }
}

class _UserAvatarLoader extends StatelessWidget {
  const _UserAvatarLoader({
    required this.appState,
    required this.user,
    this.showActiveDot = false,
  });

  final AppState appState;
  final PublicUserSummary user;
  final bool showActiveDot;

  @override
  Widget build(BuildContext context) {
    final cached = appState.cachedUserAvatarBytes(user.id);
    if (user.avatarUrl != null && cached == null) {
      unawaited(appState.fetchUserAvatarBytes(user.id));
    }
    return AppAvatar(
      name: user.name,
      size: 42,
      imageBytes: cached,
      showActiveDot: showActiveDot,
    );
  }
}

class _SearchResultRow extends StatelessWidget {
  const _SearchResultRow({
    required this.appState,
    required this.user,
    required this.isBusy,
    required this.onAddFriend,
    this.onAccept,
  });

  final AppState appState;
  final PublicUserSummary user;
  final bool isBusy;
  final VoidCallback onAddFriend;
  final VoidCallback? onAccept;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _UserAvatarLoader(appState: appState, user: user),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  style: AppTypography.labelLarge(color: colors.primaryText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  user.preferredLanguage.label,
                  style: AppTypography.bodyMedium(color: colors.secondaryText)
                      .copyWith(fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          switch (user.relationshipStatus) {
            FriendRelationshipStatus.none => FtButton(
                label: 'Add Friend',
                fullWidth: false,
                isLoading: isBusy,
                onPressed: isBusy ? null : onAddFriend,
              ),
            FriendRelationshipStatus.requestSent => _StatusBadge(
                label: 'Pending',
                colors: colors,
              ),
            FriendRelationshipStatus.friends => _StatusBadge(
                label: 'Friends',
                colors: colors,
              ),
            FriendRelationshipStatus.incomingRequest => FtButton(
                label: 'Accept',
                fullWidth: false,
                isLoading: isBusy,
                onPressed: isBusy ? null : onAccept,
              ),
          },
        ],
      ),
    );
  }
}

class _IncomingRequestRow extends StatelessWidget {
  const _IncomingRequestRow({
    required this.appState,
    required this.request,
    required this.isBusy,
    required this.onAccept,
    required this.onDecline,
  });

  final AppState appState;
  final FriendRequestItem request;
  final bool isBusy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final sender = request.sender;
    if (sender == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _UserAvatarLoader(appState: appState, user: sender),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sender.name,
                  style: AppTypography.labelLarge(color: colors.primaryText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  sender.preferredLanguage.label,
                  style: AppTypography.bodyMedium(color: colors.secondaryText)
                      .copyWith(fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          FtButton(
            label: 'Accept',
            fullWidth: false,
            isLoading: isBusy,
            onPressed: isBusy ? null : onAccept,
          ),
          const SizedBox(width: AppSpacing.xs),
          FtButton(
            label: 'Decline',
            variant: FtButtonVariant.secondary,
            fullWidth: false,
            onPressed: isBusy ? null : onDecline,
          ),
        ],
      ),
    );
  }
}

class _SentRequestRow extends StatelessWidget {
  const _SentRequestRow({
    required this.appState,
    required this.request,
    required this.isBusy,
    required this.onCancel,
  });

  final AppState appState;
  final FriendRequestItem request;
  final bool isBusy;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final receiver = request.receiver;
    if (receiver == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _UserAvatarLoader(appState: appState, user: receiver),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  receiver.name,
                  style: AppTypography.labelLarge(color: colors.primaryText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'Pending',
                  style: AppTypography.bodyMedium(color: colors.secondaryText)
                      .copyWith(fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          FtButton(
            label: 'Cancel',
            variant: FtButtonVariant.secondary,
            fullWidth: false,
            isLoading: isBusy,
            onPressed: isBusy ? null : onCancel,
          ),
        ],
      ),
    );
  }
}

enum _FriendMenuAction { remove, block }

class _FriendRow extends StatelessWidget {
  const _FriendRow({
    required this.appState,
    required this.friend,
    required this.isBusy,
    required this.onRemoveFriend,
    required this.onBlockUser,
  });

  final AppState appState;
  final PublicUserSummary friend;
  final bool isBusy;
  final VoidCallback onRemoveFriend;
  final VoidCallback onBlockUser;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final isActive = appState.isFriendActive(friend.id);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _UserAvatarLoader(
            appState: appState,
            user: friend,
            showActiveDot: isActive,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  friend.name,
                  style: AppTypography.labelLarge(color: colors.primaryText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Row(
                  children: [
                    if (isActive) ...[
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: AppState.activePresenceColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      isActive ? 'Active now' : 'Offline',
                      style: AppTypography.bodyMedium(
                        color: colors.secondaryText,
                      ).copyWith(fontSize: 12.5),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (isBusy)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            PopupMenuButton<_FriendMenuAction>(
              tooltip: 'Friend options',
              icon: Icon(
                Icons.more_horiz_rounded,
                color: colors.secondaryText,
              ),
              onSelected: (action) {
                switch (action) {
                  case _FriendMenuAction.remove:
                    onRemoveFriend();
                  case _FriendMenuAction.block:
                    onBlockUser();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: _FriendMenuAction.remove,
                  child: Text('Remove Friend'),
                ),
                PopupMenuItem(
                  value: _FriendMenuAction.block,
                  child: Text('Block User'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.colors});

  final String label;
  final FamilyTalkColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.secondaryBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Text(
        label,
        style: AppTypography.labelMedium(color: colors.secondaryText),
      ),
    );
  }
}
