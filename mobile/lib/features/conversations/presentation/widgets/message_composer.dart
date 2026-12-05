import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../app/app_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/date_formatters.dart';
import '../../../../core/widgets/ft_card.dart';
import '../../data/conversation_models.dart';
import '../../data/voice_player_service.dart';
import '../../data/voice_recorder_service.dart';
import 'emoji_picker_sheet.dart';
import 'voice_waveform.dart';

enum _ComposerMode { text, recording, preview }

/// Rounded Instagram-inspired bottom composer supporting text and voice messages.
class MessageComposer extends StatefulWidget {
  const MessageComposer({
    super.key,
    required this.controller,
    required this.isSending,
    required this.onSend,
    required this.createRecorder,
    required this.createPlayer,
    required this.onSendVoice,
    this.onPickImage,
    this.onSendImage,
    this.focusNode,
    this.replyingTo,
    this.onCancelReply,
    this.onRewritePressed,
    this.errorMessage,
  });

  final TextEditingController controller;
  final bool isSending;
  final VoidCallback onSend;
  final VoiceRecorderService Function() createRecorder;
  final VoicePlayerService Function() createPlayer;
  final Future<void> Function(RecordedAudio audio) onSendVoice;
  final Future<PickedImageData?> Function(ImageSource source)? onPickImage;
  final Future<void> Function(PickedImageData image)? onSendImage;
  final FocusNode? focusNode;
  final ChatMessage? replyingTo;
  final VoidCallback? onCancelReply;
  final VoidCallback? onRewritePressed;
  final String? errorMessage;

  @override
  State<MessageComposer> createState() => _MessageComposerState();
}

class _MessageComposerState extends State<MessageComposer>
    with SingleTickerProviderStateMixin {
  _ComposerMode _mode = _ComposerMode.text;
  bool _hasText = false;

  late final AnimationController _recordingAnimController;
  VoiceRecorderService? _recorder;
  Timer? _timer;
  int _elapsedMs = 0;

  RecordedAudio? _recordedAudio;
  VoicePlayerService? _previewPlayer;
  StreamSubscription<VoicePlaybackState>? _previewSub;
  VoicePlaybackState _previewState = const VoicePlaybackState();

  bool _isUploadingVoice = false;
  PickedImageData? _pendingImage;
  bool _isUploadingImage = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    _recordingAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _hasText = widget.controller.text.trim().isNotEmpty;
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant MessageComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
      _hasText = widget.controller.text.trim().isNotEmpty;
    }
  }

  @override
  void dispose() {
    debugPrint('[ComposerPreview] widget dispose');
    widget.controller.removeListener(_onTextChanged);
    _recordingAnimController.dispose();
    _timer?.cancel();
    _previewSub?.cancel();
    _previewPlayer?.dispose();
    _recorder?.cleanupTemp(_recordedAudio?.tempPath);
    _recorder?.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final next = widget.controller.text.trim().isNotEmpty;
    if (next != _hasText) {
      setState(() => _hasText = next);
    }
  }

  Future<void> _startRecording() async {
    setState(() => _localError = null);

    try {
      final recorder = _recorder ?? widget.createRecorder();
      _recorder = recorder;

      final granted = await recorder.startRecording();
      if (!mounted) return;

      if (!granted) {
        setState(() {
          _localError =
              'Microphone permission is required to record a voice message.';
        });
        return;
      }

      _timer?.cancel();
      _elapsedMs = 0;
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted) return;
        setState(() => _elapsedMs += 200);
        if (_elapsedMs >= 180000) {
          _stopRecording();
        }
      });

      _recordingAnimController.repeat();
      setState(() => _mode = _ComposerMode.recording);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _localError =
            'Could not access microphone. Check browser or device permissions.';
      });
    }
  }

  Future<void> _stopRecording() async {
    _timer?.cancel();
    _recordingAnimController.stop();
    try {
      final result = await _recorder?.stopRecording(elapsedMs: _elapsedMs);
      if (!mounted) return;

      if (result == null) {
        setState(() {
          _mode = _ComposerMode.text;
          _localError = 'Recording could not be captured. Please try again.';
        });
        return;
      }

      setState(() {
        _recordedAudio = result;
        _mode = _ComposerMode.preview;
        _localError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _mode = _ComposerMode.text;
        _localError = e.toString();
      });
    }
  }

  Future<void> _cancelRecording() async {
    _timer?.cancel();
    _recordingAnimController.stop();
    await _recorder?.cancelRecording();
    if (!mounted) return;
    setState(() {
      _mode = _ComposerMode.text;
      _elapsedMs = 0;
      _localError = null;
    });
  }

  Future<void> _togglePreviewPlayback() async {
    final audio = _recordedAudio;
    if (audio == null) return;
    debugPrint(
      '[ComposerPreview] _togglePreviewPlayback '
      'playing=${_previewState.isPlaying} completed=${_previewState.isCompleted} '
      'hasPlayer=${_previewPlayer != null}',
    );

    setState(() => _localError = null);

    try {
      if (_previewState.isPlaying) {
        await _previewPlayer?.pause();
        return;
      }

      if (_previewPlayer == null) {
        final player = widget.createPlayer();
        _previewPlayer = player;
        _previewSub?.cancel();
        _previewSub = player.stateStream.listen((state) {
          if (!mounted) return;
          setState(() => _previewState = state);
        });
        await player.loadBytes(audio.bytes, audio.mimeType);
      } else if (_previewState.isCompleted) {
        await _previewPlayer!.seek(Duration.zero);
      }

      await _previewPlayer!.play();
    } catch (e) {
      final sub = _previewSub;
      final player = _previewPlayer;
      _previewSub = null;
      _previewPlayer = null;
      _previewState = const VoicePlaybackState();
      if (mounted) {
        setState(() {
          _localError = e is VoicePlayerException
              ? e.message
              : 'Could not play preview audio. Please try again.';
        });
      }
      await player?.dispose();
      await sub?.cancel();
    }
  }

  Future<void> _discardPreview() async {
    debugPrint('[ComposerPreview] _discardPreview');
    await _previewSub?.cancel();
    await _previewPlayer?.dispose();
    _previewPlayer = null;
    _previewState = const VoicePlaybackState();

    await _recorder?.cleanupTemp(_recordedAudio?.tempPath);
    if (!mounted) return;
    setState(() {
      _recordedAudio = null;
      _mode = _ComposerMode.text;
      _localError = null;
    });
  }

  Future<void> _sendPreview() async {
    final audio = _recordedAudio;
    if (audio == null || _isUploadingVoice) return;
    debugPrint('[ComposerPreview] _sendPreview');

    await _previewPlayer?.stop();
    setState(() {
      _isUploadingVoice = true;
      _localError = null;
    });

    try {
      await widget.onSendVoice(audio);
      await _previewSub?.cancel();
      await _previewPlayer?.dispose();
      _previewPlayer = null;
      _previewState = const VoicePlaybackState();
      await _recorder?.cleanupTemp(audio.tempPath);
      if (!mounted) return;
      setState(() {
        _recordedAudio = null;
        _isUploadingVoice = false;
        _mode = _ComposerMode.text;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isUploadingVoice = false;
        _localError = e.toString();
      });
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = widget.onPickImage;
    if (picker == null || _isUploadingImage || widget.isSending) return;
    setState(() => _localError = null);

    try {
      final picked = await picker(source);
      if (!mounted || picked == null) return;
      setState(() {
        _pendingImage = picked;
        _localError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _localError = e.toString());
    }
  }

  void _cancelImagePreview() {
    if (_isUploadingImage) return;
    setState(() {
      _pendingImage = null;
      _localError = null;
    });
  }

  Future<void> _sendSelectedImage() async {
    final image = _pendingImage;
    final sender = widget.onSendImage;
    if (image == null || sender == null || _isUploadingImage) return;

    setState(() {
      _isUploadingImage = true;
      _localError = null;
    });

    try {
      await sender(image);
      if (!mounted) return;
      setState(() {
        _pendingImage = null;
        _isUploadingImage = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isUploadingImage = false;
        _localError = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;
    final bannerMessage = _localError ?? widget.errorMessage;

    return Container(
      color: colors.background,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (bannerMessage != null) ...[
            FtBanner(message: bannerMessage),
            const SizedBox(height: AppSpacing.xs),
          ],
          if (widget.replyingTo != null) ...[
            _buildReplyPreview(colors, widget.replyingTo!),
            const SizedBox(height: AppSpacing.xs),
          ],
          if (_pendingImage != null)
            _buildImagePreviewBar(colors)
          else
            switch (_mode) {
              _ComposerMode.text => _buildTextBar(colors),
              _ComposerMode.recording => _buildRecordingBar(colors),
              _ComposerMode.preview => _buildPreviewBar(colors),
            },
        ],
      ),
    );
  }

  Widget _buildReplyPreview(FamilyTalkColors colors, ChatMessage target) {
    final String previewText;
    if (target.isVoice) {
      final transcript = (target.transcript ?? '').trim();
      previewText = transcript.isNotEmpty ? transcript : 'Voice message';
    } else if (target.isImage) {
      previewText = 'Photo';
    } else {
      previewText = target.body.trim();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.secondaryBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 30,
            decoration: BoxDecoration(
              color: colors.chatAccent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Replying to ${target.sender.name}',
                  style: AppTypography.labelMedium(color: colors.chatAccent)
                      .copyWith(fontSize: 11.5, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  previewText,
                  style: AppTypography.bodyMedium(color: colors.secondaryText)
                      .copyWith(fontSize: 12.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: widget.onCancelReply,
            tooltip: 'Cancel reply',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            icon: Icon(Icons.close_rounded, size: 17, color: colors.secondaryText),
          ),
        ],
      ),
    );
  }

  Widget _buildTextBar(FamilyTalkColors colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: colors.secondaryBackground,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Builder(
              builder: (btnContext) => SizedBox(
                height: 38,
                width: 38,
                child: IconButton(
                  onPressed: widget.isSending
                      ? null
                      : () {
                          final box =
                              btnContext.findRenderObject() as RenderBox?;
                          final offset = box?.localToGlobal(
                            box.size.topLeft(Offset.zero),
                          );
                          showFamilyTalkEmojiPicker(
                            context: context,
                            controller: widget.controller,
                            anchorPosition: offset,
                          );
                        },
                  tooltip: 'Emoji',
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.sentiment_satisfied_alt_outlined,
                    size: 21,
                    color: colors.secondaryText,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: widget.focusNode,
              enabled: !widget.isSending,
              minLines: 1,
              maxLines: 5,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => widget.onSend(),
              style: AppTypography.bodyLarge(color: colors.primaryText),
              decoration: InputDecoration(
                hintText: 'Message...',
                hintStyle: AppTypography.bodyLarge(
                  color: colors.secondaryText,
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: 10,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          if (_hasText && !widget.isSending && widget.onRewritePressed != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 2, right: 2),
              child: SizedBox(
                height: 36,
                width: 36,
                child: IconButton(
                  onPressed: widget.onRewritePressed,
                  tooltip: 'Rewrite draft',
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.auto_fix_high_rounded,
                    size: 19,
                    color: colors.primaryText,
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: _hasText || widget.isSending
                ? _SendPillButton(
                    isLoading: widget.isSending,
                    onPressed: widget.isSending ? null : widget.onSend,
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.onPickImage != null) ...[
                        SizedBox(
                          height: 36,
                          width: 34,
                          child: IconButton(
                            onPressed: () => _pickImage(ImageSource.camera),
                            tooltip: 'Take photo',
                            padding: EdgeInsets.zero,
                            icon: Image.asset(
                              'assets/icons/composer/camera.png',
                              width: 20,
                              height: 20,
                              color: colors.primaryText,
                              colorBlendMode: BlendMode.srcIn,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.photo_camera_outlined,
                                size: 20,
                                color: colors.primaryText,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          height: 36,
                          width: 34,
                          child: IconButton(
                            onPressed: () => _pickImage(ImageSource.gallery),
                            tooltip: 'Choose photo',
                            padding: EdgeInsets.zero,
                            icon: Image.asset(
                              'assets/icons/composer/image.png',
                              width: 20,
                              height: 20,
                              color: colors.primaryText,
                              colorBlendMode: BlendMode.srcIn,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.image_outlined,
                                size: 20,
                                color: colors.primaryText,
                              ),
                            ),
                          ),
                        ),
                      ],
                      SizedBox(
                        height: 38,
                        width: 36,
                        child: IconButton(
                          onPressed: _startRecording,
                          tooltip: 'Record voice message',
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.mic_none_rounded,
                            size: 22,
                            color: colors.primaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordingBar(FamilyTalkColors colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: colors.secondaryBackground,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.chatAccent),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: _cancelRecording,
            tooltip: 'Cancel recording',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close_rounded, color: colors.primaryText, size: 20),
          ),
          const SizedBox(width: 4),
          FadeTransition(
            opacity: Tween<double>(begin: 0.35, end: 1.0)
                .animate(_recordingAnimController),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: colors.chatAccent,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            DateFormatters.formatDuration(_elapsedMs),
            style: AppTypography.labelMedium(color: colors.primaryText).copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: VoiceWaveform(
              activeColor: colors.chatAccent,
              inactiveColor: colors.chatAccent.withValues(alpha: 0.25),
              recordingAnimation: _recordingAnimController,
              barCount: 20,
              height: 20,
              barWidth: 2.5,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            height: 32,
            width: 32,
            child: FilledButton(
              onPressed: _stopRecording,
              style: FilledButton.styleFrom(
                backgroundColor: colors.chatAccent,
                foregroundColor: colors.chatAccentText,
                padding: EdgeInsets.zero,
                shape: const CircleBorder(),
                elevation: 0,
              ),
              child: const Icon(Icons.stop_rounded, size: 18),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewBar(FamilyTalkColors colors) {
    final recordedMs = _recordedAudio?.durationMs ?? 0;
    final playerDurationMs = _previewState.duration.inMilliseconds;
    final totalMs = playerDurationMs > 0 ? playerDurationMs : recordedMs;
    final positionMs = _previewState.position.inMilliseconds;
    final progress =
        totalMs > 0 ? (positionMs / totalMs).clamp(0.0, 1.0) : 0.0;
    final showPosition = _previewState.isPlaying || positionMs > 0;
    final durationLabel = showPosition
        ? DateFormatters.formatDuration(positionMs)
        : DateFormatters.formatDuration(totalMs);

    return Row(
      children: [
        IconButton(
          onPressed: _isUploadingVoice ? null : _discardPreview,
          tooltip: 'Discard recording',
          visualDensity: VisualDensity.compact,
          icon: Icon(
            Icons.delete_outline_rounded,
            color: colors.primaryText,
            size: 22,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            decoration: BoxDecoration(
              color: colors.chatAccent,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Tooltip(
                  message: _previewState.isPlaying
                      ? 'Pause preview'
                      : (_previewState.isCompleted
                          ? 'Replay preview'
                          : 'Play preview'),
                  child: InkWell(
                    onTap: _isUploadingVoice ? null : _togglePreviewPlayback,
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: colors.chatAccentText,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        _previewState.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: colors.chatAccent,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: VoiceWaveform(
                    activeColor: colors.chatAccentText,
                    inactiveColor:
                        colors.chatAccentText.withValues(alpha: 0.42),
                    progress: progress,
                    barCount: 22,
                    height: 20,
                    barWidth: 2.5,
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    durationLabel,
                    style: AppTypography.labelMedium(
                      color: colors.chatAccentText,
                    ).copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        _SendPillButton(
          isLoading: _isUploadingVoice,
          onPressed: _isUploadingVoice ? null : _sendPreview,
        ),
      ],
    );
  }

  Widget _buildImagePreviewBar(FamilyTalkColors colors) {
    final image = _pendingImage!;
    final sizeKb = (image.bytes.length / 1024).ceil();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.secondaryBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              image.bytes,
              width: 56,
              height: 56,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Ready to send photo',
                  style: AppTypography.labelLarge(color: colors.primaryText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${image.filename} · $sizeKb KB',
                  style: AppTypography.bodyMedium(color: colors.secondaryText)
                      .copyWith(fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _isUploadingImage ? null : _cancelImagePreview,
            tooltip: 'Cancel photo',
            icon: Icon(Icons.close_rounded, color: colors.secondaryText, size: 20),
          ),
          const SizedBox(width: 4),
          _SendPillButton(
            isLoading: _isUploadingImage,
            onPressed: _isUploadingImage ? null : _sendSelectedImage,
          ),
        ],
      ),
    );
  }
}

class _SendPillButton extends StatelessWidget {
  const _SendPillButton({
    required this.isLoading,
    required this.onPressed,
  });

  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.ftColors;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          width: 48,
          height: 36,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                colors.chatAccent,
                Color.lerp(colors.chatAccent, colors.chatAccentText, 0.14)!,
              ],
            ),
          ),
          child: Center(
            child: isLoading
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        colors.chatAccentText,
                      ),
                    ),
                  )
                : Transform.rotate(
                    angle: -0.42,
                    child: Icon(
                      Icons.send_rounded,
                      size: 17,
                      color: colors.chatAccentText,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
