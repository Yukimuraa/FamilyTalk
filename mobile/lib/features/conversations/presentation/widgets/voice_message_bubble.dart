import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../../app/app_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/date_formatters.dart';
import '../../data/conversation_models.dart';
import '../../data/voice_player_service.dart';

/// Monochrome voice message bubble with Play/Pause, waveform progress, loading & error states.
class VoiceMessageBubble extends StatefulWidget {
  const VoiceMessageBubble({
    super.key,
    required this.appState,
    required this.message,
    required this.isMe,
    this.showSenderName = true,
    this.showTimestamp = true,
    this.isFirstInGroup = true,
    this.isLastInGroup = true,
  });

  final AppState appState;
  final ChatMessage message;
  final bool isMe;
  final bool showSenderName;
  final bool showTimestamp;
  final bool isFirstInGroup;
  final bool isLastInGroup;

  @override
  State<VoiceMessageBubble> createState() => _VoiceMessageBubbleState();
}

class _VoiceMessageBubbleState extends State<VoiceMessageBubble> {
  static const List<double> _waveformHeights = [
    0.35, 0.65, 0.45, 0.85, 0.60, 0.95, 0.50, 0.75,
    0.40, 0.90, 0.65, 0.50, 0.80, 0.45, 0.70, 0.55,
  ];

  VoicePlayerService? _player;
  StreamSubscription<VoicePlaybackState>? _sub;
  VoicePlaybackState _playback = const VoicePlaybackState();
  Uint8List? _cachedBytes;
  bool _isLoadingAudio = false;
  String? _playbackError;

  @override
  void dispose() {
    _sub?.cancel();
    _player?.dispose();
    super.dispose();
  }

  Future<void> _togglePlayPause() async {
    final audio = widget.message.audio;
    if (audio == null || audio.url.isEmpty) {
      setState(() => _playbackError = 'Audio unavailable.');
      return;
    }

    if (_playback.isPlaying) {
      await _player?.pause();
      return;
    }

    if (_player != null && _cachedBytes != null) {
      if (_playback.isCompleted) {
        await _player!.seek(Duration.zero);
      }
      await _player!.play();
      return;
    }

    setState(() {
      _isLoadingAudio = true;
      _playbackError = null;
    });

    try {
      final bytes = _cachedBytes ??
          await widget.appState.fetchAudioBytes(audio.url);
      if (!mounted) return;
      _cachedBytes = bytes;

      final player = _player ?? widget.appState.createVoicePlayer();
      _player = player;
      _sub?.cancel();
      _sub = player.stateStream.listen((state) {
        if (!mounted) return;
        setState(() => _playback = state);
      });

      await player.loadBytes(bytes, audio.mimeType);
      if (!mounted) return;
      setState(() => _isLoadingAudio = false);
      await player.play();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingAudio = false;
        _playbackError = 'Could not play audio. Tap to retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final bubbleColor =
        widget.isMe ? colors.sentBubble : colors.receivedBubble;
    final textColor =
        widget.isMe ? colors.sentBubbleText : colors.receivedBubbleText;

    final maxBubbleWidth = MediaQuery.sizeOf(context).width * 0.76;
    final clampedWidth = maxBubbleWidth > 340 ? 340.0 : maxBubbleWidth;

    const double largeRadius = 20;
    const double smallRadius = 6;

    final borderRadius = widget.isMe
        ? BorderRadius.only(
            topLeft: const Radius.circular(largeRadius),
            bottomLeft: const Radius.circular(largeRadius),
            topRight: Radius.circular(
                widget.isFirstInGroup ? largeRadius : smallRadius),
            bottomRight: Radius.circular(
                widget.isLastInGroup ? largeRadius : smallRadius),
          )
        : BorderRadius.only(
            topRight: const Radius.circular(largeRadius),
            bottomRight: const Radius.circular(largeRadius),
            topLeft: Radius.circular(
                widget.isFirstInGroup ? largeRadius : smallRadius),
            bottomLeft: Radius.circular(
                widget.isLastInGroup ? largeRadius : smallRadius),
          );

    final totalMs = widget.message.audio?.durationMs ??
        _playback.duration.inMilliseconds;
    final positionMs = _playback.position.inMilliseconds;
    final progress =
        totalMs > 0 ? (positionMs / totalMs).clamp(0.0, 1.0) : 0.0;

    final durationLabel = _playback.isPlaying || positionMs > 0
        ? '${DateFormatters.formatDuration(positionMs)} / ${DateFormatters.formatDuration(totalMs)}'
        : DateFormatters.formatDuration(totalMs);

    return Padding(
      padding: EdgeInsets.only(bottom: widget.isLastInGroup ? 12 : 3),
      child: Column(
        crossAxisAlignment:
            widget.isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (!widget.isMe && widget.showSenderName && widget.isFirstInGroup)
            Padding(
              padding: const EdgeInsets.only(left: 12, bottom: 4),
              child: Text(
                widget.message.sender.name,
                style: AppTypography.labelMedium(color: colors.secondaryText),
              ),
            ),
          Align(
            alignment:
                widget.isMe ? Alignment.centerRight : Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: clampedWidth),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: borderRadius,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        InkWell(
                          onTap: _isLoadingAudio ? null : _togglePlayPause,
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: widget.isMe
                                  ? textColor.withValues(alpha: 0.22)
                                  : textColor,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: _isLoadingAudio
                                ? SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: widget.isMe
                                          ? textColor
                                          : bubbleColor,
                                    ),
                                  )
                                : Icon(
                                    _playback.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 20,
                                    color: widget.isMe
                                        ? textColor
                                        : bubbleColor,
                                  ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: SizedBox(
                            height: 26,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                for (var i = 0;
                                    i < _waveformHeights.length;
                                    i++)
                                  Container(
                                    width: 3,
                                    height: 24 * _waveformHeights[i],
                                    decoration: BoxDecoration(
                                      color: (i / _waveformHeights.length) <=
                                              progress
                                          ? textColor
                                          : textColor.withValues(alpha: 0.35),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          durationLabel,
                          style: AppTypography.labelMedium(color: textColor)
                              .copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                    if (_playbackError != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _playbackError!,
                        style: AppTypography.labelMedium(color: textColor)
                            .copyWith(fontSize: 11.5),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (widget.showTimestamp && widget.isLastInGroup)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 10, right: 10),
              child: Text(
                DateFormatters.formatTime(widget.message.createdAt),
                style: AppTypography.labelMedium(color: colors.secondaryText)
                    .copyWith(fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}
