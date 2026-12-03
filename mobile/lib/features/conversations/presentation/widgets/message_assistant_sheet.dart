import 'package:flutter/material.dart';
import '../../../../app/app_state.dart';
import '../../../../core/constants/app_languages.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/ft_card.dart';
import '../../../../core/widgets/ft_button.dart';
import '../../data/assistant_models.dart';
import '../../data/conversation_models.dart';
import 'assistant_controls.dart';

enum _AssistantAction { simpler, slang, suggest }

/// Bottom sheet for explaining a message, breaking down slang/expressions,
/// or generating reply suggestions without auto-sending.
class MessageAssistantSheet extends StatefulWidget {
  const MessageAssistantSheet({
    super.key,
    required this.appState,
    required this.message,
    required this.defaultExplainLanguage,
    required this.defaultReplyLanguage,
    required this.onSelectSuggestion,
  });

  final AppState appState;
  final ChatMessage message;
  final AppLanguage defaultExplainLanguage;
  final AppLanguage defaultReplyLanguage;
  final ValueChanged<String> onSelectSuggestion;

  @override
  State<MessageAssistantSheet> createState() => _MessageAssistantSheetState();
}

class _MessageAssistantSheetState extends State<MessageAssistantSheet> {
  static const List<String> _replyTones = ['warm', 'polite', 'casual'];

  _AssistantAction? _activeAction;
  late AppLanguage _targetLanguage;
  bool _userOverrodeLanguage = false;
  String _replyTone = 'warm';

  bool _isLoading = false;
  String? _errorMessage;
  AssistantExplainResult? _explainResult;
  AssistantSuggestRepliesResult? _suggestResult;

  bool get _isVoiceTranscriptUnavailable {
    if (!widget.message.isVoice) return false;
    final transcript = (widget.message.transcript ?? '').trim();
    return widget.message.processingStatus != VoiceProcessingStatus.completed ||
        transcript.isEmpty;
  }

  String get _sourcePreviewText {
    if (widget.message.isVoice) {
      return (widget.message.transcript ?? '').trim();
    }
    return widget.message.body.trim();
  }

  @override
  void initState() {
    super.initState();
    _targetLanguage = widget.defaultExplainLanguage;
  }

  Future<void> _runAction(_AssistantAction action) async {
    if (_isLoading || _isVoiceTranscriptUnavailable) return;

    if (!_userOverrodeLanguage) {
      _targetLanguage = action == _AssistantAction.suggest
          ? widget.defaultReplyLanguage
          : widget.defaultExplainLanguage;
    }

    setState(() {
      _activeAction = action;
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (action == _AssistantAction.suggest) {
        final res = await widget.appState.suggestReplies(
          messageId: widget.message.id,
          targetLanguage: _targetLanguage.code,
          tone: _replyTone,
        );
        if (!mounted) return;
        setState(() {
          _suggestResult = res;
          _explainResult = null;
          _isLoading = false;
        });
      } else {
        final mode = action == _AssistantAction.slang ? 'slang' : 'simpler';
        final res = await widget.appState.explainMessage(
          messageId: widget.message.id,
          mode: mode,
          targetLanguage: _targetLanguage.code,
        );
        if (!mounted) return;
        setState(() {
          _explainResult = res;
          _suggestResult = null;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = formatAssistantError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final preview = _sourcePreviewText;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.md + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Icon(
                    Icons.auto_awesome_outlined,
                    size: 20,
                    color: colors.chatAccent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Conversation Assistant',
                      style: AppTypography.titleMedium(
                        color: colors.primaryText,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close_rounded, color: colors.secondaryText),
                  ),
                ],
              ),
              if (preview.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.secondaryBackground,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.border),
                  ),
                  child: Text(
                    preview,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMedium(
                      color: colors.secondaryText,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              if (_isVoiceTranscriptUnavailable)
                const FtBanner(
                  message:
                      'Voice transcript is not ready yet. Wait for transcription to finish before using AI assistance.',
                )
              else ...[
                AssistantChipRow<AppLanguage>(
                  label: 'Target language',
                  items: AppLanguage.values,
                  selected: _targetLanguage,
                  labelFor: shortLanguageLabel,
                  enabled: !_isLoading,
                  onSelected: (lang) {
                    setState(() {
                      _targetLanguage = lang;
                      _userOverrodeLanguage = true;
                    });
                    if (_activeAction != null) {
                      _runAction(_activeAction!);
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    _ActionPill(
                      icon: Icons.lightbulb_outline_rounded,
                      label: 'Explain simply',
                      selected: _activeAction == _AssistantAction.simpler,
                      enabled: !_isLoading,
                      onTap: () => _runAction(_AssistantAction.simpler),
                    ),
                    _ActionPill(
                      icon: Icons.translate_rounded,
                      label: 'Explain slang',
                      selected: _activeAction == _AssistantAction.slang,
                      enabled: !_isLoading,
                      onTap: () => _runAction(_AssistantAction.slang),
                    ),
                    _ActionPill(
                      icon: Icons.reply_rounded,
                      label: 'Suggest replies',
                      selected: _activeAction == _AssistantAction.suggest,
                      enabled: !_isLoading,
                      onTap: () => _runAction(_AssistantAction.suggest),
                    ),
                  ],
                ),
                if (_activeAction == _AssistantAction.suggest) ...[
                  const SizedBox(height: AppSpacing.sm),
                  AssistantChipRow<String>(
                    label: 'Reply tone',
                    items: _replyTones,
                    selected: _replyTone,
                    labelFor: (t) => '${t[0].toUpperCase()}${t.substring(1)}',
                    enabled: !_isLoading,
                    onSelected: (tone) {
                      setState(() => _replyTone = tone);
                      _runAction(_AssistantAction.suggest);
                    },
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                if (_isLoading)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.chatAccent,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Thinking...',
                            style: AppTypography.bodyMedium(
                              color: colors.secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_errorMessage != null) ...[
                  FtBanner(message: _errorMessage!),
                  const SizedBox(height: AppSpacing.sm),
                  FtButton(
                    label: 'Retry',
                    variant: FtButtonVariant.secondary,
                    onPressed: _activeAction == null
                        ? null
                        : () => _runAction(_activeAction!),
                  ),
                ] else if (_explainResult != null) ...[
                  _buildExplainResult(_explainResult!, colors),
                ] else if (_suggestResult != null) ...[
                  _buildSuggestResult(_suggestResult!, colors),
                ] else
                  Text(
                    'Choose an action above to get started.',
                    style: AppTypography.bodyMedium(
                      color: colors.secondaryText,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExplainResult(
    AssistantExplainResult result,
    FamilyTalkColors colors,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.secondaryBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            result.explanation.isNotEmpty
                ? result.explanation
                : 'No explanation returned.',
            style: AppTypography.bodyMedium(color: colors.primaryText),
          ),
          if (result.keyPhrases.isNotEmpty) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: colors.border),
            const SizedBox(height: 10),
            Text(
              'Key phrases',
              style: AppTypography.labelMedium(color: colors.secondaryText),
            ),
            const SizedBox(height: 6),
            for (final phrase in result.keyPhrases)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (phrase.phrase.isNotEmpty)
                      Text(
                        phrase.phrase,
                        style: AppTypography.labelLarge(
                          color: colors.primaryText,
                        ),
                      ),
                    if (phrase.meaning.isNotEmpty)
                      Text(
                        phrase.meaning,
                        style: AppTypography.bodyMedium(
                          color: colors.secondaryText,
                        ).copyWith(fontSize: 13),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildSuggestResult(
    AssistantSuggestRepliesResult result,
    FamilyTalkColors colors,
  ) {
    if (result.suggestions.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FtBanner(message: 'No reply suggestions were returned.'),
          const SizedBox(height: AppSpacing.sm),
          FtButton(
            label: 'Retry',
            variant: FtButtonVariant.secondary,
            onPressed: () => _runAction(_AssistantAction.suggest),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tap a suggestion to insert into your message box:',
          style: AppTypography.labelMedium(color: colors.secondaryText)
              .copyWith(fontSize: 11.5),
        ),
        const SizedBox(height: 8),
        for (final suggestion in result.suggestions)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () {
                widget.onSelectSuggestion(suggestion.reply);
                Navigator.of(context).pop();
              },
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.secondaryBackground,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        suggestion.reply,
                        style: AppTypography.bodyMedium(
                          color: colors.primaryText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.north_west_rounded,
                      size: 16,
                      color: colors.chatAccent,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final bg = selected ? colors.chatAccent : colors.surface;
    final fg = selected ? colors.chatAccentText : colors.primaryText;

    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? colors.chatAccent : colors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppTypography.labelMedium(color: fg).copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
