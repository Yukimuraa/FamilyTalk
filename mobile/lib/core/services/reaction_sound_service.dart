import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../../features/conversations/data/conversation_models.dart';

/// Abstraction for playing the subtle reaction pop sound.
abstract class ReactionSoundPlayer {
  Future<void> playPop();
  Future<void> dispose();
}

/// Non-intrusive reaction sound player backed by `just_audio`.
///
/// Leaves audio focus / session activation untouched so voice recording and
/// voice message playback are never interrupted.
class JustAudioReactionSoundPlayer implements ReactionSoundPlayer {
  JustAudioReactionSoundPlayer({
    this.assetPath = 'assets/sounds/reaction_pop.wav',
    this.volume = 0.45,
    this.debounceDuration = const Duration(milliseconds: 220),
  });

  final String assetPath;
  final double volume;
  final Duration debounceDuration;

  AudioPlayer? _player;
  bool _assetLoaded = false;
  bool _disposed = false;
  DateTime? _lastPlayedAt;

  @override
  Future<void> playPop() async {
    if (_disposed) return;

    final now = DateTime.now();
    final last = _lastPlayedAt;
    if (last != null && now.difference(last) < debounceDuration) {
      return;
    }
    _lastPlayedAt = now;

    try {
      final player = _player ??= AudioPlayer(
        handleAudioSessionActivation: false,
        androidApplyAudioAttributes: false,
      );
      if (!_assetLoaded) {
        await player.setAsset(assetPath);
        await player.setVolume(volume);
        _assetLoaded = true;
      } else {
        await player.seek(Duration.zero);
      }
      await player.play();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ReactionSoundPlayer] Unable to play reaction sound: $e');
      }
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    final player = _player;
    _player = null;
    _assetLoaded = false;
    if (player != null) {
      try {
        await player.dispose();
      } catch (_) {}
    }
  }
}

/// Tracks per-message reaction counts from other family members to detect
/// genuinely new additions without triggering on initial loads, removals,
/// replacements, own reactions, or duplicate polling responses.
class ReactionSoundTracker {
  static const Set<String> supportedEmojis = {
    '👍',
    '❤️',
    '😂',
    '😮',
    '😢',
    '🙏',
  };

  final Map<int, Map<String, int>> _otherCountsByMessage = {};

  void reset() {
    _otherCountsByMessage.clear();
  }

  /// Seeds baseline state (e.g. initial conversation load or older page load)
  /// without emitting a sound event.
  void seed(List<ChatMessage> messages, {bool onlyIfMissing = false}) {
    for (final message in messages) {
      if (onlyIfMissing && _otherCountsByMessage.containsKey(message.id)) {
        continue;
      }
      _otherCountsByMessage[message.id] = _extractOtherCounts(message);
    }
  }

  /// Updates tracked state with [messages] and returns `true` iff at least one
  /// message gained a new supported reaction from another user.
  bool detectNewOtherReaction(List<ChatMessage> messages) {
    var shouldPlay = false;

    for (final message in messages) {
      if (message.isUnsent) {
        _otherCountsByMessage[message.id] = const {};
        continue;
      }

      final nextCounts = _extractOtherCounts(message);
      final prevCounts = _otherCountsByMessage[message.id];

      if (prevCounts == null) {
        if (_hasSupportedReaction(nextCounts)) {
          shouldPlay = true;
        }
      } else {
        final prevTotal = _totalCount(prevCounts);
        final nextTotal = _totalCount(nextCounts);

        if (nextTotal > prevTotal) {
          for (final entry in nextCounts.entries) {
            if (!_isSupportedEmoji(entry.key)) continue;
            final prevForEmoji = prevCounts[entry.key] ?? 0;
            if (entry.value > prevForEmoji) {
              shouldPlay = true;
              break;
            }
          }
        }
      }

      _otherCountsByMessage[message.id] = nextCounts;
    }

    return shouldPlay;
  }

  Map<String, int> _extractOtherCounts(ChatMessage message) {
    if (message.isUnsent) return const {};
    final counts = <String, int>{};
    for (final summary in message.reactions) {
      final normalized = _normalizeEmoji(summary.emoji);
      if (normalized.isEmpty) continue;
      final otherCount = summary.count - (summary.reactedByMe ? 1 : 0);
      if (otherCount > 0) {
        counts[normalized] = (counts[normalized] ?? 0) + otherCount;
      }
    }
    return counts;
  }

  int _totalCount(Map<String, int> counts) {
    var sum = 0;
    for (final count in counts.values) {
      sum += count;
    }
    return sum;
  }

  bool _hasSupportedReaction(Map<String, int> counts) {
    for (final entry in counts.entries) {
      if (entry.value > 0 && _isSupportedEmoji(entry.key)) {
        return true;
      }
    }
    return false;
  }

  bool _isSupportedEmoji(String emoji) {
    return supportedEmojis.contains(_normalizeEmoji(emoji));
  }

  String _normalizeEmoji(String raw) {
    final trimmed = raw.trim();
    if (trimmed == '❤') return '❤️';
    return trimmed;
  }
}
