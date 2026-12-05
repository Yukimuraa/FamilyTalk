import '../../../core/constants/app_languages.dart';

enum FriendRelationshipStatus {
  none,
  friends,
  requestSent,
  incomingRequest;

  static FriendRelationshipStatus fromString(String? raw) {
    return switch (raw) {
      'friends' => FriendRelationshipStatus.friends,
      'request_sent' => FriendRelationshipStatus.requestSent,
      'incoming_request' => FriendRelationshipStatus.incomingRequest,
      _ => FriendRelationshipStatus.none,
    };
  }
}

/// Public, privacy-safe user summary returned by user search and friend requests.
class PublicUserSummary {
  const PublicUserSummary({
    required this.id,
    required this.name,
    required this.preferredLanguage,
    this.avatarUrl,
    this.relationshipStatus = FriendRelationshipStatus.none,
    this.friendRequestId,
  });

  final int id;
  final String name;
  final AppLanguage preferredLanguage;
  final String? avatarUrl;
  final FriendRelationshipStatus relationshipStatus;
  final int? friendRequestId;

  PublicUserSummary copyWith({
    FriendRelationshipStatus? relationshipStatus,
    int? friendRequestId,
  }) {
    return PublicUserSummary(
      id: id,
      name: name,
      preferredLanguage: preferredLanguage,
      avatarUrl: avatarUrl,
      relationshipStatus: relationshipStatus ?? this.relationshipStatus,
      friendRequestId: friendRequestId ?? this.friendRequestId,
    );
  }

  factory PublicUserSummary.fromJson(Map<String, dynamic> json) {
    return PublicUserSummary(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      preferredLanguage: AppLanguage.fromCode(
        json['preferred_language']?.toString(),
      ),
      avatarUrl: json['avatar_url']?.toString(),
      relationshipStatus: FriendRelationshipStatus.fromString(
        json['relationship_status']?.toString(),
      ),
      friendRequestId: (json['friend_request_id'] as num?)?.toInt(),
    );
  }
}

/// A friend request between two FamilyTalk users.
class FriendRequestItem {
  const FriendRequestItem({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.status,
    this.respondedAt,
    this.createdAt,
    this.sender,
    this.receiver,
  });

  final int id;
  final int senderId;
  final int receiverId;
  final String status;
  final DateTime? respondedAt;
  final DateTime? createdAt;
  final PublicUserSummary? sender;
  final PublicUserSummary? receiver;

  factory FriendRequestItem.fromJson(Map<String, dynamic> json) {
    final rawSender = json['sender'] as Map<String, dynamic>?;
    final rawReceiver = json['receiver'] as Map<String, dynamic>?;

    return FriendRequestItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      senderId: (json['sender_id'] as num?)?.toInt() ?? 0,
      receiverId: (json['receiver_id'] as num?)?.toInt() ?? 0,
      status: json['status']?.toString() ?? 'pending',
      respondedAt: DateTime.tryParse(json['responded_at']?.toString() ?? ''),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      sender:
          rawSender != null ? PublicUserSummary.fromJson(rawSender) : null,
      receiver:
          rawReceiver != null ? PublicUserSummary.fromJson(rawReceiver) : null,
    );
  }
}

/// Aggregated incoming requests, sent requests, and accepted friends.
class FriendRequestsOverview {
  const FriendRequestsOverview({
    required this.incoming,
    required this.sent,
    required this.friends,
  });

  final List<FriendRequestItem> incoming;
  final List<FriendRequestItem> sent;
  final List<PublicUserSummary> friends;

  factory FriendRequestsOverview.fromJson(Map<String, dynamic> json) {
    final rawIncoming = json['incoming'] as List<dynamic>? ?? const [];
    final rawSent = json['sent'] as List<dynamic>? ?? const [];
    final rawFriends = json['friends'] as List<dynamic>? ?? const [];

    return FriendRequestsOverview(
      incoming: rawIncoming
          .whereType<Map<String, dynamic>>()
          .map(FriendRequestItem.fromJson)
          .toList(),
      sent: rawSent
          .whereType<Map<String, dynamic>>()
          .map(FriendRequestItem.fromJson)
          .toList(),
      friends: rawFriends
          .whereType<Map<String, dynamic>>()
          .map(PublicUserSummary.fromJson)
          .toList(),
    );
  }
}
