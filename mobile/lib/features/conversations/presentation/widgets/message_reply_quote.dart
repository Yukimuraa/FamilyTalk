import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../data/conversation_models.dart';

/// Compact Messenger-style reply header and quoted preview shown above a message bubble.
class MessageReplyQuote extends StatelessWidget {
  const MessageReplyQuote({
    super.key,
    required this.replyTo,
    required this.senderName,
    required this.isMe,
    required this.maxWidth,
    this.onTap,
  });

  final ReplyToPreview replyTo;
  final String senderName;
  final bool isMe;
  final double maxWidth;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final headerText = isMe
        ? 'You replied to ${replyTo.senderName}'
        : '$senderName replied to ${replyTo.senderName}';
    final isUnavailable = replyTo.isUnsent ||
        replyTo.preview == 'Original message unavailable.' ||
        replyTo.preview == 'This message was unsent.';
    final previewText = replyTo.preview.trim().isNotEmpty
        ? replyTo.preview.trim()
        : (replyTo.isVoice
            ? 'Voice message'
            : replyTo.isImage
                ? 'Photo'
                : 'Original message unavailable.');

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Column(
        crossAxisAlignment:
            isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.reply_rounded,
                  size: 12,
                  color: colors.secondaryText,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    headerText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.labelMedium(
                      color: colors.secondaryText,
                    ).copyWith(fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: isUnavailable ? null : onTap,
            child: Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: colors.secondaryBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (replyTo.isVoice && !isUnavailable) ...[
                    Icon(
                      Icons.mic_none_rounded,
                      size: 13,
                      color: colors.secondaryText,
                    ),
                    const SizedBox(width: 4),
                  ] else if (replyTo.isImage && !isUnavailable) ...[
                    Icon(
                      Icons.image_outlined,
                      size: 13,
                      color: colors.secondaryText,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      previewText,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyMedium(
                        color: colors.secondaryText,
                      ).copyWith(
                        fontSize: 12.5,
                        fontStyle:
                            isUnavailable ? FontStyle.italic : FontStyle.normal,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Subtle pinned indicator displayed next to a pinned message.
class PinnedMessageBadge extends StatelessWidget {
  const PinnedMessageBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.push_pin_rounded,
            size: 11,
            color: colors.chatAccent,
          ),
          const SizedBox(width: 3),
          Text(
            'Pinned',
            style: AppTypography.labelMedium(
              color: colors.chatAccent,
            ).copyWith(fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
