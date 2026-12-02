import '../../../core/constants/app_languages.dart';

enum MessageType { text, voice }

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

/// A single text or voice message in a family conversation.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.type,
    required this.body,
    required this.sender,
    this.audio,
    this.transcript,
    this.detectedLanguage,
    this.processingStatus = VoiceProcessingStatus.none,
    this.processingError,
    this.translation,
    this.translations = const {},
    this.createdAt,
  });

  final int id;
  final int conversationId;
  final MessageType type;
  final String body;
  final VoiceAudioMetadata? audio;
  final String? transcript;
  final String? detectedLanguage;
  final VoiceProcessingStatus processingStatus;
  final String? processingError;
  final MessageTranslation? translation;
  final Map<String, String> translations;
  final MessageSender sender;
  final DateTime? createdAt;

  bool get isVoice => type == MessageType.voice;

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final rawType = json['type']?.toString() ?? 'text';
    final type = rawType == 'voice' ? MessageType.voice : MessageType.text;
    final rawAudio = json['audio'] as Map<String, dynamic>?;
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
    required this.membersCount,
    this.lastMessageAt,
    this.createdAt,
    this.latestMessage,
  });

  final int id;
  final String name;
  final int familyGroupId;
  final String familyGroupName;
  final int membersCount;
  final DateTime? lastMessageAt;
  final DateTime? createdAt;
  final ChatMessage? latestMessage;

  factory ConversationSummary.fromJson(Map<String, dynamic> json) {
    final rawLatest = json['latest_message'] as Map<String, dynamic>?;
    return ConversationSummary(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      familyGroupId: (json['family_group_id'] as num?)?.toInt() ?? 0,
      familyGroupName: json['family_group_name']?.toString() ?? '',
      membersCount: (json['members_count'] as num?)?.toInt() ?? 0,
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
    required this.messages,
    required this.currentPage,
    required this.lastPage,
    required this.total,
    required this.hasMore,
  });

  final int conversationId;
  final String conversationName;
  final int familyGroupId;
  final List<ChatMessage> messages;
  final int currentPage;
  final int lastPage;
  final int total;
  final bool hasMore;

  factory MessagePage.fromJson(Map<String, dynamic> json) {
    final conv = json['conversation'] as Map<String, dynamic>? ?? const {};
    final meta = json['meta'] as Map<String, dynamic>? ?? const {};
    final rawMessages = json['messages'] as List<dynamic>? ?? const [];

    return MessagePage(
      conversationId: (conv['id'] as num?)?.toInt() ?? 0,
      conversationName: conv['name']?.toString() ?? '',
      familyGroupId: (conv['family_group_id'] as num?)?.toInt() ?? 0,
      messages: rawMessages
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList(),
      currentPage: (meta['current_page'] as num?)?.toInt() ?? 1,
      lastPage: (meta['last_page'] as num?)?.toInt() ?? 1,
      total: (meta['total'] as num?)?.toInt() ?? rawMessages.length,
      hasMore: meta['has_more'] == true,
    );
  }
}
