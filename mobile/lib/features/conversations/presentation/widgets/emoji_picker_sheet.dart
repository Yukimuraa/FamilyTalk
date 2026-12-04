import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';

/// Inserts [emoji] at the current cursor/selection position of [controller]
/// without altering surrounding text or auto-sending the message.
void insertEmojiAtCursor(TextEditingController controller, String emoji) {
  final value = controller.value;
  final text = value.text;
  final selection = value.selection;

  if (!selection.isValid || selection.start < 0 || selection.end < 0) {
    final nextText = '$text$emoji';
    controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
    );
    return;
  }

  final start = selection.start.clamp(0, text.length);
  final end = selection.end.clamp(start, text.length);
  final nextText = text.replaceRange(start, end, emoji);
  final nextOffset = start + emoji.length;

  controller.value = TextEditingValue(
    text: nextText,
    selection: TextSelection.collapsed(offset: nextOffset),
  );
}

/// Removes one character/grapheme cluster immediately before the cursor.
void deleteEmojiBeforeCursor(TextEditingController controller) {
  final value = controller.value;
  final text = value.text;
  if (text.isEmpty) return;

  final selection = value.selection;
  final end = selection.isValid && selection.end >= 0
      ? selection.end.clamp(0, text.length)
      : text.length;

  if (selection.isValid && selection.start != selection.end) {
    final start = selection.start.clamp(0, end);
    final nextText = text.replaceRange(start, end, '');
    controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start),
    );
    return;
  }

  if (end == 0) return;
  final before = text.substring(0, end).characters.skipLast(1).toString();
  final after = text.substring(end);
  final nextText = '$before$after';
  controller.value = TextEditingValue(
    text: nextText,
    selection: TextSelection.collapsed(offset: before.length),
  );
}

/// Shows a responsive Messenger-style emoji picker:
/// - Wide screens with [anchorPosition]: compact anchored popup panel
/// - Mobile or without anchor: compact bottom sheet
Future<void> showFamilyTalkEmojiPicker({
  required BuildContext context,
  TextEditingController? controller,
  ValueChanged<String>? onEmojiSelected,
  Offset? anchorPosition,
}) {
  assert(
    controller != null || onEmojiSelected != null,
    'Either controller or onEmojiSelected must be provided.',
  );
  final size = MediaQuery.sizeOf(context);
  final useDesktopPopup = anchorPosition != null && size.width >= 600;

  if (useDesktopPopup) {
    const double panelWidth = 360;
    const double panelHeight = 360;
    final left = anchorPosition.dx.clamp(12.0, size.width - panelWidth - 12.0);
    final top = (anchorPosition.dy - panelHeight - 16)
        .clamp(12.0, size.height - panelHeight - 12.0);

    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.14),
      barrierDismissible: true,
      builder: (dialogContext) {
        final colors = dialogContext.ftColors;
        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              width: panelWidth,
              height: panelHeight,
              child: Material(
                color: colors.secondaryBackground,
                elevation: 8,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: colors.border),
                  ),
                  child: _EmojiPickerBody(
                    controller: controller,
                    onEmojiSelected: onEmojiSelected != null
                        ? (emoji) {
                            Navigator.of(dialogContext).pop();
                            onEmojiSelected(emoji);
                          }
                        : null,
                    columns: 8,
                    height: panelHeight - 2,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: context.ftColors.secondaryBackground,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      final sheetColors = sheetContext.ftColors;
      final pickerHeight =
          (MediaQuery.sizeOf(sheetContext).height * 0.42).clamp(280.0, 360.0);
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(
                top: AppSpacing.xs,
                bottom: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: sheetColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            SizedBox(
              height: pickerHeight,
              child: _EmojiPickerBody(
                controller: controller,
                onEmojiSelected: onEmojiSelected != null
                    ? (emoji) {
                        Navigator.of(sheetContext).pop();
                        onEmojiSelected(emoji);
                      }
                    : null,
                columns: 7,
                height: pickerHeight,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _EmojiPickerBody extends StatelessWidget {
  const _EmojiPickerBody({
    this.controller,
    this.onEmojiSelected,
    required this.columns,
    required this.height,
  });

  final TextEditingController? controller;
  final ValueChanged<String>? onEmojiSelected;
  final int columns;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return EmojiPicker(
      onEmojiSelected: (_, emoji) {
        if (onEmojiSelected != null) {
          onEmojiSelected!(emoji.emoji);
        } else if (controller != null) {
          insertEmojiAtCursor(controller!, emoji.emoji);
        }
      },
      onBackspacePressed:
          controller != null && onEmojiSelected == null
              ? () => deleteEmojiBeforeCursor(controller!)
              : null,
      config: Config(
        height: height,
        checkPlatformCompatibility: false,
        emojiTextStyle: AppTypography.emojiStyle(fontSize: 22),
        emojiViewConfig: EmojiViewConfig(
          columns: columns,
          emojiSizeMax: 26,
          backgroundColor: colors.secondaryBackground,
          noRecents: Text(
            'No recent emojis yet',
            textAlign: TextAlign.center,
            style: AppTypography.bodyMedium(color: colors.secondaryText),
          ),
        ),
        categoryViewConfig: CategoryViewConfig(
          initCategory: Category.SMILEYS,
          backgroundColor: colors.secondaryBackground,
          indicatorColor: colors.chatAccent,
          iconColor: colors.secondaryText,
          iconColorSelected: colors.chatAccent,
          backspaceColor: colors.primaryText,
          dividerColor: colors.border,
        ),
        bottomActionBarConfig: BottomActionBarConfig(
          backgroundColor: colors.secondaryBackground,
          buttonColor: colors.surface,
          buttonIconColor: colors.primaryText,
        ),
        searchViewConfig: SearchViewConfig(
          backgroundColor: colors.secondaryBackground,
          buttonIconColor: colors.primaryText,
          hintText: 'Search emoji',
          inputTextStyle: AppTypography.bodyMedium(color: colors.primaryText),
          hintTextStyle: AppTypography.bodyMedium(color: colors.secondaryText),
        ),
      ),
    );
  }
}
