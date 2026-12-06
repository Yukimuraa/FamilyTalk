import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../core/constants/app_languages.dart';
import '../core/services/api_client.dart';
import '../core/services/reaction_sound_service.dart';
import '../core/services/theme_storage.dart';
import '../features/authentication/data/auth_repository.dart';
import '../features/conversations/data/assistant_models.dart';
import '../features/conversations/data/conversation_models.dart';
import '../features/conversations/data/conversation_repository.dart';
import '../features/conversations/data/voice_player_service.dart';
import '../features/conversations/data/voice_recorder_service.dart';
import '../features/family_groups/data/family_group_models.dart';
import '../features/family_groups/data/family_group_repository.dart';
import '../features/friends/data/friend_models.dart';
import '../features/friends/data/friend_repository.dart';

typedef AvatarPickerCallback
    = Future<({Uint8List bytes, String filename, String mimeType})?> Function();

typedef ChatImagePickerCallback = Future<
        ({Uint8List bytes, String filename, String? mimeType})?>
    Function(ImageSource source);

typedef PickedImageData
    = ({Uint8List bytes, String filename, String mimeType});

/// Root application state coordinating auth, theme, language, groups, and conversations.
class AppState extends ChangeNotifier {
  AppState({
    AuthRepository? authRepository,
    FamilyGroupRepository? familyGroupRepository,
    ConversationRepository? conversationRepository,
    FriendRepository? friendRepository,
    ThemeStorage? themeStorage,
    VoiceRecorderService Function()? recorderFactory,
    VoicePlayerService Function()? playerFactory,
    AvatarPickerCallback? avatarPicker,
    ChatImagePickerCallback? chatImagePicker,
    ReactionSoundPlayer? reactionSoundPlayer,
  })  : _authRepository = authRepository ?? AuthRepository(),
        _familyGroupRepository =
            familyGroupRepository ?? FamilyGroupRepository(),
        _conversationRepository =
            conversationRepository ?? ConversationRepository(),
        _friendRepository = friendRepository ?? FriendRepository(),
        _themeStorage = themeStorage ?? SharedPrefsThemeStorage(),
        _recorderFactory =
            recorderFactory ?? (() => RecordVoiceRecorderService()),
        _playerFactory =
            playerFactory ?? createPlatformVoicePlayer,
        _avatarPicker = avatarPicker,
        _chatImagePicker = chatImagePicker,
        _reactionSoundPlayer =
            reactionSoundPlayer ?? JustAudioReactionSoundPlayer();

  final AuthRepository _authRepository;
  final FamilyGroupRepository _familyGroupRepository;
  final ConversationRepository _conversationRepository;
  final FriendRepository _friendRepository;
  final ThemeStorage _themeStorage;
  final VoiceRecorderService Function() _recorderFactory;
  final VoicePlayerService Function() _playerFactory;
  final AvatarPickerCallback? _avatarPicker;
  final ChatImagePickerCallback? _chatImagePicker;
  final ReactionSoundPlayer _reactionSoundPlayer;

  VoiceRecorderService createVoiceRecorder() => _recorderFactory();
  VoicePlayerService createVoicePlayer() => _playerFactory();

  AuthSession? _session;
  AppLanguage _selectedLanguage = AppLanguage.english;
  ThemeMode _themeMode = ThemeMode.light;
  bool _reactionSoundsEnabled = true;
  bool _isBusy = false;
  bool _isSigningOut = false;
  bool _sessionExpired = false;
  Uint8List? _avatarBytes;
  bool _isLoadingAvatar = false;

  final Map<int, Uint8List> _groupAvatarCache = {};
  final Set<int> _groupAvatarMissing = {};
  final Map<int, Future<Uint8List?>> _groupAvatarInFlight = {};
  final Map<int, String> _groupNameOverrides = {};
  final Map<int, Uint8List> _messageImageCache = {};
  final Map<int, Uint8List> _userAvatarCache = {};
  final Set<int> _userAvatarMissing = {};

  List<FriendRequestItem> _incomingFriendRequests = const [];
  List<FriendRequestItem> _sentFriendRequests = const [];
  List<PublicUserSummary> _friends = const [];
  bool _isLoadingFriendRequests = false;
  String? _friendRequestsError;

  List<PublicUserSummary> _blockedUsers = const [];
  bool _isLoadingBlockedUsers = false;
  String? _blockedUsersError;

  static const Duration chatPollInterval = Duration(seconds: 3);
  static const Duration homePollInterval = Duration(seconds: 5);
  static const Duration presenceHeartbeatInterval = Duration(seconds: 30);
  static const Duration presenceRefreshInterval = Duration(seconds: 30);
  static const Duration typingThrottleInterval = Duration(seconds: 2);
  static const Color activePresenceColor = Color(0xFF22C55E);

  bool _isAppForeground = false;
  Timer? _heartbeatTimer;
  bool _isHeartbeatInFlight = false;
  bool _isPresenceFetchInFlight = false;
  bool _isUpdatingPresencePreference = false;
  Map<int, bool> _friendPresence = {};

  List<ConversationSummary> _conversations = const [];
  bool _isLoadingConversations = false;
  bool _isHomeSyncInFlight = false;
  String? _conversationsError;

  AuthSession? get session => _session;
  bool get isAuthenticated => _session != null && _session!.token.isNotEmpty;
  AppLanguage get selectedLanguage => _selectedLanguage;
  ThemeMode get themeMode => _themeMode;
  bool get reactionSoundsEnabled => _reactionSoundsEnabled;
  bool get isBusy => _isBusy;
  bool get sessionExpired => _sessionExpired;
  String get userName => _session?.name ?? 'Family Member';
  String get userEmail => _session?.email ?? '';
  String? get pendingEmail => _session?.pendingEmail;
  int get currentUserId => _session?.userId ?? 0;
  Uint8List? get avatarBytes => _avatarBytes;
  bool get hasAvatar => _session?.avatarUrl != null || _avatarBytes != null;
  bool get isLoadingAvatar => _isLoadingAvatar;

  List<ConversationSummary> get conversations => _conversations;
  bool get isLoadingConversations => _isLoadingConversations;
  String? get conversationsError => _conversationsError;
  List<FriendRequestItem> get incomingFriendRequests => _incomingFriendRequests;
  List<FriendRequestItem> get sentFriendRequests => _sentFriendRequests;
  List<PublicUserSummary> get friends => _friends;
  bool get isLoadingFriendRequests => _isLoadingFriendRequests;
  String? get friendRequestsError => _friendRequestsError;
  int get incomingFriendRequestCount => _incomingFriendRequests.length;
  List<PublicUserSummary> get blockedUsers => _blockedUsers;
  bool get isLoadingBlockedUsers => _isLoadingBlockedUsers;
  String? get blockedUsersError => _blockedUsersError;
  bool get showActiveStatus => _session?.showActiveStatus ?? true;
  bool get isUpdatingPresencePreference => _isUpdatingPresencePreference;
  bool get hasActiveHeartbeatTimer =>
      _heartbeatTimer != null && _heartbeatTimer!.isActive;

  bool isFriendActive(int userId) => _friendPresence[userId] ?? false;

  bool isKnownFriend(int userId) =>
      _friends.any((f) => f.id == userId) ||
      _friendPresence.containsKey(userId);

  Future<void> loadSavedTheme() async {
    final saved = await _themeStorage.loadThemeMode();
    final savedSounds = await _themeStorage.loadReactionSoundsEnabled();
    final normalized = saved == ThemeMode.dark ? ThemeMode.dark : ThemeMode.light;
    var changed = false;
    if (_themeMode != normalized) {
      _themeMode = normalized;
      changed = true;
    }
    if (_reactionSoundsEnabled != savedSounds) {
      _reactionSoundsEnabled = savedSounds;
      changed = true;
    }
    if (changed) {
      notifyListeners();
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final normalized = mode == ThemeMode.dark ? ThemeMode.dark : ThemeMode.light;
    if (_themeMode == normalized) return;
    _themeMode = normalized;
    notifyListeners();
    await _themeStorage.saveThemeMode(normalized);
  }

  Future<void> setReactionSoundsEnabled(bool enabled) async {
    if (_reactionSoundsEnabled == enabled) return;
    _reactionSoundsEnabled = enabled;
    notifyListeners();
    await _themeStorage.saveReactionSoundsEnabled(enabled);
  }

  Future<void> playReactionSoundIfEnabled() async {
    if (!_reactionSoundsEnabled) return;
    await _reactionSoundPlayer.playPop();
  }

  @override
  void dispose() {
    _stopHeartbeat();
    unawaited(_reactionSoundPlayer.dispose());
    super.dispose();
  }

  Future<void> signIn({
    required String email,
    required String password,
    bool rememberMe = false,
  }) async {
    _isSigningOut = false;
    _setBusy(true);
    try {
      final result = await _authRepository.login(
        email: email,
        password: password,
        rememberMe: rememberMe,
      );
      _session = result;
      _sessionExpired = false;
      _selectedLanguage = result.preferredLanguage;
      _avatarBytes = null;
      _isLoadingAvatar = false;
      _conversations = const [];
      _conversationsError = null;
      notifyListeners();
      _startHeartbeatIfEligible();
      if (result.avatarUrl != null) {
        unawaited(loadAvatar(force: true));
      }
    } finally {
      _setBusy(false);
    }
  }

  Future<String> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    _setBusy(true);
    try {
      final registeredEmail = await _authRepository.register(
        name: name,
        email: email,
        password: password,
        passwordConfirmation: passwordConfirmation,
        preferredLanguage: _selectedLanguage,
      );
      _session = null;
      _sessionExpired = false;
      return registeredEmail;
    } finally {
      _setBusy(false);
    }
  }

  Future<String> verifyEmail({
    required String id,
    required String hash,
    required String expires,
    required String signature,
  }) async {
    return _authRepository.verifyEmail(
      id: id,
      hash: hash,
      expires: expires,
      signature: signature,
    );
  }

  Future<String> resendVerificationEmail({required String email}) async {
    return _authRepository.resendVerification(email: email);
  }

  Future<bool> checkEmailVerificationStatus({required String email}) async {
    return _authRepository.checkVerificationStatus(email: email);
  }

  Future<void> selectLanguage(AppLanguage language) async {
    _selectedLanguage = language;
    notifyListeners();

    final currentSession = _session;
    if (currentSession == null || currentSession.token.isEmpty) {
      return;
    }

    _setBusy(true);
    try {
      final updated = await _authRepository.updateLanguage(
        token: currentSession.token,
        language: language,
      );
      _selectedLanguage = updated;
      _session = currentSession.copyWith(preferredLanguage: updated);
      notifyListeners();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> loadAvatar({bool force = false}) async {
    final currentSession = _session;
    if (currentSession == null ||
        currentSession.token.isEmpty ||
        currentSession.avatarUrl == null) {
      if (_avatarBytes != null) {
        _avatarBytes = null;
        notifyListeners();
      }
      return;
    }
    if (!force && (_avatarBytes != null || _isLoadingAvatar)) {
      return;
    }
    _isLoadingAvatar = true;
    try {
      _avatarBytes = await _authRepository.fetchAvatarBytes(
        token: currentSession.token,
        userId: currentSession.userId,
      );
      notifyListeners();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
    } catch (_) {
      // Keep initials fallback when avatar fails to load.
    } finally {
      _isLoadingAvatar = false;
    }
  }

  Future<void> updateProfileName(String name) async {
    final token = _requireToken();
    _setBusy(true);
    try {
      final updated = await _authRepository.updateProfileName(
        token: token,
        name: name,
      );
      _session = updated;
      notifyListeners();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  static const int maxAvatarBytes = 5 * 1024 * 1024;
  static const int maxChatImageBytes = 10 * 1024 * 1024;

  Future<PickedImageData?> pickImage(
    ImageSource source, {
    int maxBytes = maxChatImageBytes,
    String sizeErrorMessage = 'Images must be 10 MB or smaller.',
    String defaultBaseName = 'photo',
  }) async {
    Uint8List bytes;
    String rawFilename;
    String? rawMimeType;

    final customPicker = _chatImagePicker;
    if (customPicker != null) {
      final picked = await customPicker(source);
      if (picked == null) return null;
      bytes = picked.bytes;
      rawFilename = picked.filename;
      rawMimeType = picked.mimeType;
    } else {
      final picker = ImagePicker();
      XFile? xFile;
      try {
        xFile = await picker.pickImage(
          source: source,
          imageQuality: 85,
          maxWidth: 1920,
        );
      } on PlatformException catch (e) {
        final code = e.code.toLowerCase();
        if (code.contains('camera') || code.contains('access_denied')) {
          throw ApiException(
            message: source == ImageSource.camera
                ? 'Camera access is unavailable or was denied. Please allow camera permission or choose a photo from gallery.'
                : 'Photo library access was denied. Please allow permission to select a photo.',
          );
        }
        throw ApiException(
          message: 'Unable to open ${source == ImageSource.camera ? 'camera' : 'photo library'}. Please try again.',
        );
      } catch (_) {
        throw ApiException(
          message: 'Unable to select a photo on this device.',
        );
      }
      if (xFile == null) return null;
      try {
        bytes = await xFile.readAsBytes();
        rawFilename = xFile.name;
        rawMimeType = xFile.mimeType;
      } catch (_) {
        throw ApiException(
          message: 'Unable to read the selected image. Please try another photo.',
        );
      }
    }

    final resolved = _resolveAvatarMetadata(
      bytes: bytes,
      rawFilename: rawFilename,
      rawMimeType: rawMimeType,
      maxBytes: maxBytes,
      sizeErrorMessage: sizeErrorMessage,
      defaultBaseName: defaultBaseName,
    );

    return (
      bytes: bytes,
      filename: resolved.filename,
      mimeType: resolved.mimeType,
    );
  }

  Future<bool> pickAndUploadAvatar() async {
    final picker = _avatarPicker;
    late final Uint8List bytes;
    late final String rawFilename;
    String? rawMimeType;

    if (picker != null) {
      final picked = await picker();
      if (picked == null) return false;
      bytes = picked.bytes;
      rawFilename = picked.filename;
      rawMimeType = picked.mimeType;
    } else {
      final imagePicker = ImagePicker();
      final XFile? xFile;
      try {
        // On Web, passing maxWidth/imageQuality triggers HTML canvas decoding
        // which can fail on WebP/certain images. Read original bytes directly on Web.
        xFile = kIsWeb
            ? await imagePicker.pickImage(source: ImageSource.gallery)
            : await imagePicker.pickImage(
                source: ImageSource.gallery,
                maxWidth: 1024,
                imageQuality: 85,
              );
      } on MissingPluginException catch (e) {
        if (kDebugMode) {
          debugPrint('[AppState] ImagePicker MissingPluginException: $e');
        }
        throw ApiException(
          message:
              'Photo picker is not initialized. Please restart the app and try again.',
        );
      } on PlatformException catch (e) {
        if (kDebugMode) {
          debugPrint(
            '[AppState] ImagePicker PlatformException (${e.code}): ${e.message}',
          );
        }
        throw ApiException(
          message:
              'Unable to access your photos. Please check permissions and try again.',
        );
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[AppState] ImagePicker pick error (${e.runtimeType}): $e');
        }
        throw ApiException(
          message: 'Unable to open photo picker. Please try again.',
        );
      }

      if (xFile == null) return false;

      try {
        bytes = await xFile.readAsBytes();
        rawFilename = xFile.name;
        rawMimeType = xFile.mimeType;
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[AppState] XFile.readAsBytes error (${e.runtimeType}): $e');
        }
        throw ApiException(
          message: 'Unable to read the selected image. Please try another photo.',
        );
      }
    }

    final resolved = _resolveAvatarMetadata(
      bytes: bytes,
      rawFilename: rawFilename,
      rawMimeType: rawMimeType,
    );

    await uploadAvatar(
      bytes: bytes,
      filename: resolved.filename,
      mimeType: resolved.mimeType,
    );
    return true;
  }

  Future<void> uploadAvatar({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
  }) async {
    final token = _requireToken();
    final resolved = _resolveAvatarMetadata(
      bytes: bytes,
      rawFilename: filename,
      rawMimeType: mimeType,
    );

    _setBusy(true);
    try {
      final updated = await _authRepository.uploadAvatar(
        token: token,
        bytes: bytes,
        filename: resolved.filename,
        mimeType: resolved.mimeType,
      );
      _session = updated;
      _avatarBytes = bytes;
      notifyListeners();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  ({String filename, String mimeType}) _resolveAvatarMetadata({
    required Uint8List bytes,
    required String rawFilename,
    String? rawMimeType,
    int maxBytes = maxAvatarBytes,
    String sizeErrorMessage = 'Profile photo must be 5 MB or smaller.',
    String defaultBaseName = 'avatar',
  }) {
    if (bytes.isEmpty) {
      throw ApiException(message: 'The selected image file is empty.');
    }
    if (bytes.length > maxBytes) {
      throw ApiException(message: sizeErrorMessage);
    }

    final detectedFromBytes = _detectImageMimeFromBytes(bytes);
    final trimmedRawMime = (rawMimeType ?? '').trim().toLowerCase();
    final normalizedRawMime =
        trimmedRawMime == 'image/jpg' ? 'image/jpeg' : trimmedRawMime;

    final mimeType = detectedFromBytes ??
        (normalizedRawMime.contains('/') &&
                normalizedRawMime != 'application/octet-stream'
            ? normalizedRawMime
            : _inferImageMimeType(rawFilename));

    if (mimeType != 'image/jpeg' &&
        mimeType != 'image/png' &&
        mimeType != 'image/webp') {
      throw ApiException(
        message: 'Unsupported image format. Please choose a JPG, PNG, or WebP photo.',
      );
    }

    final ext = switch (mimeType) {
      'image/png' => '.png',
      'image/webp' => '.webp',
      _ => '.jpg',
    };

    final baseName = rawFilename.trim();
    final lowerBase = baseName.toLowerCase();
    final hasKnownExt = lowerBase.endsWith('.jpg') ||
        lowerBase.endsWith('.jpeg') ||
        lowerBase.endsWith('.png') ||
        lowerBase.endsWith('.webp');
    final filename = baseName.isEmpty
        ? 'avatar$ext'
        : (hasKnownExt ? baseName : '$baseName$ext');

    return (filename: filename, mimeType: mimeType);
  }

  String? _detectImageMimeFromBytes(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'image/png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    return null;
  }

  Future<void> removeAvatar() async {
    final token = _requireToken();
    _setBusy(true);
    try {
      final updated = await _authRepository.deleteAvatar(token: token);
      _session = updated;
      _avatarBytes = null;
      notifyListeners();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> requestEmailChange({
    required String email,
    required String currentPassword,
  }) async {
    final token = _requireToken();
    _setBusy(true);
    try {
      final updated = await _authRepository.requestEmailChange(
        token: token,
        email: email,
        currentPassword: currentPassword,
      );
      _session = updated;
      notifyListeners();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> verifyEmailChange(String code) async {
    final token = _requireToken();
    _setBusy(true);
    try {
      final updated = await _authRepository.verifyEmailChange(
        token: token,
        code: code,
      );
      _session = updated;
      notifyListeners();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  String _inferImageMimeType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  Future<void> loadConversations() async {
    final token = _session?.token;
    if (token == null || token.isEmpty) {
      _conversations = const [];
      _conversationsError = null;
      notifyListeners();
      return;
    }

    _isLoadingConversations = true;
    _conversationsError = null;
    notifyListeners();

    try {
      _conversations = await _conversationRepository.listConversations(
        token: token,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      _conversationsError = e.message;
    } finally {
      _isLoadingConversations = false;
      notifyListeners();
    }
  }

  /// Silent background refresh for Home conversation list polling.
  /// Avoids flickering, overlapping requests, and transient error banners.
  Future<void> refreshConversationsSilently() async {
    final token = _session?.token;
    if (token == null ||
        token.isEmpty ||
        _isSigningOut ||
        _sessionExpired ||
        _isLoadingConversations ||
        _isHomeSyncInFlight) {
      return;
    }

    _isHomeSyncInFlight = true;
    try {
      final latest = await _conversationRepository.listConversations(
        token: token,
      );
      if (_session?.token != token || _isSigningOut || _sessionExpired) {
        return;
      }
      _conversations = latest;
      if (_conversationsError != null) {
        _conversationsError = null;
      }
      notifyListeners();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
    } catch (_) {
      // Transient network errors during background polling are retried next cycle.
    } finally {
      _isHomeSyncInFlight = false;
    }
  }

  Future<MessageSyncResult> syncMessages({
    required int conversationId,
    required int afterId,
    String? updatedSince,
  }) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.syncMessages(
        token: token,
        conversationId: conversationId,
        afterId: afterId,
        updatedSince: updatedSince,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<void> markConversationAsRead({
    required int conversationId,
    int? lastReadMessageId,
  }) async {
    final token = _session?.token;
    if (token == null || token.isEmpty || _isSigningOut || _sessionExpired) {
      return;
    }

    var changedLocal = false;
    _conversations = _conversations.map((c) {
      if (c.id == conversationId && c.unreadCount != 0) {
        changedLocal = true;
        return c.copyWith(unreadCount: 0);
      }
      return c;
    }).toList();
    if (changedLocal) {
      notifyListeners();
    }

    try {
      await _conversationRepository.markConversationAsRead(
        token: token,
        conversationId: conversationId,
        lastReadMessageId: lastReadMessageId,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
    } catch (_) {
      // Non-blocking: read cursor will reconcile on next conversation open/poll.
    }
  }

  Future<void> sendTypingStatus({
    required int conversationId,
    required bool isTyping,
  }) async {
    final token = _session?.token;
    if (token == null || token.isEmpty || _isSigningOut || _sessionExpired) {
      return;
    }

    try {
      await _conversationRepository.sendTypingStatus(
        token: token,
        conversationId: conversationId,
        isTyping: isTyping,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
    } catch (_) {
      // Silent on transient network failures so messaging is never interrupted.
    }
  }

  Future<List<TypingParticipant>> fetchTypingParticipants({
    required int conversationId,
  }) async {
    final token = _session?.token;
    if (token == null || token.isEmpty || _isSigningOut || _sessionExpired) {
      return const [];
    }

    try {
      return await _conversationRepository.getTypingParticipants(
        token: token,
        conversationId: conversationId,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      return const [];
    } catch (_) {
      return const [];
    }
  }

  Future<FamilyGroup> createFamilyGroup({required String name}) async {
    final token = _requireToken();
    _setBusy(true);
    try {
      final group = await _familyGroupRepository.createGroup(
        token: token,
        name: name,
      );
      await loadConversations();
      return group;
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  Future<FamilyGroup> joinFamilyGroup({required String invitationCode}) async {
    final token = _requireToken();
    _setBusy(true);
    try {
      final group = await _familyGroupRepository.joinGroup(
        token: token,
        invitationCode: invitationCode,
      );
      await loadConversations();
      return group;
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    } finally {
      _setBusy(false);
    }
  }

  Future<FamilyGroup> fetchFamilyGroupDetails(int groupId) async {
    final token = _requireToken();
    try {
      final group = await _familyGroupRepository.getGroupDetails(
        token: token,
        groupId: groupId,
      );
      _groupNameOverrides[group.id] = group.name;
      if (group.avatarUrl == null) {
        _groupAvatarCache.remove(group.id);
        _groupAvatarMissing.add(group.id);
      } else {
        _groupAvatarMissing.remove(group.id);
      }
      return group;
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Uint8List? cachedGroupAvatarBytes(int groupId) => _groupAvatarCache[groupId];

  String? groupNameOverride(int groupId) => _groupNameOverrides[groupId];

  Future<Uint8List?> fetchGroupAvatarBytes(
    int groupId, {
    bool force = false,
  }) async {
    if (!force) {
      final cached = _groupAvatarCache[groupId];
      if (cached != null) return cached;
      if (_groupAvatarMissing.contains(groupId)) return null;
      final existingFuture = _groupAvatarInFlight[groupId];
      if (existingFuture != null) return existingFuture;
    }

    final token = _session?.token;
    if (token == null || token.isEmpty) return null;

    final future = () async {
      try {
        final bytes = await _familyGroupRepository.fetchGroupAvatarBytes(
          token: token,
          groupId: groupId,
        );
        _groupAvatarCache[groupId] = bytes;
        _groupAvatarMissing.remove(groupId);
        notifyListeners();
        return bytes;
      } on ApiException catch (e) {
        if (e.statusCode == 404) {
          _groupAvatarMissing.add(groupId);
          _groupAvatarCache.remove(groupId);
        }
        _handleAuthExpiration(e);
        return null;
      } catch (_) {
        return null;
      } finally {
        _groupAvatarInFlight.remove(groupId);
      }
    }();

    _groupAvatarInFlight[groupId] = future;
    return future;
  }

  Future<FamilyGroup> updateFamilyGroupProfile({
    required int groupId,
    required String name,
  }) async {
    final token = _requireToken();
    try {
      final updated = await _familyGroupRepository.updateGroupProfile(
        token: token,
        groupId: groupId,
        name: name,
      );
      _groupNameOverrides[groupId] = updated.name;
      _conversations = _conversations.map((c) {
        if (c.familyGroupId != groupId) return c;
        return ConversationSummary(
          id: c.id,
          name: updated.name,
          familyGroupId: c.familyGroupId,
          familyGroupName: updated.name,
          familyGroupAvatarUrl: updated.avatarUrl ?? c.familyGroupAvatarUrl,
          membersCount: c.membersCount,
          pinnedMessagesCount: c.pinnedMessagesCount,
          lastMessageAt: c.lastMessageAt,
          createdAt: c.createdAt,
          latestMessage: c.latestMessage,
        );
      }).toList();
      notifyListeners();
      return updated;
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<FamilyGroup> uploadFamilyGroupAvatar({
    required int groupId,
    required Uint8List bytes,
    required String filename,
    required String mimeType,
  }) async {
    final token = _requireToken();
    final resolved = _resolveAvatarMetadata(
      bytes: bytes,
      rawFilename: filename,
      rawMimeType: mimeType,
      maxBytes: maxAvatarBytes,
      sizeErrorMessage: 'Group photo must be 5 MB or smaller.',
      defaultBaseName: 'group-avatar',
    );
    try {
      final updated = await _familyGroupRepository.uploadGroupAvatar(
        token: token,
        groupId: groupId,
        bytes: bytes,
        filename: resolved.filename,
        mimeType: resolved.mimeType,
      );
      _groupAvatarCache[groupId] = bytes;
      _groupAvatarMissing.remove(groupId);
      _groupNameOverrides[groupId] = updated.name;
      _conversations = _conversations.map((c) {
        if (c.familyGroupId != groupId) return c;
        return ConversationSummary(
          id: c.id,
          name: updated.name,
          familyGroupId: c.familyGroupId,
          familyGroupName: updated.name,
          familyGroupAvatarUrl: updated.avatarUrl,
          membersCount: c.membersCount,
          pinnedMessagesCount: c.pinnedMessagesCount,
          lastMessageAt: c.lastMessageAt,
          createdAt: c.createdAt,
          latestMessage: c.latestMessage,
        );
      }).toList();
      notifyListeners();
      return updated;
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<FamilyGroup> deleteFamilyGroupAvatar({required int groupId}) async {
    final token = _requireToken();
    try {
      final updated = await _familyGroupRepository.deleteGroupAvatar(
        token: token,
        groupId: groupId,
      );
      _groupAvatarCache.remove(groupId);
      _groupAvatarMissing.add(groupId);
      _conversations = _conversations.map((c) {
        if (c.familyGroupId != groupId) return c;
        return ConversationSummary(
          id: c.id,
          name: updated.name,
          familyGroupId: c.familyGroupId,
          familyGroupName: updated.name,
          familyGroupAvatarUrl: null,
          membersCount: c.membersCount,
          pinnedMessagesCount: c.pinnedMessagesCount,
          lastMessageAt: c.lastMessageAt,
          createdAt: c.createdAt,
          latestMessage: c.latestMessage,
        );
      }).toList();
      notifyListeners();
      return updated;
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<MessagePage> fetchMessages({
    required int conversationId,
    int page = 1,
    int perPage = 30,
  }) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.getMessages(
        token: token,
        conversationId: conversationId,
        page: page,
        perPage: perPage,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<ChatMessage> sendMessage({
    required int conversationId,
    required String body,
    int? replyToMessageId,
  }) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.sendMessage(
        token: token,
        conversationId: conversationId,
        body: body,
        replyToMessageId: replyToMessageId,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<ChatMessage> sendVoiceMessage({
    required int conversationId,
    required Uint8List audioBytes,
    required String mimeType,
    required int durationMs,
    int? replyToMessageId,
  }) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.sendVoiceMessage(
        token: token,
        conversationId: conversationId,
        audioBytes: audioBytes,
        mimeType: mimeType,
        durationMs: durationMs,
        replyToMessageId: replyToMessageId,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<ChatMessage> sendImageMessage({
    required int conversationId,
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    int? replyToMessageId,
  }) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.sendImageMessage(
        token: token,
        conversationId: conversationId,
        imageBytes: bytes,
        filename: filename,
        mimeType: mimeType,
        replyToMessageId: replyToMessageId,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<Uint8List?> fetchMessageImageBytes(
    int messageId, {
    bool force = false,
  }) async {
    if (!force) {
      final cached = _messageImageCache[messageId];
      if (cached != null) return cached;
    }
    final token = _requireToken();
    try {
      final bytes = await _conversationRepository.fetchMessageImageBytes(
        token: token,
        messageId: messageId,
      );
      _messageImageCache[messageId] = bytes;
      return bytes;
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<ChatMessage> pinMessage(int messageId) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.pinMessage(
        token: token,
        messageId: messageId,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<ChatMessage> unpinMessage(int messageId) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.unpinMessage(
        token: token,
        messageId: messageId,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<void> deleteMessageForMe(int messageId) async {
    final token = _requireToken();
    try {
      await _conversationRepository.deleteMessageForMe(
        token: token,
        messageId: messageId,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<ChatMessage> unsendMessage(int messageId) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.unsendMessage(
        token: token,
        messageId: messageId,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<ChatMessage> forwardMessage({
    required int messageId,
    required int destinationConversationId,
  }) async {
    final token = _requireToken();
    try {
      final forwarded = await _conversationRepository.forwardMessage(
        token: token,
        messageId: messageId,
        destinationConversationId: destinationConversationId,
      );
      await loadConversations();
      return forwarded;
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<MessageReportResult> reportMessage({
    required int messageId,
    required String reason,
    String? details,
  }) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.reportMessage(
        token: token,
        messageId: messageId,
        reason: reason,
        details: details,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<MessageReminderResult> createReminder({
    required int messageId,
    required DateTime remindAt,
    String? note,
  }) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.createReminder(
        token: token,
        messageId: messageId,
        remindAt: remindAt,
        note: note,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<ChatMessage> toggleReaction({
    required int messageId,
    required String emoji,
  }) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.toggleReaction(
        token: token,
        messageId: messageId,
        emoji: emoji,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<Uint8List> fetchAudioBytes(String audioUrl) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.fetchAudioBytes(
        token: token,
        audioUrl: audioUrl,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<ChatMessage> retryVoiceProcessing(int messageId) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.retryVoiceProcessing(
        token: token,
        messageId: messageId,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<AssistantExplainResult> explainMessage({
    required int messageId,
    String mode = 'simpler',
    required String targetLanguage,
  }) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.explainMessage(
        token: token,
        messageId: messageId,
        mode: mode,
        targetLanguage: targetLanguage,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<AssistantSuggestRepliesResult> suggestReplies({
    required int messageId,
    required String targetLanguage,
    String tone = 'warm',
  }) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.suggestReplies(
        token: token,
        messageId: messageId,
        targetLanguage: targetLanguage,
        tone: tone,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<AssistantRewriteResult> rewriteDraft({
    required int conversationId,
    required String draft,
    String tone = 'natural',
    required String targetLanguage,
  }) async {
    final token = _requireToken();
    try {
      return await _conversationRepository.rewriteDraft(
        token: token,
        conversationId: conversationId,
        draft: draft,
        tone: tone,
        targetLanguage: targetLanguage,
      );
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<String> requestPasswordReset({required String email}) async {
    return _authRepository.requestPasswordReset(email: email);
  }

  Future<String> resetPassword({
    required String email,
    required String token,
    required String password,
    required String passwordConfirmation,
  }) async {
    final message = await _authRepository.resetPassword(
      email: email,
      token: token,
      password: password,
      passwordConfirmation: passwordConfirmation,
    );
    // Backend revokes all Sanctum tokens on reset; clear any active local session
    // so stale credentials are never retained.
    if (isAuthenticated) {
      _sessionExpired = false;
      _clearSession();
    }
    return message;
  }

  Future<bool> signOut() async {
    if (_isSigningOut) return true;
    _isSigningOut = true;

    final token = _session?.token;
    var revokedOnServer = true;
    _setBusy(true);
    try {
      if (token != null && token.isNotEmpty) {
        await _friendRepository.sendOffline(token: token).catchError((_) {});
        await _authRepository.logout(token: token);
      }
    } on ApiException catch (e) {
      // 401 means the token is already expired/revoked on the backend.
      if (e.statusCode != 401) {
        revokedOnServer = false;
      }
    } catch (_) {
      revokedOnServer = false;
    } finally {
      _sessionExpired = false;
      _clearSession();
      _setBusy(false);
      _isSigningOut = false;
    }
    return revokedOnServer;
  }

  void clearSessionExpiredFlag() {
    if (_sessionExpired) {
      _sessionExpired = false;
      notifyListeners();
    }
  }

  String _requireToken() {
    final token = _session?.token;
    if (token == null || token.isEmpty) {
      throw ApiException(
        message: 'Your session has ended. Please sign in again.',
        statusCode: 401,
      );
    }
    return token;
  }

  void _handleAuthExpiration(ApiException e) {
    if (e.statusCode == 401) {
      _sessionExpired = true;
      _clearSession();
    }
  }

  void _clearSession() {
    _session = null;
    _avatarBytes = null;
    _isLoadingAvatar = false;
    _groupAvatarCache.clear();
    _groupAvatarMissing.clear();
    _groupAvatarInFlight.clear();
    _groupNameOverrides.clear();
    _messageImageCache.clear();
    _conversations = const [];
    _isHomeSyncInFlight = false;
    _conversationsError = null;
    _incomingFriendRequests = const [];
    _sentFriendRequests = const [];
    _friends = const [];
    _isLoadingFriendRequests = false;
    _friendRequestsError = null;
    _blockedUsers = const [];
    _isLoadingBlockedUsers = false;
    _blockedUsersError = null;
    _stopHeartbeat();
    _friendPresence = {};
    _isHeartbeatInFlight = false;
    _isPresenceFetchInFlight = false;
    _isUpdatingPresencePreference = false;
    _userAvatarCache.clear();
    _userAvatarMissing.clear();
    notifyListeners();
  }

  Future<void> loadFriendRequests() async {
    final token = _session?.token;
    if (token == null || token.isEmpty) {
      _incomingFriendRequests = const [];
      _sentFriendRequests = const [];
      _friends = const [];
      _friendRequestsError = null;
      notifyListeners();
      return;
    }

    _isLoadingFriendRequests = true;
    _friendRequestsError = null;
    notifyListeners();

    try {
      final overview = await _friendRepository.getFriendRequests(token: token);
      _incomingFriendRequests = overview.incoming;
      _sentFriendRequests = overview.sent;
      _friends = overview.friends;
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      _friendRequestsError = e.message;
    } catch (_) {
      _friendRequestsError = 'Unable to load friend requests right now.';
    } finally {
      _isLoadingFriendRequests = false;
      notifyListeners();
    }
  }

  Future<List<PublicUserSummary>> searchUsers(String query) async {
    final token = _requireToken();
    try {
      return await _friendRepository.searchUsers(token: token, query: query);
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<FriendRequestItem> sendFriendRequest(int receiverId) async {
    final token = _requireToken();
    try {
      final created = await _friendRepository.sendFriendRequest(
        token: token,
        receiverId: receiverId,
      );
      await loadFriendRequests();
      return created;
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<void> acceptFriendRequest(int requestId) async {
    final token = _requireToken();
    try {
      await _friendRepository.acceptFriendRequest(
        token: token,
        requestId: requestId,
      );
      await loadFriendRequests();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<void> declineFriendRequest(int requestId) async {
    final token = _requireToken();
    try {
      await _friendRepository.declineFriendRequest(
        token: token,
        requestId: requestId,
      );
      await loadFriendRequests();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<void> cancelFriendRequest(int requestId) async {
    final token = _requireToken();
    try {
      await _friendRepository.cancelFriendRequest(
        token: token,
        requestId: requestId,
      );
      await loadFriendRequests();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<void> removeFriend(int userId) async {
    final token = _requireToken();
    try {
      await _friendRepository.removeFriend(token: token, userId: userId);
      await loadFriendRequests();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<void> loadBlockedUsers() async {
    final token = _session?.token;
    if (token == null || token.isEmpty) {
      _blockedUsers = const [];
      _blockedUsersError = null;
      notifyListeners();
      return;
    }

    _isLoadingBlockedUsers = true;
    _blockedUsersError = null;
    notifyListeners();

    try {
      _blockedUsers = await _friendRepository.getBlockedUsers(token: token);
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      _blockedUsersError = e.message;
    } catch (_) {
      _blockedUsersError = 'Unable to load blocked users right now.';
    } finally {
      _isLoadingBlockedUsers = false;
      notifyListeners();
    }
  }

  Future<void> blockUser(int userId) async {
    final token = _requireToken();
    try {
      await _friendRepository.blockUser(token: token, userId: userId);
      await Future.wait([
        loadFriendRequests(),
        loadBlockedUsers(),
      ]);
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  Future<void> unblockUser(int userId) async {
    final token = _requireToken();
    try {
      await _friendRepository.unblockUser(token: token, userId: userId);
      await loadBlockedUsers();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    }
  }

  void setAppForeground(bool isForeground) {
    if (_isAppForeground == isForeground) return;
    _isAppForeground = isForeground;

    if (isForeground) {
      _startHeartbeatIfEligible();
    } else {
      _stopHeartbeat();
      final token = _session?.token;
      if (token != null &&
          token.isNotEmpty &&
          !_isSigningOut &&
          !_sessionExpired) {
        unawaited(
          _friendRepository.sendOffline(token: token).catchError((_) {}),
        );
      }
    }
  }

  void _startHeartbeatIfEligible() {
    if (!isAuthenticated ||
        !_isAppForeground ||
        _isSigningOut ||
        _sessionExpired) {
      _stopHeartbeat();
      return;
    }
    if (_heartbeatTimer != null && _heartbeatTimer!.isActive) {
      return;
    }
    unawaited(sendPresenceHeartbeat());
    _heartbeatTimer = Timer.periodic(
      presenceHeartbeatInterval,
      (_) => sendPresenceHeartbeat(),
    );
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  Future<void> sendPresenceHeartbeat() async {
    final token = _session?.token;
    if (token == null ||
        token.isEmpty ||
        !_isAppForeground ||
        _isSigningOut ||
        _sessionExpired ||
        _isHeartbeatInFlight) {
      return;
    }

    _isHeartbeatInFlight = true;
    try {
      await _friendRepository.sendHeartbeat(token: token);
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
    } catch (_) {
      // Non-blocking: transient network errors will retry on next heartbeat tick.
    } finally {
      _isHeartbeatInFlight = false;
    }
  }

  Future<void> refreshFriendsPresence() async {
    final token = _session?.token;
    if (token == null ||
        token.isEmpty ||
        _isSigningOut ||
        _sessionExpired ||
        _isPresenceFetchInFlight) {
      return;
    }

    _isPresenceFetchInFlight = true;
    try {
      final latest = await _friendRepository.fetchFriendsPresence(token: token);
      if (_session?.token != token || _isSigningOut || _sessionExpired) {
        return;
      }
      _friendPresence = latest;
      notifyListeners();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
    } catch (_) {
      // Transient presence fetch errors should not disrupt messaging.
    } finally {
      _isPresenceFetchInFlight = false;
    }
  }

  Future<void> setShowActiveStatus(bool enabled) async {
    final current = _session;
    if (current == null) {
      _requireToken();
      return;
    }
    if (_isUpdatingPresencePreference || current.showActiveStatus == enabled) {
      return;
    }

    final previous = current.showActiveStatus;
    _session = current.copyWith(showActiveStatus: enabled);
    _isUpdatingPresencePreference = true;
    notifyListeners();

    try {
      final confirmed = await _friendRepository.updatePresencePreference(
        token: current.token,
        showActiveStatus: enabled,
      );
      if (_session?.token == current.token) {
        _session = _session?.copyWith(showActiveStatus: confirmed);
      }
      if (confirmed && _isAppForeground) {
        unawaited(sendPresenceHeartbeat());
      }
    } on ApiException catch (e) {
      if (_session?.token == current.token) {
        _session = _session?.copyWith(showActiveStatus: previous);
      }
      _handleAuthExpiration(e);
      rethrow;
    } catch (_) {
      if (_session?.token == current.token) {
        _session = _session?.copyWith(showActiveStatus: previous);
      }
      rethrow;
    } finally {
      _isUpdatingPresencePreference = false;
      notifyListeners();
    }
  }

  Uint8List? cachedUserAvatarBytes(int userId) => _userAvatarCache[userId];

  Future<Uint8List?> fetchUserAvatarBytes(int userId) async {
    if (_userAvatarCache.containsKey(userId)) return _userAvatarCache[userId];
    if (_userAvatarMissing.contains(userId)) return null;
    final token = _session?.token;
    if (token == null || token.isEmpty) return null;

    try {
      final bytes = await _friendRepository.fetchUserAvatarBytes(
        token: token,
        userId: userId,
      );
      if (bytes != null) {
        _userAvatarCache[userId] = bytes;
        notifyListeners();
      } else {
        _userAvatarMissing.add(userId);
      }
      return bytes;
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      return null;
    } catch (_) {
      return null;
    }
  }

  void _setBusy(bool value) {
    if (_isBusy == value) return;
    _isBusy = value;
    notifyListeners();
  }
}
