import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/ft_card.dart';

/// Rounded Instagram-inspired bottom message composer.
class MessageComposer extends StatefulWidget {
  const MessageComposer({
    super.key,
    required this.controller,
    required this.isSending,
    required this.onSend,
    this.errorMessage,
  });

  final TextEditingController controller;
  final bool isSending;
  final VoidCallback onSend;
  final String? errorMessage;

  @override
  State<MessageComposer> createState() => _MessageComposerState();
}

class _MessageComposerState extends State<MessageComposer> {
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant MessageComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
      _hasText = widget.controller.text.trim().isNotEmpty;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    final next = widget.controller.text.trim().isNotEmpty;
    if (next != _hasText) {
      setState(() => _hasText = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Container(
      color: colors.background,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.errorMessage != null) ...[
            FtBanner(message: widget.errorMessage!),
            const SizedBox(height: AppSpacing.xs),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: colors.secondaryBackground,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: widget.controller,
                    enabled: !widget.isSending,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => widget.onSend(),
                    style: AppTypography.bodyLarge(color: colors.primaryText),
                    decoration: InputDecoration(
                      hintText: 'Message...',
                      hintStyle: AppTypography.bodyLarge(
                        color: colors.secondaryText,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 140),
                    opacity: _hasText || widget.isSending ? 1.0 : 0.45,
                    child: SizedBox(
                      height: 38,
                      width: 38,
                      child: FilledButton(
                        onPressed: widget.isSending ? null : widget.onSend,
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.primaryButton,
                          foregroundColor: colors.primaryButtonText,
                          padding: EdgeInsets.zero,
                          shape: const CircleBorder(),
                          elevation: 0,
                        ),
                        child: widget.isSending
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    colors.primaryButtonText,
                                  ),
                                ),
                              )
                            : const Icon(Icons.arrow_upward_rounded, size: 19),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
