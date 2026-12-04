import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../data/conversation_models.dart';

/// Compact reaction pills displayed below a text or voice message bubble.
class MessageReactionsRow extends StatelessWidget {
  const MessageReactionsRow({
    super.key,
    required this.reactions,
    required this.isMe,
    this.onTapReaction,
  });

  final List<MessageReactionSummary> reactions;
  final bool isMe;
  final ValueChanged<String>? onTapReaction;

  @override
  Widget build(BuildContext context) {
    if (reactions.isEmpty) return const SizedBox.shrink();
    final colors = context.ftColors;

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        alignment: isMe ? WrapAlignment.end : WrapAlignment.start,
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final item in reactions)
            Material(
              color: item.reactedByMe
                  ? colors.chatAccent.withValues(alpha: 0.14)
                  : colors.secondaryBackground,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                onTap: onTapReaction != null
                    ? () => onTapReaction!(item.emoji)
                    : null,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: item.reactedByMe
                          ? colors.chatAccent
                          : colors.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.emoji,
                        style: AppTypography.emojiStyle(fontSize: 13),
                      ),
                      if (item.count > 1 || item.reactedByMe) ...[
                        const SizedBox(width: 4),
                        Text(
                          '${item.count}',
                          style: AppTypography.labelMedium(
                            color: item.reactedByMe
                                ? colors.chatAccent
                                : colors.secondaryText,
                          ).copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
