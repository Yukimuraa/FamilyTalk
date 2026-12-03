import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/date_formatters.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../data/conversation_models.dart';
import 'message_reactions_row.dart';
import 'message_reply_quote.dart';

/// Instagram/Messenger-inspired monochrome message bubble with grouping and avatar support.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.showSenderName = true,
    this.showTimestamp = false,
    this.isFirstInGroup = true,
    this.isLastInGroup = true,
    this.showAvatar = false,
    this.reserveAvatarSpace = false,
    this.onAssist,
    this.onOpenMenu,
    this.onTapReplyQuote,
    this.onTapReaction,
  });

  final ChatMessage message;
  final bool isMe;
  final bool showSenderName;
  final bool showTimestamp;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final bool showAvatar;
  final bool reserveAvatarSpace;
  final VoidCallback? onAssist;
  final ValueChanged<Offset?>? onOpenMenu;
  final VoidCallback? onTapReplyQuote;
  final ValueChanged<String>? onTapReaction;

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

    final bubbleWidget = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: onOpenMenu != null ? () => onOpenMenu!(null) : onAssist,
      onSecondaryTapDown: onOpenMenu != null
          ? (details) => onOpenMenu!(details.globalPosition)
          : null,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: clampedWidth),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 9,
          ),
          decoration: BoxDecoration(
            color: message.isUnsent ? colors.secondaryBackground : bubbleColor,
            borderRadius: borderRadius,
            border: message.isUnsent
                ? Border.all(color: colors.border)
                : null,
          ),
          child: Text(
            message.isUnsent ? 'This message was unsent.' : message.body,
            style: AppTypography.bodyLarge(
              color: message.isUnsent ? colors.secondaryText : textColor,
            ).copyWith(
              fontStyle:
                  message.isUnsent ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        ),
      ),
    );

    final assistButton = (onAssist == null || message.isUnsent)
        ? null
        : IconButton(
            onPressed: onAssist,
            tooltip: 'AI assistant',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 26, height: 26),
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.auto_awesome_outlined,
              size: 14,
              color: colors.secondaryText.withValues(alpha: 0.75),
            ),
          );

    final moreButton = onOpenMenu == null
        ? null
        : Builder(
            builder: (btnContext) => IconButton(
              onPressed: () {
                final box = btnContext.findRenderObject() as RenderBox?;
                final offset = box?.localToGlobal(box.size.center(Offset.zero));
                onOpenMenu!(offset);
              },
              tooltip: 'Message actions',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 26, height: 26),
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.more_horiz_rounded,
                size: 16,
                color: colors.secondaryText.withValues(alpha: 0.75),
              ),
            ),
          );

    final actionCluster = (assistButton == null && moreButton == null)
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (assistButton != null) assistButton,
              if (moreButton != null) moreButton,
            ],
          );

    final double senderLeftPadding = !isMe && reserveAvatarSpace ? 44 : 12;

    return Padding(
      padding: EdgeInsets.only(bottom: isLastInGroup ? 10 : 3),
      child: Column(
        crossAxisAlignment:
            isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (!isMe && showSenderName && isFirstInGroup)
            Padding(
              padding: EdgeInsets.only(left: senderLeftPadding, bottom: 4),
              child: Text(
                message.sender.name,
                style: AppTypography.labelMedium(color: colors.secondaryText),
              ),
            ),
          if (message.isPinned && !message.isUnsent)
            Padding(
              padding: EdgeInsets.only(
                left: !isMe ? senderLeftPadding - 8 : 0,
              ),
              child: const PinnedMessageBadge(),
            ),
          if (message.replyTo != null)
            Padding(
              padding: EdgeInsets.only(
                left: !isMe ? senderLeftPadding - 8 : 0,
              ),
              child: MessageReplyQuote(
                replyTo: message.replyTo!,
                senderName: message.sender.name,
                isMe: isMe,
                maxWidth: clampedWidth,
                onTap: onTapReplyQuote,
              ),
            ),
          Align(
            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
            child: !isMe && reserveAvatarSpace
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      SizedBox(
                        width: 28,
                        child: showAvatar
                            ? AppAvatar(name: message.sender.name, size: 28)
                            : null,
                      ),
                      const SizedBox(width: 8),
                      Flexible(child: bubbleWidget),
                      if (actionCluster != null) ...[
                        const SizedBox(width: 2),
                        actionCluster,
                      ],
                    ],
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (isMe && actionCluster != null) ...[
                        actionCluster,
                        const SizedBox(width: 2),
                      ],
                      Flexible(child: bubbleWidget),
                      if (!isMe && actionCluster != null) ...[
                        const SizedBox(width: 2),
                        actionCluster,
                      ],
                    ],
                  ),
          ),
          if (!message.isUnsent && message.reactions.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(
                left: !isMe ? senderLeftPadding - 8 : 0,
              ),
              child: MessageReactionsRow(
                reactions: message.reactions,
                isMe: isMe,
                onTapReaction: onTapReaction,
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
