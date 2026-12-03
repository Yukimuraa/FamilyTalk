import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../core/constants/app_languages.dart';
import '../core/services/api_client.dart';
import '../core/services/theme_storage.dart';
import '../features/authentication/data/auth_repository.dart';
import '../features/conversations/data/assistant_models.dart';
import '../features/conversations/data/conversation_models.dart';
import '../features/conversations/data/conversation_repository.dart';
import '../features/conversations/data/voice_player_service.dart';
import '../features/conversations/data/voice_recorder_service.dart';
import '../features/family_groups/data/family_group_models.dart';
import '../features/family_groups/data/family_group_repository.dart';

/// Root application state coordinating auth, theme, language, groups, and conversations.
class AppState extends ChangeNotifier {
  AppState({
    AuthRepository? authRepository,
    FamilyGroupRepository? familyGroupRepository,
    ConversationRepository? conversationRepository,
    ThemeStorage? themeStorage,
    VoiceRecorderService Function()? recorderFactory,
    VoicePlayerService Function()? playerFactory,
  })  : _authRepository = authRepository ?? AuthRepository(),
        _familyGroupRepository =
            familyGroupRepository ?? FamilyGroupRepository(),
        _conversationRepository =
            conversationRepository ?? ConversationRepository(),
        _themeStorage = themeStorage ?? SharedPrefsThemeStorage(),
        _recorderFactory =
            recorderFactory ?? (() => RecordVoiceRecorderService()),
        _playerFactory =
            playerFactory ?? createPlatformVoicePlayer;

  final AuthRepository _authRepository;
  final FamilyGroupRepository _familyGroupRepository;
  final ConversationRepository _conversationRepository;
  final ThemeStorage _themeStorage;
  final VoiceRecorderService Function() _recorderFactory;
  final VoicePlayerService Function() _playerFactory;

  VoiceRecorderService createVoiceRecorder() => _recorderFactory();
  VoicePlayerService createVoicePlayer() => _playerFactory();

  AuthSession? _session;
  AppLanguage _selectedLanguage = AppLanguage.english;
  ThemeMode _themeMode = ThemeMode.system;
  bool _isBusy = false;
  bool _sessionExpired = false;

  List<ConversationSummary> _conversations = const [];
  bool _isLoadingConversations = false;
  String? _conversationsError;

  AuthSession? get session => _session;
  bool get isAuthenticated => _session != null && _session!.token.isNotEmpty;
  AppLanguage get selectedLanguage => _selectedLanguage;
  ThemeMode get themeMode => _themeMode;
  bool get isBusy => _isBusy;
  bool get sessionExpired => _sessionExpired;
  String get userName => _session?.name ?? 'Family Member';
  String get userEmail => _session?.email ?? '';
  int get currentUserId => _session?.userId ?? 0;

  List<ConversationSummary> get conversations => _conversations;
  bool get isLoadingConversations => _isLoadingConversations;
  String? get conversationsError => _conversationsError;

  Future<void> loadSavedTheme() async {
    final saved = await _themeStorage.loadThemeMode();
    if (_themeMode != saved) {
      _themeMode = saved;
      notifyListeners();
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    await _themeStorage.saveThemeMode(mode);
  }

  Future<void> signIn({
    required String email,
    required String password,
    bool rememberMe = false,
  }) async {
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
      _conversations = const [];
      _conversationsError = null;
      notifyListeners();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    _setBusy(true);
    try {
      final result = await _authRepository.register(
        name: name,
        email: email,
        password: password,
        passwordConfirmation: passwordConfirmation,
        preferredLanguage: _selectedLanguage,
      );
      _session = result;
      _sessionExpired = false;
      _selectedLanguage = result.preferredLanguage;
      _conversations = const [];
      _conversationsError = null;
      notifyListeners();
    } finally {
      _setBusy(false);
    }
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
      _session = AuthSession(
        token: currentSession.token,
        userId: currentSession.userId,
        name: currentSession.name,
        email: currentSession.email,
        preferredLanguage: updated,
      );
      notifyListeners();
    } on ApiException catch (e) {
      _handleAuthExpiration(e);
      rethrow;
    } finally {
      _setBusy(false);
    }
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
      return await _familyGroupRepository.getGroupDetails(
        token: token,
        groupId: groupId,
      );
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

  Future<void> signOut() async {
    final token = _session?.token;
    _setBusy(true);
    try {
      if (token != null && token.isNotEmpty) {
        await _authRepository.logout(token: token);
      }
    } finally {
      _clearSession();
      _setBusy(false);
    }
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
    _conversations = const [];
    _conversationsError = null;
    notifyListeners();
  }

  void _setBusy(bool value) {
    if (_isBusy == value) return;
    _isBusy = value;
    notifyListeners();
  }
}
