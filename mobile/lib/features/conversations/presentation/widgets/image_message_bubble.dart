import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../../app/app_state.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../data/conversation_models.dart';
import 'message_reactions_row.dart';
import 'message_reply_quote.dart';

/// Authenticated image message bubble with loading/error states and full-screen zoom viewer.
class ImageMessageBubble extends StatefulWidget {
  const ImageMessageBubble({
    super.key,
    required this.appState,
    required this.message,
    required this.isMe,
    this.showSenderName = true,
    this.isFirstInGroup = true,
    this.isLastInGroup = true,
    this.showAvatar = false,
    this.reserveAvatarSpace = false,
    this.onAssist,
    this.onOpenMenu,
    this.onTapReplyQuote,
    this.onTapReaction,
  });

  final AppState appState;
  final ChatMessage message;
  final bool isMe;
  final bool showSenderName;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final bool showAvatar;
  final bool reserveAvatarSpace;
  final VoidCallback? onAssist;
  final ValueChanged<Offset?>? onOpenMenu;
  final VoidCallback? onTapReplyQuote;
  final ValueChanged<String>? onTapReaction;

  @override
  State<ImageMessageBubble> createState() => _ImageMessageBubbleState();
}

class _ImageMessageBubbleState extends State<ImageMessageBubble> {
  Uint8List? _bytes;
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!widget.message.isUnsent) {
      _loadImage();
    }
  }

  @override
  void didUpdateWidget(covariant ImageMessageBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.id != widget.message.id ||
        oldWidget.message.isUnsent != widget.message.isUnsent) {
      if (!widget.message.isUnsent) {
        _loadImage();
      } else {
        setState(() {
          _bytes = null;
          _isLoading = false;
          _error = null;
        });
      }
    }
  }

  Future<void> _loadImage({bool force = false}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final bytes = await widget.appState.fetchMessageImageBytes(
        widget.message.id,
        force: force,
      );
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load image.';
        _isLoading = false;
      });
    }
  }

  void _openFullScreen() {
    final bytes = _bytes;
    if (bytes == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ImageViewerScreen(
          bytes: bytes,
          senderName: widget.message.sender.name,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final msg = widget.message;

    final maxBubbleWidth = MediaQuery.sizeOf(context).width * 0.72;
    final clampedWidth = maxBubbleWidth > 300 ? 300.0 : maxBubbleWidth;

    const double largeRadius = 20;
    const double smallRadius = 6;

    final borderRadius = widget.isMe
        ? BorderRadius.only(
            topLeft: const Radius.circular(largeRadius),
            bottomLeft: const Radius.circular(largeRadius),
            topRight: Radius.circular(
              widget.isFirstInGroup ? largeRadius : smallRadius,
            ),
            bottomRight: Radius.circular(
              widget.isLastInGroup ? largeRadius : smallRadius,
            ),
          )
        : BorderRadius.only(
            topRight: const Radius.circular(largeRadius),
            bottomRight: const Radius.circular(largeRadius),
            topLeft: Radius.circular(
              widget.isFirstInGroup ? largeRadius : smallRadius,
            ),
            bottomLeft: Radius.circular(
              widget.isLastInGroup ? largeRadius : smallRadius,
            ),
          );

    Widget content;
    if (msg.isUnsent) {
      content = Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: colors.secondaryBackground,
          borderRadius: borderRadius,
          border: Border.all(color: colors.border),
        ),
        child: Text(
          'This message was unsent.',
          style: AppTypography.bodyLarge(color: colors.secondaryText)
              .copyWith(fontStyle: FontStyle.italic),
        ),
      );
    } else if (_bytes != null) {
      content = GestureDetector(
        onTap: _openFullScreen,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(color: colors.border),
            color: colors.secondaryBackground,
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: clampedWidth,
              maxHeight: 320,
              minWidth: 120,
              minHeight: 120,
            ),
            child: Image.memory(
              _bytes!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _ImageErrorTile(
                message: 'Could not render image.',
                onRetry: () => _loadImage(force: true),
              ),
            ),
          ),
        ),
      );
    } else if (_isLoading) {
      content = Container(
        width: 210,
        height: 160,
        decoration: BoxDecoration(
          color: colors.secondaryBackground,
          borderRadius: borderRadius,
          border: Border.all(color: colors.border),
        ),
        child: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(colors.chatAccent),
            ),
          ),
        ),
      );
    } else {
      content = Container(
        width: 210,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.secondaryBackground,
          borderRadius: borderRadius,
          border: Border.all(color: colors.border),
        ),
        child: _ImageErrorTile(
          message: _error ?? 'Image unavailable.',
          onRetry: () => _loadImage(force: true),
        ),
      );
    }

    final bubbleWidget = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: widget.onOpenMenu != null
          ? () => widget.onOpenMenu!(null)
          : widget.onAssist,
      onSecondaryTapDown: widget.onOpenMenu != null
          ? (details) => widget.onOpenMenu!(details.globalPosition)
          : null,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: clampedWidth),
        child: content,
      ),
    );

    final moreButton = widget.onOpenMenu == null
        ? null
        : Builder(
            builder: (btnContext) => IconButton(
              onPressed: () {
                final box = btnContext.findRenderObject() as RenderBox?;
                final offset = box?.localToGlobal(box.size.center(Offset.zero));
                widget.onOpenMenu!(offset);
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

    final double senderLeftPadding =
        !widget.isMe && widget.reserveAvatarSpace ? 44 : 12;

    return Padding(
      padding: EdgeInsets.only(bottom: widget.isLastInGroup ? 10 : 3),
      child: Column(
        crossAxisAlignment:
            widget.isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (!widget.isMe && widget.showSenderName && widget.isFirstInGroup)
            Padding(
              padding: EdgeInsets.only(left: senderLeftPadding, bottom: 4),
              child: Text(
                msg.sender.name,
                style: AppTypography.labelMedium(color: colors.secondaryText),
              ),
            ),
          if (msg.isPinned && !msg.isUnsent)
            Padding(
              padding: EdgeInsets.only(
                left: !widget.isMe ? senderLeftPadding - 8 : 0,
              ),
              child: const PinnedMessageBadge(),
            ),
          if (msg.replyTo != null)
            Padding(
              padding: EdgeInsets.only(
                left: !widget.isMe ? senderLeftPadding - 8 : 0,
              ),
              child: MessageReplyQuote(
                replyTo: msg.replyTo!,
                senderName: msg.sender.name,
                isMe: widget.isMe,
                maxWidth: clampedWidth,
                onTap: widget.onTapReplyQuote,
              ),
            ),
          Align(
            alignment:
                widget.isMe ? Alignment.centerRight : Alignment.centerLeft,
            child: !widget.isMe && widget.reserveAvatarSpace
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      SizedBox(
                        width: 28,
                        child: widget.showAvatar
                            ? AppAvatar(name: msg.sender.name, size: 28)
                            : null,
                      ),
                      const SizedBox(width: 8),
                      Flexible(child: bubbleWidget),
                      if (moreButton != null) ...[
                        const SizedBox(width: 2),
                        moreButton,
                      ],
                    ],
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (moreButton != null) ...[
                        moreButton,
                        const SizedBox(width: 2),
                      ],
                      Flexible(child: bubbleWidget),
                    ],
                  ),
          ),
          if (!msg.isUnsent && msg.reactions.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(
                top: 3,
                left: !widget.isMe ? senderLeftPadding - 8 : 0,
              ),
              child: MessageReactionsRow(
                reactions: msg.reactions,
                isMe: widget.isMe,
                onTapReaction: widget.onTapReaction,
              ),
            ),
        ],
      ),
    );
  }
}

class _ImageErrorTile extends StatelessWidget {
  const _ImageErrorTile({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.broken_image_outlined, size: 28, color: colors.secondaryText),
        const SizedBox(height: 6),
        Text(
          message,
          textAlign: TextAlign.center,
          style: AppTypography.bodyMedium(color: colors.secondaryText),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: onRetry,
          child: const Text('Retry'),
        ),
      ],
    );
  }
}

/// Full-screen pinch-to-zoom viewer for chat images.
class ImageViewerScreen extends StatelessWidget {
  const ImageViewerScreen({
    super.key,
    required this.bytes,
    this.senderName,
  });

  final Uint8List bytes;
  final String? senderName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.72),
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          tooltip: 'Close image viewer',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: senderName != null && senderName!.trim().isNotEmpty
            ? Text(
                senderName!,
                style: AppTypography.titleMedium(color: Colors.white),
              )
            : null,
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.8,
          maxScale: 4.0,
          child: Image.memory(
            bytes,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}
