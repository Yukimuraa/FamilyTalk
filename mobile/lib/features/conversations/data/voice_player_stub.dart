import 'dart:async';
import 'dart:typed_data';
import 'package:just_audio/just_audio.dart';
import 'voice_player_service.dart';

VoicePlayerService createVoicePlayerImpl() => JustAudioVoicePlayerService();

/// Native Android/iOS [VoicePlayerService] backed by `just_audio`.
class JustAudioVoicePlayerService implements VoicePlayerService {
  JustAudioVoicePlayerService({AudioPlayer? player})
      : _player = player ?? AudioPlayer() {
    _sub = _player.playerStateStream.listen((_) => _emit());
    _posSub = _player.positionStream.listen((_) => _emit());
    _durSub = _player.durationStream.listen((_) => _emit());
  }

  final AudioPlayer _player;
  final StreamController<VoicePlaybackState> _controller =
      StreamController<VoicePlaybackState>.broadcast();

  StreamSubscription<PlayerState>? _sub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;

  @override
  Stream<VoicePlaybackState> get stateStream => _controller.stream;

  void _emit() {
    if (_controller.isClosed) return;
    final state = _player.playerState;
    _controller.add(
      VoicePlaybackState(
        isPlaying: state.playing &&
            state.processingState != ProcessingState.completed,
        isCompleted: state.processingState == ProcessingState.completed,
        position: _player.position,
        duration: _player.duration ?? Duration.zero,
      ),
    );
  }

  @override
  Future<void> loadBytes(Uint8List bytes, String mimeType) async {
    final uri = Uri.dataFromBytes(bytes, mimeType: mimeType);
    await _player.setAudioSource(AudioSource.uri(uri));
    _emit();
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() async {
    await _sub?.cancel();
    await _posSub?.cancel();
    await _durSub?.cancel();
    await _controller.close();
    await _player.dispose();
  }
}
