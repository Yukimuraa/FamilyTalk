import '../../../core/constants/app_languages.dart';

enum MessageType { text, voice, image }

enum VoiceProcessingStatus {
  none,
  pending,
  processing,
  completed,
  failed;

  static VoiceProcessingStatus fromString(String? raw) {
    return switch (raw) {
      'pending' => VoiceProcessingStatus.pending,
      'processing' => VoiceProcessingStatus.processing,
      'completed' => VoiceProcessingStatus.completed,
      'failed' => VoiceProcessingStatus.failed,
      _ => VoiceProcessingStatus.none,
    };
  }
}

/// Viewer-specific translation returned by the backend.
class MessageTranslation {
  const MessageTranslation({
    required this.targetLanguage,
    required this.text,
  });

  final String targetLanguage;
  final String text;

  factory MessageTranslation.fromJson(Map<String, dynamic> json) {
    return MessageTranslation(
      targetLanguage: json['target_language']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
    );
  }
}

/// Audio metadata attached to a voice message.
class VoiceAudioMetadata {
  const VoiceAudioMetadata({
    required this.mimeType,
    required this.durationMs,
    required this.sizeBytes,
    required this.url,
  });

  final String mimeType;
  final int durationMs;
  final int sizeBytes;
  final String url;

  factory VoiceAudioMetadata.fromJson(Map<String, dynamic> json) {
    return VoiceAudioMetadata(
      mimeType: json['mime_type']?.toString() ?? 'audio/webm',
      durationMs: (json['duration_ms'] as num?)?.toInt() ?? 0,
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
      url: json['url']?.toString() ?? '',
    );
  }
}

/// Image metadata attached to an image message.
class ImageMessageMetadata {
  const ImageMessageMetadata({
    required this.mimeType,
    required this.sizeBytes,
    required this.url,
  });

  final String mimeType;
  final int sizeBytes;
  final String url;

  factory ImageMessageMetadata.fromJson(Map<String, dynamic> json) {
    return ImageMessageMetadata(
      mimeType: json['mime_type']?.toString() ?? 'image/jpeg',
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
      url: json['url']?.toString() ?? '',
    );
  }
}

/// Sender metadata attached to a chat message.
class MessageSender {
  const MessageSender({
    required this.id,
    required this.name,
    required this.preferredLanguage,
  });

  final int id;
  final String name;
  final AppLanguage preferredLanguage;

  factory MessageSender.fromJson(Map<String, dynamic> json) {
    return MessageSender(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      preferredLanguage: AppLanguage.fromCode(
        json['preferred_language']?.toString(),
      ),
    );
  }
}

/// Aggregated emoji reaction summary for a single message.
class MessageReactionSummary {
  const MessageReactionSummary({
    required this.emoji,
    required this.count,
    this.reactedByMe = false,
  });

  final String emoji;
  final int count;
  final bool reactedByMe;

  factory MessageReactionSummary.fromJson(Map<String, dynamic> json) {
    return MessageReactionSummary(
      emoji: json['emoji']?.toString() ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
      reactedByMe: json['reacted_by_me'] == true,
    );
  }
}

/// Safe reply-to preview metadata attached to a message.
class ReplyToPreview {
  const ReplyToPreview({
    required this.id,
    required this.senderName,
    required this.type,
    required this.preview,
    this.isUnsent = false,
  });

  final int id;
  final String senderName;
  final MessageType type;
  final String preview;
  final bool isUnsent;

  bool get isVoice => type == MessageType.voice;
  bool get isImage => type == MessageType.image;

  factory ReplyToPreview.fromJson(Map<String, dynamic> json) {
    final rawType = json['type']?.toString() ?? 'text';
    final parsedType = switch (rawType) {
      'voice' => MessageType.voice,
      'image' => MessageType.image,
      _ => MessageType.text,
    };
    return ReplyToPreview(
      id: (json['id'] as num?)?.toInt() ?? 0,
      senderName: json['sender_name']?.toString() ?? 'Family member',
      type: parsedType,
      preview: json['preview']?.toString() ?? '',
      isUnsent: json['is_unsent'] == true,
    );
  }
}

/// Minimal user summary for pin attribution.
class PinnedByUser {
  const PinnedByUser({
    required this.id,
    required this.name,
  });

  final int id;
  final String name;

  factory PinnedByUser.fromJson(Map<String, dynamic> json) {
    return PinnedByUser(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
    );
  }
}

/// Created report response from `POST /messages/{id}/report`.
class MessageReportResult {
  const MessageReportResult({
    required this.id,
    required this.messageId,
    required this.reason,
    this.createdAt,
  });

  final int id;
  final int messageId;
  final String reason;
  final DateTime? createdAt;

  factory MessageReportResult.fromJson(Map<String, dynamic> json) {
    return MessageReportResult(
      id: (json['id'] as num?)?.toInt() ?? 0,
      messageId: (json['message_id'] as num?)?.toInt() ?? 0,
      reason: json['reason']?.toString() ?? '',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    );
  }
}

/// Created reminder response from `POST /messages/{id}/reminders`.
class MessageReminderResult {
  const MessageReminderResult({
    required this.id,
    required this.messageId,
    required this.remindAt,
    this.note,
    this.createdAt,
  });

  final int id;
  final int messageId;
  final DateTime? remindAt;
  final String? note;
  final DateTime? createdAt;

  factory MessageReminderResult.fromJson(Map<String, dynamic> json) {
    return MessageReminderResult(
      id: (json['id'] as num?)?.toInt() ?? 0,
      messageId: (json['message_id'] as num?)?.toInt() ?? 0,
      remindAt: DateTime.tryParse(json['remind_at']?.toString() ?? ''),
      note: json['note']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    );
  }
}

/// A single text or voice message in a family conversation.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.type,
    required this.body,
    required this.sender,
    this.audio,
    this.image,
    this.transcript,
    this.detectedLanguage,
    this.processingStatus = VoiceProcessingStatus.none,
    this.processingError,
    this.translation,
    this.translations = const {},
    this.isUnsent = false,
    this.unsentAt,
    this.isPinned = false,
    this.pinnedAt,
    this.pinnedBy,
    this.replyTo,
    this.myReaction,
    List<MessageReactionSummary> reactions = const [],
    this.createdAt,
  }) : _reactions = reactions;

  final int id;
  final int conversationId;
  final MessageType type;
  final String body;
  final VoiceAudioMetadata? audio;
  final ImageMessageMetadata? image;
  final String? transcript;
  final String? detectedLanguage;
  final VoiceProcessingStatus processingStatus;
  final String? processingError;
  final MessageTranslation? translation;
  final Map<String, String> translations;
  final bool isUnsent;
  final DateTime? unsentAt;
  final bool isPinned;
  final DateTime? pinnedAt;
  final PinnedByUser? pinnedBy;
  final ReplyToPreview? replyTo;
  final String? myReaction;
  final List<MessageReactionSummary>? _reactions;
  final MessageSender sender;
  final DateTime? createdAt;

  List<MessageReactionSummary> get reactions => _reactions ?? const [];
  bool get isVoice => type == MessageType.voice;
  bool get isImage => type == MessageType.image;

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final rawType = json['type']?.toString() ?? 'text';
    final type = switch (rawType) {
      'voice' => MessageType.voice,
      'image' => MessageType.image,
      _ => MessageType.text,
    };
    final rawAudio = json['audio'] as Map<String, dynamic>?;
    final rawImage = json['image'] as Map<String, dynamic>?;
    final summaryDuration = (json['audio_duration_ms'] as num?)?.toInt();

    final rawTranslation = json['translation'] as Map<String, dynamic>?;
    final rawTranslations = json['translations'];
    final translationsMap = <String, String>{};
    if (rawTranslations is Map) {
      for (final entry in rawTranslations.entries) {
        if (entry.value != null) {
          translationsMap[entry.key.toString()] = entry.value.toString();
        }
      }
    }

    final rawPinnedBy = json['pinned_by'] as Map<String, dynamic>?;
    final rawReplyTo = json['reply_to'] as Map<String, dynamic>?;
    final rawReactionsValue = json['reactions'];
    final rawReactions =
        rawReactionsValue is List ? rawReactionsValue : const [];
    final rawMyReaction = json['my_reaction']?.toString().trim();
    final myReaction =
        (rawMyReaction != null && rawMyReaction.isNotEmpty) ? rawMyReaction : null;

    return ChatMessage(
      id: (json['id'] as num?)?.toInt() ?? 0,
      conversationId: (json['conversation_id'] as num?)?.toInt() ?? 0,
      type: type,
      body: json['body']?.toString() ?? '',
      audio: rawAudio != null
          ? VoiceAudioMetadata.fromJson(rawAudio)
          : (type == MessageType.voice && summaryDuration != null
              ? VoiceAudioMetadata(
                  mimeType: 'audio/webm',
                  durationMs: summaryDuration,
                  sizeBytes: 0,
                  url: '',
                )
              : null),
      image: rawImage != null ? ImageMessageMetadata.fromJson(rawImage) : null,
      transcript: json['transcript']?.toString(),
      detectedLanguage: json['detected_language']?.toString(),
      processingStatus: VoiceProcessingStatus.fromString(
        json['processing_status']?.toString(),
      ),
      processingError: json['processing_error']?.toString(),
      translation: rawTranslation != null
          ? MessageTranslation.fromJson(rawTranslation)
          : null,
      translations: translationsMap,
      isUnsent: json['is_unsent'] == true,
      unsentAt: DateTime.tryParse(json['unsent_at']?.toString() ?? ''),
      isPinned: json['is_pinned'] == true,
      pinnedAt: DateTime.tryParse(json['pinned_at']?.toString() ?? ''),
      pinnedBy:
          rawPinnedBy != null ? PinnedByUser.fromJson(rawPinnedBy) : null,
      replyTo: rawReplyTo != null ? ReplyToPreview.fromJson(rawReplyTo) : null,
      myReaction: myReaction,
      reactions: rawReactions
          .whereType<Map>()
          .map(
            (item) => MessageReactionSummary.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .where((r) => r.emoji.isNotEmpty && r.count > 0)
          .toList(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      sender: MessageSender.fromJson(
        json['sender'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }
}

/// Summary row displayed in the Conversations list.
class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.name,
    required this.familyGroupId,
    required this.familyGroupName,
    this.familyGroupAvatarUrl,
    required this.membersCount,
    this.pinnedMessagesCount = 0,
    this.unreadCount = 0,
    this.lastReadMessageId,
    this.typingUsers = const [],
    this.lastMessageAt,
    this.createdAt,
    this.latestMessage,
  });

  final int id;
  final String name;
  final int familyGroupId;
  final String familyGroupName;
  final String? familyGroupAvatarUrl;
  final int membersCount;
  final int pinnedMessagesCount;
  final int unreadCount;
  final int? lastReadMessageId;
  final List<TypingParticipant> typingUsers;
  final DateTime? lastMessageAt;
  final DateTime? createdAt;
  final ChatMessage? latestMessage;

  ConversationSummary copyWith({
    String? name,
    String? familyGroupName,
    String? familyGroupAvatarUrl,
    int? membersCount,
    int? pinnedMessagesCount,
    int? unreadCount,
    int? lastReadMessageId,
    List<TypingParticipant>? typingUsers,
    DateTime? lastMessageAt,
    ChatMessage? latestMessage,
  }) {
    return ConversationSummary(
      id: id,
      name: name ?? this.name,
      familyGroupId: familyGroupId,
      familyGroupName: familyGroupName ?? this.familyGroupName,
      familyGroupAvatarUrl: familyGroupAvatarUrl ?? this.familyGroupAvatarUrl,
      membersCount: membersCount ?? this.membersCount,
      pinnedMessagesCount: pinnedMessagesCount ?? this.pinnedMessagesCount,
      unreadCount: unreadCount ?? this.unreadCount,
      lastReadMessageId: lastReadMessageId ?? this.lastReadMessageId,
      typingUsers: typingUsers ?? this.typingUsers,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      createdAt: createdAt,
      latestMessage: latestMessage ?? this.latestMessage,
    );
  }

  factory ConversationSummary.fromJson(Map<String, dynamic> json) {
    final rawLatest = json['latest_message'] as Map<String, dynamic>?;
    return ConversationSummary(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      familyGroupId: (json['family_group_id'] as num?)?.toInt() ?? 0,
      familyGroupName: json['family_group_name']?.toString() ?? '',
      familyGroupAvatarUrl: json['family_group_avatar_url']?.toString(),
      membersCount: (json['members_count'] as num?)?.toInt() ?? 0,
      pinnedMessagesCount:
          (json['pinned_messages_count'] as num?)?.toInt() ?? 0,
      unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
      lastReadMessageId: (json['last_read_message_id'] as num?)?.toInt(),
      typingUsers: (json['typing_users'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TypingParticipant.fromJson)
          .where((u) => u.id > 0 && u.name.isNotEmpty)
          .toList(),
      lastMessageAt: DateTime.tryParse(
        json['last_message_at']?.toString() ?? '',
      ),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      latestMessage: rawLatest != null ? ChatMessage.fromJson(rawLatest) : null,
    );
  }
}

/// Paginated message history response from the API.
class MessagePage {
  const MessagePage({
    required this.conversationId,
    required this.conversationName,
    required this.familyGroupId,
    this.membersCount,
    required this.messages,
    this.pinnedMessages = const [],
    this.serverTime,
    required this.currentPage,
    required this.lastPage,
    required this.total,
    required this.hasMore,
  });

  final int conversationId;
  final String conversationName;
  final int familyGroupId;
  final int? membersCount;
  final List<ChatMessage> messages;
  final List<ChatMessage> pinnedMessages;
  final String? serverTime;
  final int currentPage;
  final int lastPage;
  final int total;
  final bool hasMore;

  factory MessagePage.fromJson(Map<String, dynamic> json) {
    final conv = json['conversation'] as Map<String, dynamic>? ?? const {};
    final meta = json['meta'] as Map<String, dynamic>? ?? const {};
    final rawMessages = json['messages'] as List<dynamic>? ?? const [];
    final rawPinned = json['pinned_messages'] as List<dynamic>? ?? const [];

    return MessagePage(
      conversationId: (conv['id'] as num?)?.toInt() ?? 0,
      conversationName: conv['name']?.toString() ?? '',
      familyGroupId: (conv['family_group_id'] as num?)?.toInt() ?? 0,
      membersCount: (conv['members_count'] as num?)?.toInt(),
      messages: rawMessages
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList(),
      pinnedMessages: rawPinned
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList(),
      serverTime: json['server_time']?.toString(),
      currentPage: (meta['current_page'] as num?)?.toInt() ?? 1,
      lastPage: (meta['last_page'] as num?)?.toInt() ?? 1,
      total: (meta['total'] as num?)?.toInt() ?? rawMessages.length,
      hasMore: meta['has_more'] == true,
    );
  }
}

/// Incremental synchronization payload returned by `/messages/sync`.
class MessageSyncResult {
  const MessageSyncResult({
    required this.messages,
    this.deletedMessageIds = const [],
    this.pinnedMessages = const [],
    this.typingUsers = const [],
    this.serverTime,
    this.latestMessageId,
  });

  final List<ChatMessage> messages;
  final List<int> deletedMessageIds;
  final List<ChatMessage> pinnedMessages;
  final List<TypingParticipant> typingUsers;
  final String? serverTime;
  final int? latestMessageId;

  factory MessageSyncResult.fromJson(Map<String, dynamic> json) {
    final rawMessages = json['messages'] as List<dynamic>? ?? const [];
    final rawDeleted = json['deleted_message_ids'] as List<dynamic>? ?? const [];
    final rawPinned = json['pinned_messages'] as List<dynamic>? ?? const [];
    final rawTyping = json['typing_users'] as List<dynamic>? ?? const [];

    return MessageSyncResult(
      messages: rawMessages
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList(),
      deletedMessageIds: rawDeleted
          .map((id) => (id as num?)?.toInt())
          .whereType<int>()
          .toList(),
      pinnedMessages: rawPinned
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList(),
      typingUsers: rawTyping
          .whereType<Map<String, dynamic>>()
          .map(TypingParticipant.fromJson)
          .where((u) => u.id > 0 && u.name.isNotEmpty)
          .toList(),
      serverTime: json['server_time']?.toString(),
      latestMessageId: (json['latest_message_id'] as num?)?.toInt(),
    );
  }
}

/// Lightweight participant metadata for ephemeral typing indicators.
class TypingParticipant {
  const TypingParticipant({
    required this.id,
    required this.name,
  });

  final int id;
  final String name;

  factory TypingParticipant.fromJson(Map<String, dynamic> json) {
    return TypingParticipant(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString().trim() ?? '',
    );
  }

  static String formatSummary(List<TypingParticipant> users) {
    if (users.isEmpty) return '';
    if (users.length == 1) return '${users[0].name} is typing...';
    if (users.length == 2) {
      return '${users[0].name} and ${users[1].name} are typing...';
    }
    return 'Several people are typing...';
  }
}
