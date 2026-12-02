import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;
import 'voice_player_service.dart';

VoicePlayerService createVoicePlayerImpl() => WebBlobVoicePlayerService();

/// Browser-native [VoicePlayerService] using `HTMLAudioElement` and `Blob` URLs.
class WebBlobVoicePlayerService implements VoicePlayerService {
  WebBlobVoicePlayerService() {
    _onLoadedMetadata = ((web.Event _) {
      _updateDuration();
      _emit();
    }).toJS;
    _onDurationChange = ((web.Event _) {
      _updateDuration();
      _emit();
    }).toJS;
    _onTimeUpdate = ((web.Event _) {
      final seconds = _audio.currentTime;
      if (seconds.isFinite && seconds >= 0) {
        _position = Duration(milliseconds: (seconds * 1000).round());
      }
      _emit();
    }).toJS;
    _onPlay = ((web.Event _) {
      _isPlaying = true;
      _isCompleted = false;
      _emit();
    }).toJS;
    _onPause = ((web.Event _) {
      if (!_isCompleted) {
        _isPlaying = false;
        _emit();
      }
    }).toJS;
    _onEnded = ((web.Event _) {
      _isPlaying = false;
      _isCompleted = true;
      if (_duration > Duration.zero) {
        _position = _duration;
      }
      _emit();
    }).toJS;
    _onError = ((web.Event _) {
      _isPlaying = false;
      _emit();
    }).toJS;

    _audio.addEventListener('loadedmetadata', _onLoadedMetadata);
    _audio.addEventListener('durationchange', _onDurationChange);
    _audio.addEventListener('timeupdate', _onTimeUpdate);
    _audio.addEventListener('play', _onPlay);
    _audio.addEventListener('pause', _onPause);
    _audio.addEventListener('ended', _onEnded);
    _audio.addEventListener('error', _onError);
  }

  final web.HTMLAudioElement _audio = web.HTMLAudioElement();
  final StreamController<VoicePlaybackState> _controller =
      StreamController<VoicePlaybackState>.broadcast();

  late final JSFunction _onLoadedMetadata;
  late final JSFunction _onDurationChange;
  late final JSFunction _onTimeUpdate;
  late final JSFunction _onPlay;
  late final JSFunction _onPause;
  late final JSFunction _onEnded;
  late final JSFunction _onError;

  String? _blobUrl;
  bool _isDisposed = false;
  bool _isPlaying = false;
  bool _isCompleted = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  Stream<VoicePlaybackState> get stateStream => _controller.stream;

  void _updateDuration() {
    final seconds = _audio.duration;
    if (seconds.isFinite && seconds > 0) {
      _duration = Duration(milliseconds: (seconds * 1000).round());
    }
  }

  void _emit() {
    if (_controller.isClosed || _isDisposed) return;
    _controller.add(
      VoicePlaybackState(
        isPlaying: _isPlaying,
        isCompleted: _isCompleted,
        position: _position,
        duration: _duration,
      ),
    );
  }

  void _revokeCurrentBlob() {
    final url = _blobUrl;
    if (url == null) return;
    _blobUrl = null;
    _audio.pause();
    _audio.removeAttribute('src');
    _audio.load();
    web.URL.revokeObjectURL(url);
  }

  @override
  Future<void> loadBytes(Uint8List bytes, String mimeType) async {
    if (_isDisposed) return;
    if (bytes.isEmpty) {
      throw VoicePlayerException('Audio recording is empty.');
    }

    _revokeCurrentBlob();
    _isPlaying = false;
    _isCompleted = false;
    _position = Duration.zero;
    _duration = Duration.zero;

    final blob = web.Blob(
      <JSUint8Array>[bytes.toJS].toJS,
      web.BlobPropertyBag(type: mimeType),
    );
    final url = web.URL.createObjectURL(blob);
    _blobUrl = url;

    final readyCompleter = Completer<void>();
    late final JSFunction onCanPlay;
    late final JSFunction onLoadError;

    void cleanupLoadListeners() {
      _audio.removeEventListener('canplay', onCanPlay);
      _audio.removeEventListener('loadeddata', onCanPlay);
      _audio.removeEventListener('error', onLoadError);
    }

    onCanPlay = ((web.Event _) {
      cleanupLoadListeners();
      _updateDuration();
      if (!readyCompleter.isCompleted) {
        readyCompleter.complete();
      }
    }).toJS;

    onLoadError = ((web.Event _) {
      cleanupLoadListeners();
      if (!readyCompleter.isCompleted) {
        final msg = _audio.error?.message;
        readyCompleter.completeError(
          VoicePlayerException(
            (msg != null && msg.isNotEmpty)
                ? 'Could not decode audio: $msg'
                : 'Browser could not decode this audio format.',
          ),
        );
      }
    }).toJS;

    _audio.addEventListener('canplay', onCanPlay);
    _audio.addEventListener('loadeddata', onCanPlay);
    _audio.addEventListener('error', onLoadError);

    _audio.preload = 'auto';
    _audio.src = url;
    _audio.load();

    try {
      await readyCompleter.future.timeout(
        const Duration(seconds: 8),
        onTimeout: () {
          cleanupLoadListeners();
          throw VoicePlayerException('Timed out loading audio in browser.');
        },
      );
    } catch (_) {
      _revokeCurrentBlob();
      rethrow;
    }

    _emit();
  }

  @override
  Future<void> play() async {
    if (_isDisposed || _blobUrl == null) {
      throw VoicePlayerException('No audio loaded.');
    }
    if (_isCompleted) {
      _audio.currentTime = 0;
      _position = Duration.zero;
      _isCompleted = false;
    }

    try {
      await _audio.play().toDart;
    } catch (e) {
      _isPlaying = false;
      _emit();
      throw VoicePlayerException('Browser blocked or failed playback: $e');
    }
  }

  @override
  Future<void> pause() async {
    if (_isDisposed) return;
    _audio.pause();
    _isPlaying = false;
    _emit();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_isDisposed) return;
    _audio.currentTime = position.inMilliseconds / 1000.0;
    _position = position;
    if (_isCompleted && position < _duration) {
      _isCompleted = false;
    }
    _emit();
  }

  @override
  Future<void> stop() async {
    if (_isDisposed) return;
    _audio.pause();
    _audio.currentTime = 0;
    _isPlaying = false;
    _isCompleted = false;
    _position = Duration.zero;
    _emit();
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    _audio.removeEventListener('loadedmetadata', _onLoadedMetadata);
    _audio.removeEventListener('durationchange', _onDurationChange);
    _audio.removeEventListener('timeupdate', _onTimeUpdate);
    _audio.removeEventListener('play', _onPlay);
    _audio.removeEventListener('pause', _onPause);
    _audio.removeEventListener('ended', _onEnded);
    _audio.removeEventListener('error', _onError);
    _revokeCurrentBlob();
    await _controller.close();
  }
}
