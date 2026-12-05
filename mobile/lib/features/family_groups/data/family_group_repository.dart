import 'dart:typed_data';
import '../../../core/services/api_client.dart';
import 'family_group_models.dart';

/// Repository for family group creation, joining, listing, and member inspection.
class FamilyGroupRepository {
  FamilyGroupRepository({ApiClient? apiClient})
      : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  Future<List<FamilyGroup>> listGroups({required String token}) async {
    final data = await _api.get('/family-groups', token: token);
    final raw = data['family_groups'] as List<dynamic>? ?? const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(FamilyGroup.fromJson)
        .toList();
  }

  Future<FamilyGroup> createGroup({
    required String token,
    required String name,
  }) async {
    final data = await _api.post(
      '/family-groups',
      token: token,
      body: {'name': name.trim()},
    );
    return FamilyGroup.fromJson(
      data['family_group'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<FamilyGroup> joinGroup({
    required String token,
    required String invitationCode,
  }) async {
    final data = await _api.post(
      '/family-groups/join',
      token: token,
      body: {'invitation_code': invitationCode.trim().toUpperCase()},
    );
    return FamilyGroup.fromJson(
      data['family_group'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<FamilyGroup> getGroupDetails({
    required String token,
    required int groupId,
  }) async {
    final data = await _api.get('/family-groups/$groupId', token: token);
    return FamilyGroup.fromJson(
      data['family_group'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<FamilyGroup> updateGroupProfile({
    required String token,
    required int groupId,
    required String name,
  }) async {
    final data = await _api.patch(
      '/family-groups/$groupId',
      token: token,
      body: {'name': name.trim()},
    );
    return FamilyGroup.fromJson(
      data['family_group'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<FamilyGroup> uploadGroupAvatar({
    required String token,
    required int groupId,
    required Uint8List bytes,
    required String filename,
    required String mimeType,
  }) async {
    final data = await _api.postMultipart(
      '/family-groups/$groupId/avatar',
      token: token,
      fieldName: 'avatar',
      bytes: bytes,
      filename: filename,
      mimeType: mimeType,
    );
    return FamilyGroup.fromJson(
      data['family_group'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<FamilyGroup> deleteGroupAvatar({
    required String token,
    required int groupId,
  }) async {
    final data = await _api.delete('/family-groups/$groupId/avatar', token: token);
    return FamilyGroup.fromJson(
      data['family_group'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<Uint8List> fetchGroupAvatarBytes({
    required String token,
    required int groupId,
  }) {
    return _api.getBytes('/family-groups/$groupId/avatar', token: token);
  }
}
