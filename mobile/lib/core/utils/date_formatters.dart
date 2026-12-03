/// Lightweight, dependency-free timestamp formatter for conversations and messages.
abstract final class DateFormatters {
  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static const List<String> _monthsUpper = [
    'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
    'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
  ];

  static const List<String> _weekdaysUpper = [
    'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN',
  ];

  static bool isSameLocalDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return false;
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  /// Formats a centered Messenger-style timestamp separator in the device's
  /// local timezone, e.g. `WED 8:55 PM` or `NOV 26 AT 7:15 PM`.
  static String formatChatTimestampHeader(DateTime? timestamp, {DateTime? now}) {
    if (timestamp == null) return '';
    final local = timestamp.toLocal();
    final ref = (now ?? DateTime.now()).toLocal();
    final today = DateTime(ref.year, ref.month, ref.day);
    final msgDay = DateTime(local.year, local.month, local.day);
    final diffDays = today.difference(msgDay).inDays;
    final time = formatTime(local);

    if (diffDays >= 0 && diffDays < 7) {
      return '${_weekdaysUpper[local.weekday - 1]} $time';
    }
    return '${_monthsUpper[local.month - 1]} ${local.day} AT $time';
  }

  static String formatTime(DateTime? timestamp) {
    if (timestamp == null) return '';
    final local = timestamp.toLocal();
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '$hour12:$minute $period';
  }

  static String formatConversationTime(DateTime? timestamp) {
    if (timestamp == null) return '';
    final local = timestamp.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(local.year, local.month, local.day);
    final diffDays = today.difference(date).inDays;

    if (diffDays == 0) {
      return formatTime(local);
    }
    if (diffDays == 1) {
      return 'Yesterday';
    }
    return '${_months[local.month - 1]} ${local.day}';
  }

  static String formatDuration(int durationMs) {
    final totalSeconds = (durationMs / 1000).round().clamp(0, 3599);
    final minutes = totalSeconds ~/ 60;
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
