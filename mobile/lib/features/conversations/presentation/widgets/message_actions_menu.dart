import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../data/conversation_models.dart';

enum MessageActionType {
  reply,
  copy,
  setReminder,
  aiAssistant,
  forward,
  report,
  pin,
  delete,
  unsend,
}

/// Displays a Messenger-style message actions menu:
/// - Desktop/Web with [anchorPosition] on wide viewports: anchored popup card
/// - Mobile or long-press without anchor: compact bottom sheet
Future<MessageActionType?> showMessageActionsMenu({
  required BuildContext context,
  required ChatMessage message,
  required bool isMe,
  Offset? anchorPosition,
}) {
  final size = MediaQuery.sizeOf(context);
  final useDesktopPopup = anchorPosition != null && size.width >= 600;

  if (useDesktopPopup) {
    const double menuWidth = 236;
    const double estimatedHeight = 290;
    final left = anchorPosition.dx.clamp(12.0, size.width - menuWidth - 12.0);
    final top = anchorPosition.dy.clamp(12.0, size.height - estimatedHeight - 12.0);

    return showDialog<MessageActionType>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.18),
      barrierDismissible: true,
      builder: (dialogContext) {
        final colors = dialogContext.ftColors;
        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              width: menuWidth,
              child: Material(
                color: colors.secondaryBackground,
                elevation: 8,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.border),
                  ),
                  child: _MessageActionsContent(
                    isMe: isMe,
                    compact: true,
                    onSelected: (action) =>
                        Navigator.of(dialogContext).pop(action),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  return showModalBottomSheet<MessageActionType>(
    context: context,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: context.ftColors.secondaryBackground,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs, bottom: AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                decoration: BoxDecoration(
                  color: sheetContext.ftColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              _MessageActionsContent(
                isMe: isMe,
                compact: false,
                onSelected: (action) => Navigator.of(sheetContext).pop(action),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _MessageActionsContent extends StatefulWidget {
  const _MessageActionsContent({
    required this.isMe,
    required this.compact,
    required this.onSelected,
  });

  final bool isMe;
  final bool compact;
  final ValueChanged<MessageActionType> onSelected;

  @override
  State<_MessageActionsContent> createState() => _MessageActionsContentState();
}

class _MessageActionsContentState extends State<_MessageActionsContent> {
  bool _showMore = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    if (!_showMore) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ActionRow(
            label: 'Reply',
            compact: widget.compact,
            leading: _PngActionIcon(
              assetPath: 'assets/icons/message_actions/reply.png',
              fallback: Icons.reply_rounded,
              color: colors.primaryText,
            ),
            onTap: () => widget.onSelected(MessageActionType.reply),
          ),
          _ActionRow(
            label: 'Copy',
            compact: widget.compact,
            leading: _PngActionIcon(
              assetPath: 'assets/icons/message_actions/copy.png',
              fallback: Icons.copy_rounded,
              color: colors.primaryText,
            ),
            onTap: () => widget.onSelected(MessageActionType.copy),
          ),
          _ActionRow(
            label: 'Set reminder',
            compact: widget.compact,
            trailingTag: 'Soon',
            leading: Icon(
              Icons.alarm_outlined,
              size: 19,
              color: colors.primaryText,
            ),
            onTap: () => widget.onSelected(MessageActionType.setReminder),
          ),
          _ActionRow(
            label: 'AI Assistant',
            compact: widget.compact,
            accentColor: colors.chatAccent,
            leading: Icon(
              Icons.auto_awesome_outlined,
              size: 19,
              color: colors.chatAccent,
            ),
            onTap: () => widget.onSelected(MessageActionType.aiAssistant),
          ),
          Divider(height: 1, color: colors.border),
          _ActionRow(
            label: 'More',
            compact: widget.compact,
            leading: _PngActionIcon(
              assetPath: 'assets/icons/message_actions/more.png',
              fallback: Icons.more_horiz_rounded,
              color: colors.primaryText,
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: colors.secondaryText,
            ),
            onTap: () => setState(() => _showMore = true),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () => setState(() => _showMore = false),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: widget.compact ? 9 : 11,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.arrow_back_rounded,
                  size: 18,
                  color: colors.secondaryText,
                ),
                const SizedBox(width: 10),
                Text(
                  'More actions',
                  style: AppTypography.labelLarge(color: colors.secondaryText),
                ),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: colors.border),
        _ActionRow(
          label: 'Forward',
          compact: widget.compact,
          trailingTag: 'Soon',
          leading: _PngActionIcon(
            assetPath: 'assets/icons/message_actions/forward.png',
            fallback: Icons.forward_rounded,
            color: colors.primaryText,
          ),
          onTap: () => widget.onSelected(MessageActionType.forward),
        ),
        _ActionRow(
          label: 'Report',
          compact: widget.compact,
          trailingTag: 'Soon',
          leading: _PngActionIcon(
            assetPath: 'assets/icons/message_actions/report.png',
            fallback: Icons.flag_outlined,
            color: colors.primaryText,
          ),
          onTap: () => widget.onSelected(MessageActionType.report),
        ),
        _ActionRow(
          label: 'Pin',
          compact: widget.compact,
          trailingTag: 'Soon',
          leading: _PngActionIcon(
            assetPath: 'assets/icons/message_actions/pin.png',
            fallback: Icons.push_pin_outlined,
            color: colors.primaryText,
          ),
          onTap: () => widget.onSelected(MessageActionType.pin),
        ),
        _ActionRow(
          label: 'Delete',
          compact: widget.compact,
          trailingTag: 'Soon',
          leading: _PngActionIcon(
            assetPath: 'assets/icons/message_actions/delete.png',
            fallback: Icons.delete_outline_rounded,
            color: colors.primaryText,
          ),
          onTap: () => widget.onSelected(MessageActionType.delete),
        ),
        if (widget.isMe)
          _ActionRow(
            label: 'Unsend',
            compact: widget.compact,
            trailingTag: 'Soon',
            leading: Icon(
              Icons.undo_rounded,
              size: 19,
              color: colors.primaryText,
            ),
            onTap: () => widget.onSelected(MessageActionType.unsend),
          ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.label,
    required this.leading,
    required this.compact,
    required this.onTap,
    this.trailing,
    this.trailingTag,
    this.accentColor,
  });

  final String label;
  final Widget leading;
  final bool compact;
  final VoidCallback onTap;
  final Widget? trailing;
  final String? trailingTag;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: compact ? 10 : 12,
        ),
        child: Row(
          children: [
            SizedBox(width: 22, height: 22, child: Center(child: leading)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: AppTypography.bodyMedium(
                  color: accentColor ?? colors.primaryText,
                ).copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (trailingTag != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.border),
                ),
                child: Text(
                  trailingTag!,
                  style: AppTypography.labelMedium(color: colors.secondaryText)
                      .copyWith(fontSize: 10),
                ),
              ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

class _PngActionIcon extends StatelessWidget {
  const _PngActionIcon({
    required this.assetPath,
    required this.fallback,
    required this.color,
  });

  final String assetPath;
  final IconData fallback;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      assetPath,
      width: 19,
      height: 19,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      errorBuilder: (_, _, _) => Icon(fallback, size: 19, color: color),
    );
  }
}
