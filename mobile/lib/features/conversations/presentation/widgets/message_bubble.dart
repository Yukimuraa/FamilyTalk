import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/date_formatters.dart';
import '../../data/conversation_models.dart';

/// Instagram-inspired monochrome message bubble with grouping and theme contrast.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.showSenderName = true,
    this.showTimestamp = true,
    this.isFirstInGroup = true,
    this.isLastInGroup = true,
  });

  final ChatMessage message;
  final bool isMe;
  final bool showSenderName;
  final bool showTimestamp;
  final bool isFirstInGroup;
  final bool isLastInGroup;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final bubbleColor = isMe ? colors.sentBubble : colors.receivedBubble;
    final textColor = isMe ? colors.sentBubbleText : colors.receivedBubbleText;

    final maxBubbleWidth = MediaQuery.sizeOf(context).width * 0.76;
    final clampedWidth = maxBubbleWidth > 460 ? 460.0 : maxBubbleWidth;

    const double largeRadius = 20;
    const double smallRadius = 6;

    final borderRadius = isMe
        ? BorderRadius.only(
            topLeft: const Radius.circular(largeRadius),
            bottomLeft: const Radius.circular(largeRadius),
            topRight: Radius.circular(isFirstInGroup ? largeRadius : smallRadius),
            bottomRight:
                Radius.circular(isLastInGroup ? largeRadius : smallRadius),
          )
        : BorderRadius.only(
            topRight: const Radius.circular(largeRadius),
            bottomRight: const Radius.circular(largeRadius),
            topLeft: Radius.circular(isFirstInGroup ? largeRadius : smallRadius),
            bottomLeft:
                Radius.circular(isLastInGroup ? largeRadius : smallRadius),
          );

    return Padding(
      padding: EdgeInsets.only(bottom: isLastInGroup ? 12 : 3),
      child: Column(
        crossAxisAlignment:
            isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (!isMe && showSenderName && isFirstInGroup)
            Padding(
              padding: const EdgeInsets.only(left: 12, bottom: 4),
              child: Text(
                message.sender.name,
                style: AppTypography.labelMedium(color: colors.secondaryText),
              ),
            ),
          Align(
            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: clampedWidth),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: borderRadius,
                ),
                child: Text(
                  message.body,
                  style: AppTypography.bodyLarge(color: textColor),
                ),
              ),
            ),
          ),
          if (showTimestamp && isLastInGroup)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 10, right: 10),
              child: Text(
                DateFormatters.formatTime(message.createdAt),
                style: AppTypography.labelMedium(color: colors.secondaryText)
                    .copyWith(fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}
