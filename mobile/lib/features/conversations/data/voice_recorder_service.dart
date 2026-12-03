import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'audio_platform.dart';

/// Result of a completed voice recording ready for preview or upload.
class RecordedAudio {
  const RecordedAudio({
    required this.bytes,
    required this.mimeType,
    required this.durationMs,
    this.tempPath,
  });

  final Uint8List bytes;
  final String mimeType;
  final int durationMs;
  final String? tempPath;
}

/// Exception thrown when microphone permission or recording fails.
class VoiceRecorderException implements Exception {
  VoiceRecorderException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Abstraction over audio recording for testability and cross-platform support.
abstract class VoiceRecorderService {
  Future<bool> startRecording();
  Future<RecordedAudio?> stopRecording({required int elapsedMs});
  Future<void> cancelRecording();
  Future<void> cleanupTemp(String? tempPath);
  Future<void> dispose();
}

/// Cross-platform [VoiceRecorderService] backed by `package:record`.
class RecordVoiceRecorderService implements VoiceRecorderService {
  RecordVoiceRecorderService({AudioRecorder? recorder})
      : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;
  String? _activePath;

  @override
  Future<bool> startRecording() async {
    final granted = await _recorder.hasPermission();
    if (!granted) {
      return false;
    }

    final outputPath = await createTempRecordingPath();

    const config = RecordConfig(
      encoder: kIsWeb ? AudioEncoder.opus : AudioEncoder.aacLc,
      bitRate: 64000,
      sampleRate: kIsWeb ? 48000 : 44100,
    );

    debugPrint(
      '[VoiceRecorder] start encoder=${config.encoder} '
      'bitRate=${config.bitRate} sampleRate=${config.sampleRate}',
    );
    await _recorder.start(config, path: outputPath);
    _activePath = outputPath;
    return true;
  }

  @override
  Future<RecordedAudio?> stopRecording({required int elapsedMs}) async {
    final path = await _recorder.stop();
    final targetPath = (path != null && path.isNotEmpty) ? path : _activePath;
    _activePath = null;

    if (targetPath == null || targetPath.isEmpty) {
      return null;
    }

    final bytes = await readRecordedAudioBytes(targetPath);
    if (bytes.isEmpty) {
      await cleanupRecordedAudio(targetPath);
      throw VoiceRecorderException('Recorded audio was empty. Please try again.');
    }

    final mimeType = defaultRecordingMimeType();
    final durationMs = elapsedMs < 500 ? 500 : elapsedMs;
    debugPrint(
      '[VoiceRecorder] stop mime=$mimeType bytes=${bytes.length} '
      'durationMs=$durationMs elapsedMs=$elapsedMs path=$targetPath',
    );

    return RecordedAudio(
      bytes: bytes,
      mimeType: mimeType,
      durationMs: durationMs,
      tempPath: targetPath,
    );
  }

  @override
  Future<void> cancelRecording() async {
    try {
      final path = await _recorder.stop();
      await cleanupRecordedAudio(path ?? _activePath);
    } finally {
      _activePath = null;
    }
  }

  @override
  Future<void> cleanupTemp(String? tempPath) async {
    await cleanupRecordedAudio(tempPath);
  }

  @override
  Future<void> dispose() async {
    await cleanupRecordedAudio(_activePath);
    _activePath = null;
    await _recorder.dispose();
  }
}
