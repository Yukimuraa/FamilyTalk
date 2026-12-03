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
import '../../../core/widgets/state_views.dart';
import '../data/conversation_models.dart';
import '../data/voice_recorder_service.dart';
import 'widgets/message_bubble.dart';
import 'widgets/message_composer.dart';
import 'widgets/voice_message_bubble.dart';

/// Instagram-inspired monochrome chatroom screen.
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
  int? _membersCount;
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
      _membersCount = widget.initialSummary!.membersCount;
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

    final previousMaxExtent = _scrollController.hasClients
        ? _scrollController.position.maxScrollExtent
        : 0.0;
    final previousOffset =
        _scrollController.hasClients ? _scrollController.offset : 0.0;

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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          final newMax = _scrollController.position.maxScrollExtent;
          final delta = newMax - previousMaxExtent;
          if (delta > 0) {
            _scrollController.jumpTo(previousOffset + delta);
          }
        }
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

  Future<void> _sendVoice(RecordedAudio audio) async {
    final sent = await widget.appState.sendVoiceMessage(
      conversationId: widget.conversationId,
      audioBytes: audio.bytes,
      mimeType: audio.mimeType,
      durationMs: audio.durationMs,
    );
    if (!mounted) return;
    setState(() {
      _messages = [..._messages, sent];
    });
    widget.appState.loadConversations();
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final currentUserId = widget.appState.currentUserId;
    final subtitle = _membersCount != null
        ? '$_membersCount ${_membersCount == 1 ? 'member' : 'members'}'
        : 'Family conversation';

    return Scaffold(
      resizeToAvoidBottomInset: true,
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
        titleSpacing: 0,
        title: Row(
          children: [
            AppAvatar(name: _conversationName, size: 36),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _conversationName,
                    style: AppTypography.titleMedium(color: colors.primaryText),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: AppTypography.labelMedium(
                      color: colors.secondaryText,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (_familyGroupId != null)
            IconButton(
              icon: const Icon(Icons.info_outline_rounded),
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
            constraints: const BoxConstraints(maxWidth: 740),
            child: Column(
              children: [
                const Divider(),
                Expanded(child: _buildBody(currentUserId)),
                const Divider(),
                MessageComposer(
                  controller: _messageController,
                  isSending: _isSending,
                  onSend: _sendMessage,
                  createRecorder: widget.appState.createVoiceRecorder,
                  createPlayer: widget.appState.createVoicePlayer,
                  onSendVoice: _sendVoice,
                  errorMessage: _sendError,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(int currentUserId) {
    if (_isLoading && _messages.isEmpty) {
      return const LoadingState(message: 'Loading messages...');
    }

    if (_loadError != null && _messages.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Center(
          child: ErrorState(
            message: _loadError!,
            retryLabel: widget.appState.sessionExpired
                ? 'Sign in again'
                : 'Try again',
            onRetry: () {
              if (widget.appState.sessionExpired) {
                widget.appState.clearSessionExpiredFlag();
                context.go(AppRoutes.login);
              } else {
                _loadMessages();
              }
            },
          ),
        ),
      );
    }

    if (_messages.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: EmptyState(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'No messages yet',
            description:
                'Send the first message to start this family conversation.',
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

        final prevSenderId =
            msgIndex > 0 ? _messages[msgIndex - 1].sender.id : null;
        final nextSenderId = msgIndex < _messages.length - 1
            ? _messages[msgIndex + 1].sender.id
            : null;

        final isFirstInGroup = prevSenderId != message.sender.id;
        final isLastInGroup = nextSenderId != message.sender.id;

        if (message.isVoice) {
          return VoiceMessageBubble(
            key: ValueKey('voice-${message.id}'),
            appState: widget.appState,
            message: message,
            isMe: isMe,
            isFirstInGroup: isFirstInGroup,
            isLastInGroup: isLastInGroup,
            showSenderName: !isMe && isFirstInGroup,
            showTimestamp: isLastInGroup,
            onMessageUpdated: (updated) {
              if (!mounted) return;
              setState(() {
                _messages = _messages
                    .map((m) => m.id == updated.id ? updated : m)
                    .toList();
              });
            },
          );
        }

        return MessageBubble(
          key: ValueKey('msg-${message.id}'),
          message: message,
          isMe: isMe,
          isFirstInGroup: isFirstInGroup,
          isLastInGroup: isLastInGroup,
          showSenderName: !isMe && isFirstInGroup,
          showTimestamp: isLastInGroup,
        );
      },
    );
  }
}
