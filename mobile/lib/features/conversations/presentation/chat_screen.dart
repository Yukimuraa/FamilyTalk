import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/app_state.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/services/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/widgets/ft_button.dart';
import '../../../core/widgets/ft_card.dart';
import '../data/conversation_models.dart';

/// Real-API text messaging screen for a family conversation.
class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.appState,
    required this.conversationId,
    this.initialSummary,
  });

  final AppState appState;
  final int conversationId;
  final ConversationSummary? initialSummary;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  String _conversationName = 'Conversation';
  int? _familyGroupId;
  List<ChatMessage> _messages = const [];
  int _currentPage = 1;
  bool _hasMore = false;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isSending = false;
  String? _loadError;
  String? _sendError;

  @override
  void initState() {
    super.initState();
    if (widget.initialSummary != null) {
      _conversationName = widget.initialSummary!.name;
      _familyGroupId = widget.initialSummary!.familyGroupId;
    }
    _loadMessages();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final page = await widget.appState.fetchMessages(
        conversationId: widget.conversationId,
        page: 1,
      );
      if (!mounted) return;
      setState(() {
        _conversationName = page.conversationName;
        _familyGroupId = page.familyGroupId;
        _messages = page.messages;
        _currentPage = page.currentPage;
        _hasMore = page.hasMore;
        _isLoading = false;
      });
      _scrollToBottom();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadOlderMessages() async {
    if (_isLoadingMore || !_hasMore) return;

    setState(() {
      _isLoadingMore = true;
      _loadError = null;
    });

    try {
      final nextPage = await widget.appState.fetchMessages(
        conversationId: widget.conversationId,
        page: _currentPage + 1,
      );
      if (!mounted) return;
      setState(() {
        _messages = [...nextPage.messages, ..._messages];
        _currentPage = nextPage.currentPage;
        _hasMore = nextPage.hasMore;
        _isLoadingMore = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _isLoadingMore = false;
      });
    }
  }

  Future<void> _sendMessage() async {
    final trimmed = _messageController.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _sendError = 'Please enter a message before sending.');
      return;
    }
    if (trimmed.length > 2000) {
      setState(
        () => _sendError = 'Message must be 2000 characters or fewer.',
      );
      return;
    }

    setState(() {
      _isSending = true;
      _sendError = null;
    });

    try {
      final sent = await widget.appState.sendMessage(
        conversationId: widget.conversationId,
        body: trimmed,
      );
      if (!mounted) return;
      _messageController.clear();
      setState(() {
        _messages = [..._messages, sent];
        _isSending = false;
      });
      widget.appState.loadConversations();
      _scrollToBottom();
    } on ApiException catch (e) {
      if (!mounted) return;
      final detailed =
          e.fieldErrors.isNotEmpty ? e.fieldErrors.values.first : e.message;
      setState(() {
        _sendError = detailed;
        _isSending = false;
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = widget.appState.currentUserId;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.home);
            }
          },
        ),
        title: Text(
          _conversationName,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_familyGroupId != null)
            IconButton(
              icon: const Icon(Icons.group_outlined),
              tooltip: 'Group details',
              onPressed: () => context.push('/groups/$_familyGroupId'),
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh messages',
            onPressed: _isLoading ? null : _loadMessages,
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                const Divider(),
                Expanded(
                  child: _buildBody(currentUserId),
                ),
                const Divider(),
                _buildComposer(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(int currentUserId) {
    if (_isLoading && _messages.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null && _messages.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FtBanner(message: _loadError!),
            const SizedBox(height: AppSpacing.md),
            FtButton(
              label: widget.appState.sessionExpired
                  ? 'Sign in again'
                  : 'Try again',
              variant: FtButtonVariant.secondary,
              fullWidth: false,
              onPressed: () {
                if (widget.appState.sessionExpired) {
                  widget.appState.clearSessionExpiredFlag();
                  context.go(AppRoutes.login);
                } else {
                  _loadMessages();
                }
              },
            ),
          ],
        ),
      );
    }

    if (_messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: FtCard(
            backgroundColor: AppColors.surface,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'No messages yet',
                  style: AppTypography.titleMedium(),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Send the first message to start this family conversation.',
                  style: AppTypography.bodyMedium(),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      itemCount: _messages.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (_hasMore && index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Center(
              child: FtButton(
                label: _isLoadingMore ? 'Loading...' : 'Load older messages',
                variant: FtButtonVariant.secondary,
                fullWidth: false,
                isLoading: _isLoadingMore,
                onPressed: _loadOlderMessages,
              ),
            ),
          );
        }

        final msgIndex = _hasMore ? index - 1 : index;
        final message = _messages[msgIndex];
        final isMe = message.sender.id == currentUserId && currentUserId != 0;

        return _MessageBubble(message: message, isMe: isMe);
      },
    );
  }

  Widget _buildComposer() {
    return Container(
      color: AppColors.background,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_sendError != null) ...[
            FtBanner(message: _sendError!),
            const SizedBox(height: AppSpacing.xs),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _messageController,
                  enabled: !_isSending,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendMessage(),
                  style: AppTypography.bodyLarge(),
                  decoration: InputDecoration(
                    hintText: 'Write a message to your family...',
                    hintStyle: AppTypography.bodyLarge(
                      color: AppColors.mutedText,
                    ),
                    filled: true,
                    fillColor: AppColors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      borderSide: const BorderSide(
                        color: AppColors.borderFocused,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              SizedBox(
                height: 48,
                width: 48,
                child: FilledButton(
                  onPressed: _isSending ? null : _sendMessage,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryAccent,
                    foregroundColor: AppColors.white,
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                    elevation: 0,
                  ),
                  child: _isSending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(AppColors.white),
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 20),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.isMe});

  final ChatMessage message;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final bubbleColor = isMe ? AppColors.primaryAccentSoft : AppColors.white;
    final borderColor = isMe
        ? AppColors.primaryAccent.withValues(alpha: 0.35)
        : AppColors.border;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: bubbleColor,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isMe ? 'You' : message.sender.name,
                      style: AppTypography.labelMedium(
                        color: isMe
                            ? AppColors.primaryAccentPressed
                            : AppColors.primaryText,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      DateFormatters.formatTime(message.createdAt),
                      style: AppTypography.labelMedium(
                        color: AppColors.mutedText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  message.body,
                  style: AppTypography.bodyLarge(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
