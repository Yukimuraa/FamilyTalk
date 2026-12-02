import 'dart:async';
import 'dart:typed_data';
import 'voice_player_stub.dart'
    if (dart.library.js_interop) 'voice_player_web.dart' as platform;

/// Exception thrown when audio loading or playback fails.
class VoicePlayerException implements Exception {
  VoicePlayerException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Playback state snapshot for a voice message or recording preview.
class VoicePlaybackState {
  const VoicePlaybackState({
    this.isPlaying = false,
    this.isCompleted = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
  });

  final bool isPlaying;
  final bool isCompleted;
  final Duration position;
  final Duration duration;
}

/// Abstraction over audio playback for testability and cross-platform support.
abstract class VoicePlayerService {
  Stream<VoicePlaybackState> get stateStream;
  Future<void> loadBytes(Uint8List bytes, String mimeType);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> stop();
  Future<void> dispose();
}

/// Creates the platform-appropriate [VoicePlayerService]:
/// - Chrome / Flutter Web: native `HTMLAudioElement` + `Blob` URL
/// - Android / iOS: `just_audio`
VoicePlayerService createPlatformVoicePlayer() =>
    platform.createVoicePlayerImpl();
