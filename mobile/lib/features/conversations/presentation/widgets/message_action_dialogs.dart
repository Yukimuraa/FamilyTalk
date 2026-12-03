import 'package:flutter/material.dart';
import '../../../../app/app_state.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/date_formatters.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../data/conversation_models.dart';

/// Compact pinned-messages banner shown at the top of a conversation.
class PinnedMessagesBar extends StatelessWidget {
  const PinnedMessagesBar({
    super.key,
    required this.pinnedMessages,
    required this.onTapPinned,
    required this.onUnpin,
  });

  final List<ChatMessage> pinnedMessages;
  final ValueChanged<ChatMessage> onTapPinned;
  final ValueChanged<ChatMessage> onUnpin;

  @override
  Widget build(BuildContext context) {
    if (pinnedMessages.isEmpty) return const SizedBox.shrink();

    final colors = context.ftColors;
    final latest = pinnedMessages.first;
    final preview = latest.isVoice
        ? ((latest.transcript ?? '').trim().isNotEmpty
            ? latest.transcript!.trim()
            : 'Voice message')
        : latest.body.trim();

    return Material(
      color: colors.secondaryBackground,
      child: InkWell(
        onTap: () => onTapPinned(latest),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: colors.border),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.push_pin_rounded,
                size: 16,
                color: colors.chatAccent,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      pinnedMessages.length == 1
                          ? 'Pinned message'
                          : '${pinnedMessages.length} pinned messages',
                      style: AppTypography.labelMedium(
                        color: colors.chatAccent,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '${latest.sender.name}: $preview',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyMedium(
                        color: colors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              if (pinnedMessages.length > 1)
                TextButton(
                  onPressed: () => _showAllPinnedSheet(context),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('View all'),
                ),
              IconButton(
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: colors.secondaryText,
                ),
                tooltip: 'Unpin message',
                visualDensity: VisualDensity.compact,
                onPressed: () => onUnpin(latest),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAllPinnedSheet(BuildContext context) async {
    final colors = context.ftColors;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Pinned messages',
                  style: AppTypography.titleMedium(color: colors.primaryText),
                ),
                const SizedBox(height: AppSpacing.sm),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: pinnedMessages.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: colors.border),
                    itemBuilder: (_, index) {
                      final msg = pinnedMessages[index];
                      final text = msg.isVoice
                          ? ((msg.transcript ?? '').trim().isNotEmpty
                              ? msg.transcript!.trim()
                              : 'Voice message')
                          : msg.body.trim();
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          msg.sender.name,
                          style: AppTypography.labelLarge(
                            color: colors.primaryText,
                          ),
                        ),
                        subtitle: Text(
                          text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyMedium(
                            color: colors.secondaryText,
                          ),
                        ),
                        trailing: IconButton(
                          icon: Icon(
                            Icons.push_pin_outlined,
                            size: 18,
                            color: colors.secondaryText,
                          ),
                          tooltip: 'Unpin',
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            onUnpin(msg);
                          },
                        ),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          onTapPinned(msg);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Generic confirmation dialog for destructive or global message actions.
Future<bool> showMessageConfirmDialog({
  required BuildContext context,
  required String title,
  required String description,
  required String confirmLabel,
  bool isDestructive = false,
}) async {
  final colors = context.ftColors;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: colors.secondaryBackground,
      title: Text(
        title,
        style: AppTypography.titleMedium(color: colors.primaryText),
      ),
      content: Text(
        description,
        style: AppTypography.bodyMedium(color: colors.secondaryText),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: isDestructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error,
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}

/// Conversation picker + confirmation dialog for forwarding a text or voice message.
Future<ConversationSummary?> showForwardMessageDialog({
  required BuildContext context,
  required AppState appState,
  required int currentConversationId,
  required ChatMessage message,
}) {
  return showDialog<ConversationSummary>(
    context: context,
    builder: (dialogContext) => _ForwardMessageDialog(
      appState: appState,
      currentConversationId: currentConversationId,
      message: message,
    ),
  );
}

class _ForwardMessageDialog extends StatefulWidget {
  const _ForwardMessageDialog({
    required this.appState,
    required this.currentConversationId,
    required this.message,
  });

  final AppState appState;
  final int currentConversationId;
  final ChatMessage message;

  @override
  State<_ForwardMessageDialog> createState() => _ForwardMessageDialogState();
}

class _ForwardMessageDialogState extends State<_ForwardMessageDialog> {
  ConversationSummary? _selected;
  bool _confirmStep = false;
  bool _isSubmitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.appState.conversations.isEmpty) {
      widget.appState.loadConversations();
    }
  }

  Future<void> _submit() async {
    final target = _selected;
    if (target == null || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      await widget.appState.forwardMessage(
        messageId: widget.message.id,
        destinationConversationId: target.id,
      );
      if (!mounted) return;
      Navigator.of(context).pop(target);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = 'Unable to forward message right now.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final candidates = widget.appState.conversations
        .where((c) => c.id != widget.currentConversationId)
        .toList();

    return AlertDialog(
      backgroundColor: colors.secondaryBackground,
      title: Text(
        _confirmStep ? 'Confirm forward' : 'Forward message',
        style: AppTypography.titleMedium(color: colors.primaryText),
      ),
      content: SizedBox(
        width: 360,
        child: _confirmStep && _selected != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Forward this ${widget.message.isVoice ? 'voice' : 'text'} message to "${_selected!.name}"?',
                    style: AppTypography.bodyMedium(color: colors.secondaryText),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Originally from ${widget.message.sender.name}',
                    style: AppTypography.labelMedium(
                      color: colors.secondaryText,
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      _error!,
                      style: AppTypography.bodyMedium(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              )
            : candidates.isEmpty
                ? Text(
                    'No other family conversations available to forward to.',
                    style: AppTypography.bodyMedium(color: colors.secondaryText),
                  )
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: candidates.length,
                      separatorBuilder: (_, __) =>
                          Divider(height: 1, color: colors.border),
                      itemBuilder: (_, index) {
                        final conv = candidates[index];
                        final isSelected = _selected?.id == conv.id;
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                          ),
                          leading: AppAvatar(name: conv.name, size: 34),
                          title: Text(
                            conv.name,
                            style: AppTypography.bodyLarge(
                              color: colors.primaryText,
                            ),
                          ),
                          subtitle: Text(
                            conv.familyGroupName,
                            style: AppTypography.labelMedium(
                              color: colors.secondaryText,
                            ),
                          ),
                          trailing: isSelected
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  color: colors.chatAccent,
                                )
                              : null,
                          onTap: () => setState(() => _selected = conv),
                        );
                      },
                    ),
                  ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting
              ? null
              : () {
                  if (_confirmStep) {
                    setState(() {
                      _confirmStep = false;
                      _error = null;
                    });
                  } else {
                    Navigator.of(context).pop();
                  }
                },
          child: Text(_confirmStep ? 'Back' : 'Cancel'),
        ),
        if (candidates.isNotEmpty)
          FilledButton(
            onPressed: _isSubmitting || _selected == null
                ? null
                : () {
                    if (_confirmStep) {
                      _submit();
                    } else {
                      setState(() => _confirmStep = true);
                    }
                  },
            child: _isSubmitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_confirmStep ? 'Forward' : 'Next'),
          ),
      ],
    );
  }
}

/// Report dialog with controlled backend reason options.
Future<bool> showReportMessageDialog({
  required BuildContext context,
  required AppState appState,
  required ChatMessage message,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => _ReportMessageDialog(
      appState: appState,
      message: message,
    ),
  );
  return result == true;
}

class _ReportMessageDialog extends StatefulWidget {
  const _ReportMessageDialog({
    required this.appState,
    required this.message,
  });

  final AppState appState;
  final ChatMessage message;

  @override
  State<_ReportMessageDialog> createState() => _ReportMessageDialogState();
}

class _ReportMessageDialogState extends State<_ReportMessageDialog> {
  static const List<({String code, String label})> _reasons = [
    (code: 'spam', label: 'Spam'),
    (code: 'harassment', label: 'Harassment'),
    (code: 'hate_speech', label: 'Hate speech'),
    (code: 'inappropriate', label: 'Inappropriate content'),
    (code: 'misinformation', label: 'Misinformation'),
    (code: 'other', label: 'Other'),
  ];

  String? _selectedReason;
  final _detailsController = TextEditingController();
  bool _isSubmitting = false;
  String? _error;

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final reason = _selectedReason;
    if (reason == null) {
      setState(() => _error = 'Please select a reason for reporting.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      await widget.appState.reportMessage(
        messageId: widget.message.id,
        reason: reason,
        details: _detailsController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = 'Unable to submit report right now.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return AlertDialog(
      backgroundColor: colors.secondaryBackground,
      title: Text(
        'Report message',
        style: AppTypography.titleMedium(color: colors.primaryText),
      ),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Select a reason. Your report is confidential and not shared with other conversation members.',
                style: AppTypography.bodyMedium(color: colors.secondaryText),
              ),
              const SizedBox(height: AppSpacing.sm),
              RadioGroup<String>(
                groupValue: _selectedReason,
                onChanged: _isSubmitting
                    ? (_) {}
                    : (val) => setState(() {
                          _selectedReason = val;
                          _error = null;
                        }),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final item in _reasons)
                      RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: item.code,
                        title: Text(
                          item.label,
                          style: AppTypography.bodyLarge(
                            color: colors.primaryText,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                controller: _detailsController,
                enabled: !_isSubmitting,
                maxLines: 2,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Additional details (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  _error!,
                  style: AppTypography.bodyMedium(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Submit report'),
        ),
      ],
    );
  }
}

/// Reminder dialog with date/time picker and optional note.
Future<MessageReminderResult?> showReminderDialog({
  required BuildContext context,
  required AppState appState,
  required ChatMessage message,
}) {
  return showDialog<MessageReminderResult>(
    context: context,
    builder: (dialogContext) => _ReminderDialog(
      appState: appState,
      message: message,
    ),
  );
}

class _ReminderDialog extends StatefulWidget {
  const _ReminderDialog({
    required this.appState,
    required this.message,
  });

  final AppState appState;
  final ChatMessage message;

  @override
  State<_ReminderDialog> createState() => _ReminderDialogState();
}

class _ReminderDialogState extends State<_ReminderDialog> {
  late DateTime _selectedDateTime;
  final _noteController = TextEditingController();
  bool _isSubmitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedDateTime = DateTime.now().add(const Duration(hours: 1));
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDateTime.isAfter(now) ? _selectedDateTime : now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365 * 2)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDateTime = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _selectedDateTime.hour,
        _selectedDateTime.minute,
      );
      _error = null;
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDateTime),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDateTime = DateTime(
        _selectedDateTime.year,
        _selectedDateTime.month,
        _selectedDateTime.day,
        picked.hour,
        picked.minute,
      );
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!_selectedDateTime.isAfter(DateTime.now())) {
      setState(() => _error = 'Please choose a future date and time.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      final result = await widget.appState.createReminder(
        messageId: widget.message.id,
        remindAt: _selectedDateTime,
        note: _noteController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      if (!mounted) return;
      final detailed =
          e.fieldErrors.isNotEmpty ? e.fieldErrors.values.first : e.message;
      setState(() {
        _isSubmitting = false;
        _error = detailed;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = 'Unable to save reminder right now.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final dateText = MaterialLocalizations.of(context).formatMediumDate(
      _selectedDateTime,
    );
    final timeText = DateFormatters.formatTime(_selectedDateTime);

    return AlertDialog(
      backgroundColor: colors.secondaryBackground,
      title: Text(
        'Set reminder',
        style: AppTypography.titleMedium(color: colors.primaryText),
      ),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSubmitting ? null : _pickDate,
                      icon: const Icon(Icons.calendar_today_outlined, size: 16),
                      label: Text(dateText),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSubmitting ? null : _pickTime,
                      icon: const Icon(Icons.schedule_outlined, size: 16),
                      label: Text(timeText),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _noteController,
                enabled: !_isSubmitting,
                maxLines: 2,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Reminder note (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Reminders are saved to your account. Push notification delivery is not implemented yet.',
                style: AppTypography.labelMedium(color: colors.secondaryText),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  _error!,
                  style: AppTypography.bodyMedium(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save reminder'),
        ),
      ],
    );
  }
}
