import 'dart:typed_data';
import '../../../core/services/api_client.dart';
import 'friend_models.dart';

/// Repository for user search and friend request operations.
class FriendRepository {
  FriendRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  Future<List<PublicUserSummary>> searchUsers({
    required String token,
    required String query,
  }) async {
    final uri = Uri(
      path: '/users/search',
      queryParameters: {'q': query.trim()},
    );
    final data = await _api.get(uri.toString(), token: token);
    final raw = data['users'] as List<dynamic>? ?? const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(PublicUserSummary.fromJson)
        .toList();
  }

  Future<FriendRequestsOverview> getFriendRequests({
    required String token,
  }) async {
    final data = await _api.get('/friend-requests', token: token);
    return FriendRequestsOverview.fromJson(data);
  }

  Future<FriendRequestItem> sendFriendRequest({
    required String token,
    required int receiverId,
  }) async {
    final data = await _api.post(
      '/friend-requests',
      token: token,
      body: {'receiver_id': receiverId},
    );
    return FriendRequestItem.fromJson(
      data['friend_request'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<FriendRequestItem> acceptFriendRequest({
    required String token,
    required int requestId,
  }) async {
    final data = await _api.post(
      '/friend-requests/$requestId/accept',
      token: token,
    );
    return FriendRequestItem.fromJson(
      data['friend_request'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<FriendRequestItem> declineFriendRequest({
    required String token,
    required int requestId,
  }) async {
    final data = await _api.post(
      '/friend-requests/$requestId/decline',
      token: token,
    );
    return FriendRequestItem.fromJson(
      data['friend_request'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<FriendRequestItem> cancelFriendRequest({
    required String token,
    required int requestId,
  }) async {
    final data = await _api.post(
      '/friend-requests/$requestId/cancel',
      token: token,
    );
    return FriendRequestItem.fromJson(
      data['friend_request'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<List<PublicUserSummary>> getFriends({required String token}) async {
    final data = await _api.get('/friends', token: token);
    final raw = data['friends'] as List<dynamic>? ?? const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(PublicUserSummary.fromJson)
        .toList();
  }

  Future<void> removeFriend({
    required String token,
    required int userId,
  }) async {
    await _api.delete('/friends/$userId', token: token);
  }

  Future<List<PublicUserSummary>> getBlockedUsers({
    required String token,
  }) async {
    final data = await _api.get('/blocks', token: token);
    final raw = data['blocked_users'] as List<dynamic>? ?? const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(PublicUserSummary.fromJson)
        .toList();
  }

  Future<void> blockUser({
    required String token,
    required int userId,
  }) async {
    await _api.post(
      '/blocks',
      token: token,
      body: {'blocked_user_id': userId},
    );
  }

  Future<void> unblockUser({
    required String token,
    required int userId,
  }) async {
    await _api.delete('/blocks/$userId', token: token);
  }

  Future<Uint8List?> fetchUserAvatarBytes({
    required String token,
    required int userId,
  }) async {
    try {
      return await _api.getBytes('/users/$userId/avatar', token: token);
    } on ApiException catch (e) {
      if (e.statusCode == 403 || e.statusCode == 404) {
        return null;
      }
      rethrow;
    }
  }
}
