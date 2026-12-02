import 'dart:typed_data';
import '../../../core/services/api_client.dart';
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

  Future<ChatMessage> sendMessage({
    required String token,
    required int conversationId,
    required String body,
  }) async {
    final data = await _api.post(
      '/conversations/$conversationId/messages',
      token: token,
      body: {'body': body.trim()},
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
  }) async {
    final ext = _extensionForMime(mimeType);
    final data = await _api.postMultipart(
      '/conversations/$conversationId/voice-messages',
      token: token,
      fieldName: 'audio',
      bytes: audioBytes,
      filename: 'voice.$ext',
      mimeType: mimeType,
      fields: {'duration_ms': durationMs.toString()},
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

  String _extensionForMime(String mimeType) {
    final normalized = mimeType.toLowerCase();
    if (normalized.contains('ogg')) return 'ogg';
    if (normalized.contains('mp4') || normalized.contains('m4a')) return 'm4a';
    if (normalized.contains('mpeg') || normalized.contains('mp3')) return 'mp3';
    if (normalized.contains('wav')) return 'wav';
    return 'webm';
  }
}
