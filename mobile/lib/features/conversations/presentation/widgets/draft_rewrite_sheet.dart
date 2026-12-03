import 'package:flutter/material.dart';
import '../../../../app/app_state.dart';
import '../../../../core/constants/app_languages.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/ft_card.dart';
import '../../../../core/widgets/ft_button.dart';
import '../../data/assistant_models.dart';
import 'assistant_controls.dart';

/// Bottom sheet for rewriting a composer draft into a chosen tone and language.
class DraftRewriteSheet extends StatefulWidget {
  const DraftRewriteSheet({
    super.key,
    required this.appState,
    required this.conversationId,
    required this.initialDraft,
    required this.defaultLanguage,
    required this.onUseDraft,
  });

  final AppState appState;
  final int conversationId;
  final String initialDraft;
  final AppLanguage defaultLanguage;
  final ValueChanged<String> onUseDraft;

  @override
  State<DraftRewriteSheet> createState() => _DraftRewriteSheetState();
}

class _DraftRewriteSheetState extends State<DraftRewriteSheet> {
  static const List<String> _tones = ['natural', 'friendly', 'polite'];

  String _selectedTone = 'natural';
  late AppLanguage _targetLanguage;
  bool _isLoading = false;
  String? _errorMessage;
  AssistantRewriteResult? _result;

  @override
  void initState() {
    super.initState();
    _targetLanguage = widget.defaultLanguage;
  }

  Future<void> _runRewrite() async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await widget.appState.rewriteDraft(
        conversationId: widget.conversationId,
        draft: widget.initialDraft,
        tone: _selectedTone,
        targetLanguage: _targetLanguage.code,
      );
      if (!mounted) return;
      setState(() {
        _result = res;
        _isLoading = false;
      });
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
                    Icons.auto_fix_high_rounded,
                    size: 20,
                    color: colors.chatAccent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Rewrite Draft',
                      style: AppTypography.titleMedium(
                        color: colors.primaryText,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Cancel',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close_rounded, color: colors.secondaryText),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.secondaryBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Original draft',
                      style: AppTypography.labelMedium(
                        color: colors.secondaryText,
                      ).copyWith(fontSize: 11),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.initialDraft,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyMedium(
                        color: colors.primaryText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AssistantChipRow<String>(
                label: 'Tone',
                items: _tones,
                selected: _selectedTone,
                labelFor: (t) => '${t[0].toUpperCase()}${t.substring(1)}',
                enabled: !_isLoading,
                onSelected: (tone) => setState(() => _selectedTone = tone),
              ),
              const SizedBox(height: AppSpacing.sm),
              AssistantChipRow<AppLanguage>(
                label: 'Target language',
                items: AppLanguage.values,
                selected: _targetLanguage,
                labelFor: shortLanguageLabel,
                enabled: !_isLoading,
                onSelected: (lang) => setState(() => _targetLanguage = lang),
              ),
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
                          'Rewriting...',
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
                Row(
                  children: [
                    Expanded(
                      child: FtButton(
                        label: 'Cancel',
                        variant: FtButtonVariant.secondary,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FtButton(
                        label: 'Retry',
                        onPressed: _runRewrite,
                      ),
                    ),
                  ],
                ),
              ] else if (_result != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.chatAccent),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Suggested rewrite',
                        style: AppTypography.labelMedium(
                          color: colors.chatAccent,
                        ).copyWith(fontSize: 11),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _result!.rewrittenText,
                        style: AppTypography.bodyLarge(
                          color: colors.primaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: FtButton(
                        label: 'Retry',
                        variant: FtButtonVariant.secondary,
                        onPressed: _runRewrite,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FtButton(
                        label: 'Use Draft',
                        onPressed: () {
                          widget.onUseDraft(_result!.rewrittenText);
                          Navigator.of(context).pop();
                        },
                      ),
                    ),
                  ],
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: FtButton(
                        label: 'Cancel',
                        variant: FtButtonVariant.secondary,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FtButton(
                        label: 'Rewrite',
                        onPressed: _runRewrite,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
