import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../app/app_state.dart';
import '../../../core/constants/app_languages.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/services/api_client.dart';
import '../../../core/services/reaction_sound_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../core/widgets/ft_button.dart';
import '../../../core/widgets/state_views.dart';
import '../data/conversation_models.dart';
import '../data/voice_recorder_service.dart';
import 'widgets/draft_rewrite_sheet.dart';
import 'widgets/emoji_picker_sheet.dart';
import 'widgets/image_message_bubble.dart';
import 'widgets/message_action_dialogs.dart';
import 'widgets/message_actions_menu.dart';
import 'widgets/message_assistant_sheet.dart';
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

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final _messageController = TextEditingController();
  final _composerFocusNode = FocusNode();
  final _scrollController = ScrollController();

  String _conversationName = 'Conversation';
  int? _familyGroupId;
  int? _membersCount;
  int? _directFriendUserId;
  List<ChatMessage> _messages = const [];
  List<ChatMessage> _pinnedMessages = const [];
  final Map<int, GlobalKey> _messageKeys = {};
  final Set<int> _reactingMessageIds = {};
  ChatMessage? _replyTarget;
  int _currentPage = 1;
  bool _hasMore = false;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isSending = false;
  bool _isActionInProgress = false;
  bool _isAppActive = true;
  bool _isPollingRequestInFlight = false;
  Timer? _pollTimer;
  String? _lastSyncTime;
  DateTime? _lastPresenceRefreshAt;
  final ValueNotifier<List<TypingParticipant>> _typingUsersNotifier =
      ValueNotifier(const []);
  Timer? _typingIdleTimer;
  DateTime? _lastTypingSentAt;
  bool _isLocallyTyping = false;
  bool _isTypingRequestInFlight = false;
  final ReactionSoundTracker _reactionTracker = ReactionSoundTracker();
  bool _hasSeededReactions = false;
  String? _loadError;
  String? _sendError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _messageController.addListener(_onComposerTextChanged);
    if (widget.initialSummary != null) {
      _conversationName = widget.initialSummary!.name;
      _familyGroupId = widget.initialSummary!.familyGroupId;
      _membersCount = widget.initialSummary!.membersCount;
    }
    _loadMessages();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (_isAppActive == active) {
      if (state == AppLifecycleState.resumed &&
          _messageController.text.trim().isNotEmpty) {
        _onComposerTextChanged();
      }
      return;
    }
    _isAppActive = active;
    if (active) {
      _syncPollingState();
      if (_messageController.text.trim().isNotEmpty) {
        _onComposerTextChanged();
      }
    } else {
      _stopPolling();
      _stopLocalTyping(sendClear: true);
    }
  }

  @override
  void didUpdateWidget(covariant ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId) {
      _replyTarget = null;
      _lastSyncTime = null;
      _typingUsersNotifier.value = const [];
      _stopLocalTyping(sendClear: false);
      _stopPolling();
      _reactionTracker.reset();
      _hasSeededReactions = false;
      _loadMessages();
    }
  }

  @override
  void dispose() {
    _stopPolling();
    _stopLocalTyping(sendClear: true);
    _messageController.removeListener(_onComposerTextChanged);
    WidgetsBinding.instance.removeObserver(this);
    _typingUsersNotifier.dispose();
    _messageController.dispose();
    _composerFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onComposerTextChanged() {
    if (!mounted || !_isAppActive || !widget.appState.isAuthenticated) {
      return;
    }
    final hasDraft = _messageController.text.trim().isNotEmpty;
    if (!hasDraft) {
      _stopLocalTyping(sendClear: true);
      return;
    }

    _typingIdleTimer?.cancel();
    _typingIdleTimer = Timer(
      const Duration(seconds: 4),
      () => _stopLocalTyping(sendClear: true),
    );

    final now = DateTime.now();
    final shouldSend = !_isLocallyTyping ||
        _lastTypingSentAt == null ||
        now.difference(_lastTypingSentAt!) >= AppState.typingThrottleInterval;
    if (shouldSend) {
      _isLocallyTyping = true;
      _lastTypingSentAt = now;
      unawaited(_dispatchTypingStatus(true));
    }
  }

  void _stopLocalTyping({required bool sendClear}) {
    _typingIdleTimer?.cancel();
    _typingIdleTimer = null;
    final wasTyping = _isLocallyTyping;
    _isLocallyTyping = false;
    _lastTypingSentAt = null;
    if (sendClear && wasTyping && widget.appState.isAuthenticated) {
      unawaited(_dispatchTypingStatus(false));
    }
  }

  Future<void> _dispatchTypingStatus(bool isTyping) async {
    if (_isTypingRequestInFlight && isTyping) return;
    _isTypingRequestInFlight = true;
    try {
      await widget.appState.sendTypingStatus(
        conversationId: widget.conversationId,
        isTyping: isTyping,
      );
    } finally {
      _isTypingRequestInFlight = false;
    }
  }

  bool get _hasPendingVoiceMessages => _messages.any(
        (m) =>
            m.isVoice &&
            !m.isUnsent &&
            (m.processingStatus == VoiceProcessingStatus.pending ||
                m.processingStatus == VoiceProcessingStatus.processing),
      );

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _syncPollingState() {
    if (!mounted ||
        !_isAppActive ||
        !widget.appState.isAuthenticated ||
        _isLoading) {
      _stopPolling();
      return;
    }
    if (_pollTimer != null && _pollTimer!.isActive) {
      return;
    }
    _pollTimer = Timer.periodic(
      AppState.chatPollInterval,
      (_) => _pollUpdates(),
    );
  }

  Future<void> _pollUpdates() async {
    if (!mounted ||
        !_isAppActive ||
        !widget.appState.isAuthenticated ||
        _isLoading ||
        _isPollingRequestInFlight) {
      if (!widget.appState.isAuthenticated) {
        _stopPolling();
      }
      return;
    }

    _isPollingRequestInFlight = true;
    try {
      final maxExistingId = _messages.isEmpty
          ? 0
          : _messages.map((m) => m.id).reduce((a, b) => a > b ? a : b);

      final syncResult = await widget.appState.syncMessages(
        conversationId: widget.conversationId,
        afterId: maxExistingId,
        updatedSince: _lastSyncTime,
      );
      if (!mounted) return;

      _lastSyncTime = syncResult.serverTime ?? _lastSyncTime;

      final deletedSet = syncResult.deletedMessageIds.toSet();
      final updatesById = {for (final m in syncResult.messages) m.id: m};
      final existingIds = <int>{};
      final merged = <ChatMessage>[];

      for (final existing in _messages) {
        if (deletedSet.contains(existing.id)) continue;
        final updated = updatesById[existing.id] ?? existing;
        existingIds.add(updated.id);
        merged.add(updated);
      }

      var hasNewIncoming = false;
      var hasNewMessages = false;
      final currentUserId = widget.appState.session?.userId ?? 0;

      for (final incoming in syncResult.messages) {
        if (deletedSet.contains(incoming.id)) continue;
        if (!existingIds.contains(incoming.id)) {
          existingIds.add(incoming.id);
          merged.add(incoming);
          hasNewMessages = true;
          if (incoming.sender.id != currentUserId) {
            hasNewIncoming = true;
          }
        }
      }

      if (hasNewMessages) {
        merged.sort((a, b) => a.id.compareTo(b.id));
      }

      final shouldPlayReactionSound = _isAppActive &&
          _hasSeededReactions &&
          _reactionTracker.detectNewOtherReaction(merged);

      final isNearBottom = !_scrollController.hasClients ||
          (_scrollController.position.maxScrollExtent -
                  _scrollController.offset) <
              120;

      _typingUsersNotifier.value = syncResult.typingUsers;

      if (hasNewMessages ||
          deletedSet.isNotEmpty ||
          syncResult.messages.isNotEmpty ||
          syncResult.pinnedMessages.length != _pinnedMessages.length) {
        setState(() {
          _messages = merged;
          _pinnedMessages = syncResult.pinnedMessages;
        });
      }

      if (shouldPlayReactionSound) {
        unawaited(widget.appState.playReactionSoundIfEnabled());
      }
      if (hasNewIncoming) {
        unawaited(
          widget.appState.markConversationAsRead(
            conversationId: widget.conversationId,
            lastReadMessageId: syncResult.latestMessageId,
          ),
        );
      }
      if (hasNewMessages && isNearBottom) {
        _scrollToBottom();
      }
      if (_directFriendUserId != null) {
        final now = DateTime.now();
        if (_lastPresenceRefreshAt == null ||
            now.difference(_lastPresenceRefreshAt!) >=
                const Duration(seconds: 15)) {
          _lastPresenceRefreshAt = now;
          unawaited(widget.appState.refreshFriendsPresence());
        }
      }
      _syncPollingState();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (!widget.appState.isAuthenticated || widget.appState.sessionExpired) {
        _stopPolling();
        return;
      }
      if (e.statusCode == 404 && _hasPendingVoiceMessages) {
        await _pollLegacyVoiceFallback();
      }
    } catch (_) {
      // Transient network error: retry silently on next scheduled tick.
    } finally {
      _isPollingRequestInFlight = false;
    }
  }

  Future<void> _pollLegacyVoiceFallback() async {
    try {
      final page = await widget.appState.fetchMessages(
        conversationId: widget.conversationId,
        page: 1,
      );
      if (!mounted) return;

      final latestById = {for (final m in page.messages) m.id: m};
      final existingIds = {for (final m in _messages) m.id};
      final maxExistingId = _messages.isEmpty
          ? 0
          : _messages.map((m) => m.id).reduce((a, b) => a > b ? a : b);

      final updatedList =
          _messages.map((m) => latestById[m.id] ?? m).toList();
      for (final m in page.messages) {
        if (!existingIds.contains(m.id) && m.id > maxExistingId) {
          updatedList.add(m);
        }
      }

      final shouldPlayReactionSound = _isAppActive &&
          _hasSeededReactions &&
          _reactionTracker.detectNewOtherReaction(updatedList);

      setState(() {
        _messages = updatedList;
        _pinnedMessages = page.pinnedMessages;
      });
      if (shouldPlayReactionSound) {
        unawaited(widget.appState.playReactionSoundIfEnabled());
      }
    } on ApiException {
      if (mounted && widget.appState.sessionExpired) {
        _stopPolling();
      }
    }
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
      final shouldPlayReactionSound = _hasSeededReactions &&
          _isAppActive &&
          _reactionTracker.detectNewOtherReaction(page.messages);
      if (!_hasSeededReactions) {
        _reactionTracker.seed(page.messages);
        _hasSeededReactions = true;
      }
      setState(() {
        _conversationName = page.conversationName;
        _familyGroupId = page.familyGroupId;
        _membersCount = page.membersCount ?? _membersCount;
        _messages = page.messages;
        _pinnedMessages = page.pinnedMessages;
        _lastSyncTime = page.serverTime ?? _lastSyncTime;
        _messageKeys.clear();
        _currentPage = page.currentPage;
        _hasMore = page.hasMore;
        _isLoading = false;
      });
      if (page.familyGroupId > 0) {
        unawaited(widget.appState.fetchGroupAvatarBytes(page.familyGroupId));
        if (_membersCount == 2) {
          _lastPresenceRefreshAt = DateTime.now();
          unawaited(_loadDirectFriendPresence(page.familyGroupId));
        }
      }
      unawaited(
        widget.appState.markConversationAsRead(
          conversationId: widget.conversationId,
          lastReadMessageId: page.messages.isEmpty ? null : page.messages.last.id,
        ),
      );
      if (shouldPlayReactionSound) {
        unawaited(widget.appState.playReactionSoundIfEnabled());
      }
      _syncPollingState();
      _scrollToBottom();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadDirectFriendPresence(int groupId) async {
    try {
      final results = await Future.wait([
        widget.appState.fetchFamilyGroupDetails(groupId),
        widget.appState.refreshFriendsPresence(),
      ]);
      if (!mounted) return;
      final group = results.first as dynamic;
      final currentId = widget.appState.session?.userId ?? 0;
      int? otherId;
      for (final m in group.members) {
        if (m.id != currentId) {
          otherId = m.id as int;
          break;
        }
      }
      if (otherId != null && widget.appState.isKnownFriend(otherId)) {
        setState(() => _directFriendUserId = otherId);
      }
    } catch (_) {
      // Presence is best-effort and must never block chat loading.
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
      _reactionTracker.seed(nextPage.messages, onlyIfMissing: true);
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
        replyToMessageId: _replyTarget?.id,
      );
      if (!mounted) return;
      _stopLocalTyping(sendClear: false);
      _messageController.clear();
      setState(() {
        _messages = [..._messages, sent];
        _replyTarget = null;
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
      replyToMessageId: _replyTarget?.id,
    );
    if (!mounted) return;
    setState(() {
      _messages = [..._messages, sent];
      _replyTarget = null;
    });
    _syncPollingState();
    widget.appState.loadConversations();
    _scrollToBottom();
  }

  Future<void> _sendImage(PickedImageData image) async {
    final sent = await widget.appState.sendImageMessage(
      conversationId: widget.conversationId,
      bytes: image.bytes,
      filename: image.filename,
      mimeType: image.mimeType,
      replyToMessageId: _replyTarget?.id,
    );
    if (!mounted) return;
    setState(() {
      _messages = [..._messages, sent];
      _replyTarget = null;
    });
    _syncPollingState();
    widget.appState.loadConversations();
    _scrollToBottom();
  }

  void _applyComposerText(String text) {
    _messageController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  AppLanguage _inferRecipientLanguage() {
    final currentUserId = widget.appState.currentUserId;
    for (var i = _messages.length - 1; i >= 0; i--) {
      final msg = _messages[i];
      if (msg.sender.id != 0 && msg.sender.id != currentUserId) {
        return msg.sender.preferredLanguage;
      }
    }
    return widget.appState.selectedLanguage;
  }

  Future<void> _openMessageAssistant(ChatMessage message) async {
    final isMe = message.sender.id == widget.appState.currentUserId &&
        widget.appState.currentUserId != 0;
    final defaultReplyLang =
        isMe ? _inferRecipientLanguage() : message.sender.preferredLanguage;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.ftColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => MessageAssistantSheet(
        appState: widget.appState,
        message: message,
        defaultExplainLanguage: widget.appState.selectedLanguage,
        defaultReplyLanguage: defaultReplyLang,
        onSelectSuggestion: _applyComposerText,
      ),
    );
  }

  Future<void> _openDraftRewrite() async {
    final draft = _messageController.text.trim();
    if (draft.isEmpty) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.ftColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraftRewriteSheet(
        appState: widget.appState,
        conversationId: widget.conversationId,
        initialDraft: draft,
        defaultLanguage: _inferRecipientLanguage(),
        onUseDraft: _applyComposerText,
      ),
    );
  }

  void _showSnackNotice(String text) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(text),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _copyMessage(ChatMessage message) async {
    if (message.isVoice) {
      final transcript = (message.transcript ?? '').trim();
      if (message.processingStatus != VoiceProcessingStatus.completed ||
          transcript.isEmpty) {
        _showSnackNotice('No transcript available to copy yet.');
        return;
      }
      await Clipboard.setData(ClipboardData(text: transcript));
      _showSnackNotice('Copied');
      return;
    }

    if (message.isImage && message.body.trim().isEmpty) {
      _showSnackNotice('Images cannot be copied as text.');
      return;
    }

    final body = message.body.trim();
    if (body.isEmpty) {
      _showSnackNotice('Nothing to copy.');
      return;
    }
    await Clipboard.setData(ClipboardData(text: body));
    _showSnackNotice('Copied');
  }

  Future<void> _openMessageActions(
    ChatMessage message,
    bool isMe,
    Offset? anchorPosition,
  ) async {
    final selection = await showMessageActionsWithReactions(
      context: context,
      message: message,
      isMe: isMe,
      anchorPosition: anchorPosition,
    );
    if (!mounted || selection == null) return;

    if (selection.reactionEmoji != null) {
      await _toggleReaction(message, selection.reactionEmoji!);
      return;
    }

    if (selection.openReactionPicker) {
      await showFamilyTalkEmojiPicker(
        context: context,
        anchorPosition: anchorPosition,
        onEmojiSelected: (emoji) => _toggleReaction(message, emoji),
      );
      return;
    }

    final action = selection.action;
    if (action == null) return;

    switch (action) {
      case MessageActionType.reply:
        if (!message.isUnsent) {
          setState(() => _replyTarget = message);
          _composerFocusNode.requestFocus();
        }
      case MessageActionType.copy:
        await _copyMessage(message);
      case MessageActionType.aiAssistant:
        if (!message.isUnsent) {
          await _openMessageAssistant(message);
        }
      case MessageActionType.setReminder:
        await _handleSetReminder(message);
      case MessageActionType.forward:
        await _handleForward(message);
      case MessageActionType.report:
        await _handleReport(message);
      case MessageActionType.pin:
        await _handlePinToggle(message);
      case MessageActionType.delete:
        await _handleDeleteForMe(message);
      case MessageActionType.unsend:
        await _handleUnsend(message);
    }
  }

  GlobalKey _keyForMessage(int messageId) {
    return _messageKeys.putIfAbsent(messageId, () => GlobalKey());
  }

  void _scrollToMessage(int messageId) {
    final targetContext = _messageKeys[messageId]?.currentContext;
    if (targetContext == null) {
      _showSnackNotice('Original message is not loaded in this view.');
      return;
    }
    Scrollable.ensureVisible(
      targetContext,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      alignment: 0.35,
    );
  }

  Future<void> _handlePinToggle(ChatMessage message) async {
    if (_isActionInProgress) return;
    _isActionInProgress = true;
    try {
      final updated = message.isPinned
          ? await widget.appState.unpinMessage(message.id)
          : await widget.appState.pinMessage(message.id);
      if (!mounted) return;
      _reactionTracker.seed([updated]);
      setState(() {
        _messages =
            _messages.map((m) => m.id == updated.id ? updated : m).toList();
        if (updated.isPinned) {
          _pinnedMessages = [
            updated,
            ..._pinnedMessages.where((m) => m.id != updated.id),
          ];
        } else {
          _pinnedMessages =
              _pinnedMessages.where((m) => m.id != updated.id).toList();
        }
      });
      widget.appState.loadConversations();
      _showSnackNotice(
        updated.isPinned ? 'Message pinned' : 'Message unpinned',
      );
    } on ApiException catch (e) {
      _showSnackNotice(e.message);
    } finally {
      _isActionInProgress = false;
    }
  }

  Future<void> _handleDeleteForMe(ChatMessage message) async {
    if (_isActionInProgress) return;
    final confirmed = await showMessageConfirmDialog(
      context: context,
      title: 'Delete for you?',
      description:
          'This removes the message from your view only. Other family members will still see their copy.',
      confirmLabel: 'Delete for me',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    _isActionInProgress = true;
    try {
      await widget.appState.deleteMessageForMe(message.id);
      if (!mounted) return;
      setState(() {
        _messages = _messages.where((m) => m.id != message.id).toList();
        _pinnedMessages =
            _pinnedMessages.where((m) => m.id != message.id).toList();
        _messageKeys.remove(message.id);
        if (_replyTarget?.id == message.id) {
          _replyTarget = null;
        }
      });
      widget.appState.loadConversations();
      _showSnackNotice('Message removed from your view');
    } on ApiException catch (e) {
      _showSnackNotice(e.message);
    } finally {
      _isActionInProgress = false;
    }
  }

  Future<void> _handleUnsend(ChatMessage message) async {
    if (_isActionInProgress) return;
    final confirmed = await showMessageConfirmDialog(
      context: context,
      title: 'Unsend for everyone?',
      description:
          'This removes the message content for everyone in the conversation.',
      confirmLabel: 'Unsend',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    _isActionInProgress = true;
    try {
      final updated = await widget.appState.unsendMessage(message.id);
      if (!mounted) return;
      _reactionTracker.seed([updated]);
      setState(() {
        _messages =
            _messages.map((m) => m.id == updated.id ? updated : m).toList();
        _pinnedMessages =
            _pinnedMessages.where((m) => m.id != updated.id).toList();
        if (_replyTarget?.id == updated.id) {
          _replyTarget = null;
        }
      });
      widget.appState.loadConversations();
      _showSnackNotice('Message unsent');
    } on ApiException catch (e) {
      _showSnackNotice(e.message);
    } finally {
      _isActionInProgress = false;
    }
  }

  Future<void> _handleForward(ChatMessage message) async {
    final destination = await showForwardMessageDialog(
      context: context,
      appState: widget.appState,
      currentConversationId: widget.conversationId,
      message: message,
    );
    if (!mounted || destination == null) return;
    _showSnackNotice('Forwarded to ${destination.name}');
  }

  Future<void> _handleReport(ChatMessage message) async {
    final submitted = await showReportMessageDialog(
      context: context,
      appState: widget.appState,
      message: message,
    );
    if (!mounted || !submitted) return;
    _showSnackNotice('Report submitted');
  }

  Future<void> _toggleReaction(ChatMessage message, String emoji) async {
    if (message.isUnsent || _reactingMessageIds.contains(message.id)) return;
    _reactingMessageIds.add(message.id);
    try {
      final updated = await widget.appState.toggleReaction(
        messageId: message.id,
        emoji: emoji,
      );
      if (!mounted) return;
      _reactionTracker.seed([updated]);
      setState(() {
        _messages =
            _messages.map((m) => m.id == updated.id ? updated : m).toList();
        _pinnedMessages = _pinnedMessages
            .map((m) => m.id == updated.id ? updated : m)
            .toList();
      });
    } on ApiException catch (e) {
      _showSnackNotice(e.message);
    } finally {
      _reactingMessageIds.remove(message.id);
    }
  }

  Future<void> _handleSetReminder(ChatMessage message) async {
    final result = await showReminderDialog(
      context: context,
      appState: widget.appState,
      message: message,
    );
    if (!mounted || result == null) return;
    _showSnackNotice(
      'Reminder saved (push notifications not yet enabled)',
    );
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
        toolbarHeight: 64,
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
        title: AnimatedBuilder(
          animation: widget.appState,
          builder: (context, _) {
            final groupId = _familyGroupId;
            final displayName = (groupId != null
                    ? widget.appState.groupNameOverride(groupId)
                    : null) ??
                _conversationName;
            final groupAvatarBytes = groupId != null
                ? widget.appState.cachedGroupAvatarBytes(groupId)
                : null;
            final directFriendId = _directFriendUserId;
            final showFriendPresence = directFriendId != null &&
                widget.appState.isKnownFriend(directFriendId);
            final isFriendActive = showFriendPresence &&
                widget.appState.isFriendActive(directFriendId);
            return Row(
              children: [
                AppAvatar(
                  name: displayName,
                  size: 36,
                  imageBytes: groupAvatarBytes,
                  showActiveDot: isFriendActive,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        displayName,
                        style: AppTypography.titleMedium(
                          color: colors.primaryText,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (showFriendPresence)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isFriendActive) ...[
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
                              isFriendActive ? 'Active now' : 'Offline',
                              style: AppTypography.labelMedium(
                                color: colors.secondaryText,
                              ),
                            ),
                          ],
                        )
                      else
                        Text(
                          subtitle,
                          style: AppTypography.labelMedium(
                            color: colors.secondaryText,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ValueListenableBuilder<List<TypingParticipant>>(
                        valueListenable: _typingUsersNotifier,
                        builder: (context, typingUsers, _) {
                          if (typingUsers.isEmpty) {
                            return const SizedBox.shrink();
                          }
                          return Text(
                            TypingParticipant.formatSummary(typingUsers),
                            style: AppTypography.labelMedium(
                              color: colors.secondaryText,
                            ).copyWith(fontStyle: FontStyle.italic),
                            overflow: TextOverflow.ellipsis,
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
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
                PinnedMessagesBar(
                  pinnedMessages: _pinnedMessages,
                  onTapPinned: (msg) => _scrollToMessage(msg.id),
                  onUnpin: _handlePinToggle,
                ),
                Expanded(child: _buildBody(currentUserId)),
                const Divider(),
                MessageComposer(
                  controller: _messageController,
                  focusNode: _composerFocusNode,
                  replyingTo: _replyTarget,
                  onCancelReply: () => setState(() => _replyTarget = null),
                  isSending: _isSending,
                  onSend: _sendMessage,
                  createRecorder: widget.appState.createVoiceRecorder,
                  createPlayer: widget.appState.createVoicePlayer,
                  onSendVoice: _sendVoice,
                  onPickImage: widget.appState.pickImage,
                  onSendImage: _sendImage,
                  onRewritePressed: _openDraftRewrite,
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
        final prevMessage = msgIndex > 0 ? _messages[msgIndex - 1] : null;
        final nextMessage =
            msgIndex < _messages.length - 1 ? _messages[msgIndex + 1] : null;
        final isMe = message.sender.id == currentUserId && currentUserId != 0;

        final showDateHeader = _shouldShowTimestampHeader(prevMessage, message);
        final nextShowDateHeader = nextMessage != null &&
            _shouldShowTimestampHeader(message, nextMessage);

        final isFirstInGroup =
            showDateHeader || prevMessage?.sender.id != message.sender.id;
        final isLastInGroup =
            nextShowDateHeader || nextMessage?.sender.id != message.sender.id;

        final headerLabel = showDateHeader
            ? DateFormatters.formatChatTimestampHeader(message.createdAt)
            : '';

        final bubble = KeyedSubtree(
          key: _keyForMessage(message.id),
          child: message.isVoice
              ? VoiceMessageBubble(
                  key: ValueKey('voice-${message.id}'),
                  appState: widget.appState,
                  message: message,
                  isMe: isMe,
                  isFirstInGroup: isFirstInGroup,
                  isLastInGroup: isLastInGroup,
                  showSenderName: !isMe && isFirstInGroup,
                  showTimestamp: false,
                  showAvatar: !isMe && isLastInGroup,
                  reserveAvatarSpace: !isMe,
                  onAssist: () => _openMessageAssistant(message),
                  onOpenMenu: (anchor) =>
                      _openMessageActions(message, isMe, anchor),
                  onTapReplyQuote: message.replyTo != null
                      ? () => _scrollToMessage(message.replyTo!.id)
                      : null,
                  onTapReaction: (emoji) => _toggleReaction(message, emoji),
                  onMessageUpdated: (updated) {
                    if (!mounted) return;
                    setState(() {
                      _messages = _messages
                          .map((m) => m.id == updated.id ? updated : m)
                          .toList();
                    });
                    _syncPollingState();
                  },
                )
              : message.isImage
                  ? ImageMessageBubble(
                      key: ValueKey('image-${message.id}'),
                      appState: widget.appState,
                      message: message,
                      isMe: isMe,
                      isFirstInGroup: isFirstInGroup,
                      isLastInGroup: isLastInGroup,
                      showSenderName: !isMe && isFirstInGroup,
                      showAvatar: !isMe && isLastInGroup,
                      reserveAvatarSpace: !isMe,
                      onAssist: () => _openMessageAssistant(message),
                      onOpenMenu: (anchor) =>
                          _openMessageActions(message, isMe, anchor),
                      onTapReplyQuote: message.replyTo != null
                          ? () => _scrollToMessage(message.replyTo!.id)
                          : null,
                      onTapReaction: (emoji) => _toggleReaction(message, emoji),
                    )
                  : MessageBubble(
                  key: ValueKey('msg-${message.id}'),
                  message: message,
                  isMe: isMe,
                  isFirstInGroup: isFirstInGroup,
                  isLastInGroup: isLastInGroup,
                  showSenderName: !isMe && isFirstInGroup,
                  showTimestamp: false,
                  showAvatar: !isMe && isLastInGroup,
                  reserveAvatarSpace: !isMe,
                  onAssist: () => _openMessageAssistant(message),
                  onOpenMenu: (anchor) =>
                      _openMessageActions(message, isMe, anchor),
                  onTapReplyQuote: message.replyTo != null
                      ? () => _scrollToMessage(message.replyTo!.id)
                      : null,
                  onTapReaction: (emoji) => _toggleReaction(message, emoji),
                ),
        );

        if (headerLabel.isEmpty) {
          return bubble;
        }

        final colors = context.ftColors;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.only(
                top: msgIndex == 0 ? 4 : 12,
                bottom: 10,
              ),
              child: Center(
                child: Text(
                  headerLabel,
                  style: AppTypography.labelMedium(
                    color: colors.secondaryText,
                  ).copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),
            bubble,
          ],
        );
      },
    );
  }

  bool _shouldShowTimestampHeader(ChatMessage? prev, ChatMessage current) {
    if (prev == null) return true;
    if (!DateFormatters.isSameLocalDay(prev.createdAt, current.createdAt)) {
      return true;
    }
    final prevTime = prev.createdAt;
    final currTime = current.createdAt;
    if (prevTime == null || currTime == null) return false;
    return currTime.difference(prevTime).inMinutes.abs() >= 30;
  }
}
