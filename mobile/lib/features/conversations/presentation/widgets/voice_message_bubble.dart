import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../../app/app_state.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/date_formatters.dart';
import '../../data/conversation_models.dart';
import '../../data/voice_player_service.dart';
import 'voice_waveform.dart';

/// Voice message bubble with audio playback, transcription, and viewer translation.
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
    this.onMessageUpdated,
  });

  final AppState appState;
  final ChatMessage message;
  final bool isMe;
  final bool showSenderName;
  final bool showTimestamp;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final ValueChanged<ChatMessage>? onMessageUpdated;

  @override
  State<VoiceMessageBubble> createState() => _VoiceMessageBubbleState();
}

class _VoiceMessageBubbleState extends State<VoiceMessageBubble> {
  static const int _collapseThreshold = 120;

  VoicePlayerService? _player;
  StreamSubscription<VoicePlaybackState>? _sub;
  VoicePlaybackState _playback = const VoicePlaybackState();
  Uint8List? _cachedBytes;
  bool _isLoadingAudio = false;
  String? _playbackError;

  bool _isRetrying = false;
  String? _retryError;
  bool _showOriginal = false;
  bool _isExpanded = false;

  @override
  void dispose() {
    debugPrint('[VoiceBubble#msg=${widget.message.id}] dispose');
    _sub?.cancel();
    _player?.dispose();
    super.dispose();
  }

  Future<void> _togglePlayPause() async {
    debugPrint(
      '[VoiceBubble#msg=${widget.message.id}] _togglePlayPause '
      'playing=${_playback.isPlaying} completed=${_playback.isCompleted} '
      'hasPlayer=${_player != null}',
    );
    final audio = widget.message.audio;
    if (audio == null || audio.url.isEmpty) {
      setState(() => _playbackError = 'Audio unavailable.');
      return;
    }

    try {
      if (_playback.isPlaying) {
        await _player?.pause();
        return;
      }

      if (_player != null && _cachedBytes != null) {
        setState(() => _playbackError = null);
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

      final bytes =
          _cachedBytes ?? await widget.appState.fetchAudioBytes(audio.url);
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
    } catch (e) {
      final sub = _sub;
      final player = _player;
      _sub = null;
      _player = null;
      if (mounted) {
        setState(() {
          _isLoadingAudio = false;
          _playbackError = e is VoicePlayerException
              ? e.message
              : 'Could not play audio. Tap to retry.';
        });
      }
      await sub?.cancel();
      await player?.dispose();
    }
  }

  Future<void> _retryProcessing() async {
    if (_isRetrying) return;

    setState(() {
      _isRetrying = true;
      _retryError = null;
    });

    try {
      final updated =
          await widget.appState.retryVoiceProcessing(widget.message.id);
      if (!mounted) return;
      setState(() => _isRetrying = false);
      widget.onMessageUpdated?.call(updated);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isRetrying = false;
        _retryError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isRetrying = false;
        _retryError = 'Could not retry right now. Please try again.';
      });
    }
  }

  String _languageDisplay(String? code) {
    return switch (code) {
      'en' => 'English',
      'fil' => 'Filipino',
      'hil' => 'Hiligaynon',
      'mixed' => 'Mixed',
      _ => 'Original',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final bubbleColor =
        widget.isMe ? colors.sentBubble : colors.receivedBubble;
    final textColor =
        widget.isMe ? colors.sentBubbleText : colors.receivedBubbleText;

    final maxBubbleWidth = MediaQuery.sizeOf(context).width * 0.78;
    final clampedWidth = maxBubbleWidth > 360 ? 360.0 : maxBubbleWidth;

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
    final hasActivePosition = _playback.isPlaying || positionMs > 0;
    final timeStyle = AppTypography.labelMedium(
      color: textColor.withValues(alpha: 0.82),
    ).copyWith(
      fontSize: 11,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final transcriptSection = _buildTranscriptSection(textColor);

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
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        InkWell(
                          onTap: _isLoadingAudio ? null : _togglePlayPause,
                          customBorder: const CircleBorder(),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 38,
                            height: 38,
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
                                    size: 22,
                                    color: widget.isMe
                                        ? textColor
                                        : bubbleColor,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              VoiceWaveform(
                                activeColor: textColor,
                                inactiveColor:
                                    textColor.withValues(alpha: 0.30),
                                progress: progress,
                                barCount: 22,
                                height: 26,
                              ),
                              const SizedBox(height: 5),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 2.5,
                                  backgroundColor:
                                      textColor.withValues(alpha: 0.18),
                                  valueColor:
                                      AlwaysStoppedAnimation<Color>(textColor),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Text(
                                      hasActivePosition
                                          ? DateFormatters.formatDuration(
                                              positionMs)
                                          : 'Voice message',
                                      style: timeStyle,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    DateFormatters.formatDuration(totalMs),
                                    style: timeStyle,
                                  ),
                                ],
                              ),
                            ],
                          ),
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
                    if (transcriptSection != null) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Divider(
                          height: 1,
                          color: textColor.withValues(alpha: 0.18),
                        ),
                      ),
                      transcriptSection,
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

  Widget? _buildTranscriptSection(Color textColor) {
    final msg = widget.message;
    final subtleColor = textColor.withValues(alpha: 0.78);

    return switch (msg.processingStatus) {
      VoiceProcessingStatus.pending => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.schedule_rounded, size: 13, color: subtleColor),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Queued for transcription...',
                style: AppTypography.labelMedium(color: subtleColor)
                    .copyWith(fontSize: 12),
              ),
            ),
          ],
        ),
      VoiceProcessingStatus.processing => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.6,
                color: subtleColor,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Transcribing voice message...',
                style: AppTypography.labelMedium(color: subtleColor)
                    .copyWith(fontSize: 12),
              ),
            ),
          ],
        ),
      VoiceProcessingStatus.failed => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _retryError ??
                  msg.processingError ??
                  'Could not transcribe voice message.',
              style: AppTypography.labelMedium(color: subtleColor)
                  .copyWith(fontSize: 12),
            ),
            const SizedBox(height: 6),
            InkWell(
              onTap: _isRetrying ? null : _retryProcessing,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: textColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isRetrying) ...[
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.6,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ] else ...[
                      Icon(Icons.refresh_rounded, size: 14, color: textColor),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      _isRetrying ? 'Retrying...' : 'Retry',
                      style: AppTypography.labelMedium(color: textColor)
                          .copyWith(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      VoiceProcessingStatus.completed => _buildCompletedContent(textColor),
      VoiceProcessingStatus.none => null,
    };
  }

  Widget _buildCompletedContent(Color textColor) {
    final msg = widget.message;
    final subtleColor = textColor.withValues(alpha: 0.78);
    final transcript = (msg.transcript ?? '').trim();
    final translationText = (msg.translation?.text ?? '').trim();

    if (transcript.isEmpty && translationText.isEmpty) {
      return Text(
        'No transcript available.',
        style:
            AppTypography.labelMedium(color: subtleColor).copyWith(fontSize: 12),
      );
    }

    final hasTranslation = translationText.isNotEmpty;
    final primaryText = hasTranslation ? translationText : transcript;
    final primaryLabel = hasTranslation
        ? 'Translated (${_languageDisplay(msg.translation?.targetLanguage)})'
        : _languageDisplay(msg.detectedLanguage);

    final isLong = primaryText.length > _collapseThreshold;
    final displayedPrimary = isLong && !_isExpanded
        ? '${primaryText.substring(0, _collapseThreshold).trimRight()}...'
        : primaryText;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          primaryLabel,
          style: AppTypography.labelMedium(color: subtleColor)
              .copyWith(fontSize: 11),
        ),
        const SizedBox(height: 3),
        Text(
          displayedPrimary,
          style: AppTypography.bodyMedium(color: textColor),
        ),
        if (isLong || (hasTranslation && transcript.isNotEmpty)) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              if (isLong)
                InkWell(
                  onTap: () => setState(() => _isExpanded = !_isExpanded),
                  child: Text(
                    _isExpanded ? 'Show less' : 'Show more',
                    style: AppTypography.labelMedium(color: textColor).copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.underline,
                      decorationColor: textColor,
                    ),
                  ),
                ),
              if (hasTranslation && transcript.isNotEmpty)
                InkWell(
                  onTap: () => setState(() => _showOriginal = !_showOriginal),
                  child: Text(
                    _showOriginal ? 'Hide original' : 'Show original',
                    style: AppTypography.labelMedium(color: textColor).copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.underline,
                      decorationColor: textColor,
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (_showOriginal && hasTranslation && transcript.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: textColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Original (${_languageDisplay(msg.detectedLanguage)})',
                  style: AppTypography.labelMedium(color: subtleColor)
                      .copyWith(fontSize: 11),
                ),
                const SizedBox(height: 2),
                Text(
                  transcript,
                  style: AppTypography.bodyMedium(color: textColor)
                      .copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
