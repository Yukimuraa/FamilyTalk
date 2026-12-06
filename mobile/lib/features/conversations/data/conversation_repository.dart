import 'dart:typed_data';
import '../../../core/services/api_client.dart';
import 'assistant_models.dart';
import 'conversation_models.dart';

/// Repository for listing conversations and reading/sending text & voice messages.
class ConversationRepository {
  ConversationRepository({ApiClient? apiClient})
      : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  Future<List<ConversationSummary>> listConversations({
    required String token,
  }) async {
    final data = await _api.get('/conversations', token: token);
    final raw = data['conversations'] as List<dynamic>? ?? const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ConversationSummary.fromJson)
        .toList();
  }

  Future<MessagePage> getMessages({
    required String token,
    required int conversationId,
    int page = 1,
    int perPage = 30,
  }) async {
    final data = await _api.get(
      '/conversations/$conversationId/messages?page=$page&per_page=$perPage',
      token: token,
    );
    return MessagePage.fromJson(data);
  }

  Future<MessageSyncResult> syncMessages({
    required String token,
    required int conversationId,
    required int afterId,
    String? updatedSince,
  }) async {
    final query = <String, String>{
      'after_id': afterId.toString(),
      if (updatedSince != null && updatedSince.isNotEmpty)
        'updated_since': updatedSince,
    };
    final uri = Uri(
      path: '/conversations/$conversationId/messages/sync',
      queryParameters: query,
    );
    final data = await _api.get(uri.toString(), token: token);
    return MessageSyncResult.fromJson(data);
  }

  Future<void> markConversationAsRead({
    required String token,
    required int conversationId,
    int? lastReadMessageId,
  }) async {
    await _api.post(
      '/conversations/$conversationId/read',
      token: token,
      body: {
        if (lastReadMessageId != null)
          'last_read_message_id': lastReadMessageId,
      },
    );
  }

  Future<void> sendTypingStatus({
    required String token,
    required int conversationId,
    required bool isTyping,
  }) async {
    await _api.post(
      '/conversations/$conversationId/typing',
      token: token,
      body: {'is_typing': isTyping},
    );
  }

  Future<List<TypingParticipant>> getTypingParticipants({
    required String token,
    required int conversationId,
  }) async {
    final data = await _api.get(
      '/conversations/$conversationId/typing',
      token: token,
    );
    final raw = data['typing_users'] as List<dynamic>? ?? const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(TypingParticipant.fromJson)
        .where((u) => u.id > 0 && u.name.isNotEmpty)
        .toList();
  }

  Future<ChatMessage> sendMessage({
    required String token,
    required int conversationId,
    required String body,
    int? replyToMessageId,
  }) async {
    final data = await _api.post(
      '/conversations/$conversationId/messages',
      token: token,
      body: {
        'body': body.trim(),
        if (replyToMessageId != null) 'reply_to_message_id': replyToMessageId,
      },
    );
    return ChatMessage.fromJson(
      data['message'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<ChatMessage> sendVoiceMessage({
    required String token,
    required int conversationId,
    required Uint8List audioBytes,
    required String mimeType,
    required int durationMs,
    int? replyToMessageId,
  }) async {
    final ext = _extensionForMime(mimeType);
    final data = await _api.postMultipart(
      '/conversations/$conversationId/voice-messages',
      token: token,
      fieldName: 'audio',
      bytes: audioBytes,
      filename: 'voice.$ext',
      mimeType: mimeType,
      fields: {
        'duration_ms': durationMs.toString(),
        if (replyToMessageId != null)
          'reply_to_message_id': replyToMessageId.toString(),
      },
    );
    return ChatMessage.fromJson(
      data['message'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<ChatMessage> sendImageMessage({
    required String token,
    required int conversationId,
    required Uint8List imageBytes,
    required String filename,
    required String mimeType,
    int? replyToMessageId,
  }) async {
    final data = await _api.postMultipart(
      '/conversations/$conversationId/image-messages',
      token: token,
      fieldName: 'image',
      bytes: imageBytes,
      filename: filename,
      mimeType: mimeType,
      fields: {
        if (replyToMessageId != null)
          'reply_to_message_id': replyToMessageId.toString(),
      },
    );
    return ChatMessage.fromJson(
      data['message'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<Uint8List> fetchMessageImageBytes({
    required String token,
    required int messageId,
  }) {
    return _api.getBytes('/messages/$messageId/image', token: token);
  }

  Future<ChatMessage> pinMessage({
    required String token,
    required int messageId,
  }) async {
    final data = await _api.post('/messages/$messageId/pin', token: token);
    return ChatMessage.fromJson(
      data['message'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<ChatMessage> unpinMessage({
    required String token,
    required int messageId,
  }) async {
    final data = await _api.delete('/messages/$messageId/pin', token: token);
    return ChatMessage.fromJson(
      data['message'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<void> deleteMessageForMe({
    required String token,
    required int messageId,
  }) async {
    await _api.delete('/messages/$messageId', token: token);
  }

  Future<ChatMessage> unsendMessage({
    required String token,
    required int messageId,
  }) async {
    final data = await _api.post('/messages/$messageId/unsend', token: token);
    return ChatMessage.fromJson(
      data['message'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<ChatMessage> forwardMessage({
    required String token,
    required int messageId,
    required int destinationConversationId,
  }) async {
    final data = await _api.post(
      '/messages/$messageId/forward',
      token: token,
      body: {'destination_conversation_id': destinationConversationId},
    );
    return ChatMessage.fromJson(
      data['message'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<MessageReportResult> reportMessage({
    required String token,
    required int messageId,
    required String reason,
    String? details,
  }) async {
    final data = await _api.post(
      '/messages/$messageId/report',
      token: token,
      body: {
        'reason': reason,
        if (details != null && details.trim().isNotEmpty)
          'details': details.trim(),
      },
    );
    return MessageReportResult.fromJson(
      data['report'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<MessageReminderResult> createReminder({
    required String token,
    required int messageId,
    required DateTime remindAt,
    String? note,
  }) async {
    final data = await _api.post(
      '/messages/$messageId/reminders',
      token: token,
      body: {
        'remind_at': remindAt.toUtc().toIso8601String(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return MessageReminderResult.fromJson(
      data['reminder'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<ChatMessage> toggleReaction({
    required String token,
    required int messageId,
    required String emoji,
  }) async {
    final data = await _api.put(
      '/messages/$messageId/reaction',
      token: token,
      body: {'emoji': emoji},
    );
    return ChatMessage.fromJson(
      data['message'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<Uint8List> fetchAudioBytes({
    required String token,
    required String audioUrl,
  }) {
    return _api.getBytes(audioUrl, token: token);
  }

  Future<ChatMessage> retryVoiceProcessing({
    required String token,
    required int messageId,
  }) async {
    final data = await _api.post(
      '/messages/$messageId/retry-processing',
      token: token,
    );
    return ChatMessage.fromJson(
      data['message'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<AssistantExplainResult> explainMessage({
    required String token,
    required int messageId,
    String mode = 'simpler',
    required String targetLanguage,
  }) async {
    final data = await _api.post(
      '/messages/$messageId/assistant/explain',
      token: token,
      body: {
        'mode': mode,
        'target_language': targetLanguage,
      },
    );
    return AssistantExplainResult.fromJson(data);
  }

  Future<AssistantSuggestRepliesResult> suggestReplies({
    required String token,
    required int messageId,
    required String targetLanguage,
    String tone = 'warm',
  }) async {
    final data = await _api.post(
      '/messages/$messageId/assistant/suggest-replies',
      token: token,
      body: {
        'target_language': targetLanguage,
        'tone': tone,
      },
    );
    return AssistantSuggestRepliesResult.fromJson(data);
  }

  Future<AssistantRewriteResult> rewriteDraft({
    required String token,
    required int conversationId,
    required String draft,
    String tone = 'natural',
    required String targetLanguage,
  }) async {
    final data = await _api.post(
      '/conversations/$conversationId/assistant/rewrite',
      token: token,
      body: {
        'draft': draft,
        'tone': tone,
        'target_language': targetLanguage,
      },
    );
    return AssistantRewriteResult.fromJson(data);
  }

  String _extensionForMime(String mimeType) {
    final normalized = mimeType.toLowerCase();
    if (normalized.contains('ogg')) return 'ogg';
    if (normalized.contains('mp4') || normalized.contains('m4a')) return 'm4a';
    if (normalized.contains('mpeg') || normalized.contains('mp3')) return 'mp3';
    if (normalized.contains('wav')) return 'wav';
    return 'webm';
  }
}
