import '../../../core/constants/app_languages.dart';

/// A member belonging to a private FamilyTalk group.
class FamilyMember {
  const FamilyMember({
    required this.id,
    required this.name,
    required this.preferredLanguage,
    required this.role,
    this.joinedAt,
  });

  final int id;
  final String name;
  final AppLanguage preferredLanguage;
  final String role;
  final DateTime? joinedAt;

  bool get isOwner => role == 'owner';
  bool get isAdmin => role == 'admin';

  factory FamilyMember.fromJson(Map<String, dynamic> json) {
    return FamilyMember(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      preferredLanguage: AppLanguage.fromCode(
        json['preferred_language']?.toString(),
      ),
      role: json['role']?.toString() ?? 'member',
      joinedAt: DateTime.tryParse(json['joined_at']?.toString() ?? ''),
    );
  }
}

/// A private family group and its associated conversation metadata.
class FamilyGroup {
  const FamilyGroup({
    required this.id,
    required this.name,
    required this.ownerId,
    required this.invitationCode,
    required this.role,
    required this.membersCount,
    this.avatarUrl,
    this.conversationId,
    this.createdAt,
    this.members = const [],
  });

  final int id;
  final String name;
  final int ownerId;
  final String invitationCode;
  final String role;
  final int membersCount;
  final String? avatarUrl;
  final int? conversationId;
  final DateTime? createdAt;
  final List<FamilyMember> members;

  bool get isOwner => role == 'owner';
  bool get isAdmin => role == 'admin';
  bool get canManageProfile => isOwner || isAdmin;

  factory FamilyGroup.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['members'] as List<dynamic>? ?? const [];
    return FamilyGroup(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      ownerId: (json['owner_id'] as num?)?.toInt() ?? 0,
      invitationCode: json['invitation_code']?.toString() ?? '',
      role: json['role']?.toString() ?? 'member',
      membersCount: (json['members_count'] as num?)?.toInt() ?? rawMembers.length,
      avatarUrl: json['avatar_url']?.toString(),
      conversationId: (json['conversation_id'] as num?)?.toInt(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      members: rawMembers
          .whereType<Map<String, dynamic>>()
          .map(FamilyMember.fromJson)
          .toList(),
    );
  }
}
