import 'package:flutter/material.dart';
import '../../../../core/constants/app_languages.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';

/// Maps API and network errors from Phase 5A assistant endpoints to clear user messages.
String formatAssistantError(Object error) {
  if (error is ApiException) {
    return switch (error.statusCode) {
      422 => error.message.isNotEmpty
          ? error.message
          : 'This message cannot be processed right now.',
      429 => 'AI assistant rate limit reached. Please wait a moment and try again.',
      503 => 'AI assistant is temporarily unavailable. Please try again.',
      504 => 'AI assistant timed out. Please try again.',
      _ => error.message.isNotEmpty
          ? error.message
          : 'Could not reach AI assistant. Please try again.',
    };
  }
  return 'Could not reach AI assistant. Check your connection and try again.';
}

/// Compact monochrome/accent chip selector shared by assistant sheets.
class AssistantChipRow<T> extends StatelessWidget {
  const AssistantChipRow({
    super.key,
    required this.label,
    required this.items,
    required this.selected,
    required this.labelFor,
    required this.onSelected,
    this.enabled = true,
  });

  final String label;
  final List<T> items;
  final T selected;
  final String Function(T item) labelFor;
  final ValueChanged<T> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: AppTypography.labelMedium(color: colors.secondaryText)
              .copyWith(fontSize: 11.5),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final item in items)
              _AssistantChoiceChip(
                label: labelFor(item),
                selected: item == selected,
                enabled: enabled,
                onTap: () => onSelected(item),
              ),
          ],
        ),
      ],
    );
  }
}

class _AssistantChoiceChip extends StatelessWidget {
  const _AssistantChoiceChip({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final bg = selected ? colors.chatAccent : colors.secondaryBackground;
    final fg = selected ? colors.chatAccentText : colors.primaryText;

    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? colors.chatAccent : colors.border,
          ),
        ),
        child: Text(
          label,
          style: AppTypography.labelMedium(color: fg).copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

String shortLanguageLabel(AppLanguage lang) {
  return switch (lang) {
    AppLanguage.english => 'English',
    AppLanguage.filipino => 'Filipino',
    AppLanguage.hiligaynon => 'Hiligaynon',
  };
}
