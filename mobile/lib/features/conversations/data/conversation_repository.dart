import '../../../core/services/api_client.dart';
import 'conversation_models.dart';

/// Repository for listing conversations and reading/sending messages.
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
}
