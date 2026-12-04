import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;
import 'voice_player_service.dart';

VoicePlayerService createVoicePlayerImpl() => WebBlobVoicePlayerService();

enum _WebAudioEngine { none, webAudio, htmlBlob }

/// Browser-native [VoicePlayerService] using Web Audio API (`AudioContext` +
/// `decodeAudioData` + `AudioBufferSourceNode`) as the primary engine, with
/// `HTMLAudioElement` + `Blob` URL as a fallback if decoding fails.
class WebBlobVoicePlayerService implements VoicePlayerService {
  static int _nextInstanceId = 1;
  static const int _maxRecoveryAttempts = 3;

  WebBlobVoicePlayerService() : _id = _nextInstanceId++ {
    _diagWatch.start();
    _diag('ctor');
    _initHtmlAudioListeners();
  }

  final int _id;
  final web.HTMLAudioElement _audio = web.HTMLAudioElement();
  final StreamController<VoicePlaybackState> _controller =
      StreamController<VoicePlaybackState>.broadcast();
  final Stopwatch _diagWatch = Stopwatch();

  // Fallback HTMLAudioElement listeners
  late final JSFunction _onLoadedMetadata;
  late final JSFunction _onLoadedData;
  late final JSFunction _onCanPlay;
  late final JSFunction _onDurationChange;
  late final JSFunction _onTimeUpdate;
  late final JSFunction _onPlay;
  late final JSFunction _onPlaying;
  late final JSFunction _onWaiting;
  late final JSFunction _onStalled;
  late final JSFunction _onPause;
  late final JSFunction _onEnded;
  late final JSFunction _onError;

  // Web Audio API state
  web.AudioContext? _audioContext;
  web.AudioBuffer? _audioBuffer;
  web.AudioBufferSourceNode? _sourceNode;
  Timer? _positionTimer;
  double _startContextTime = 0.0;
  double _offsetSec = 0.0;
  int _sourceGeneration = 0;

  // Shared / fallback state
  _WebAudioEngine _engine = _WebAudioEngine.none;
  String? _blobUrl;
  bool _isDisposed = false;
  bool _isPlaying = false;
  bool _isCompleted = false;
  bool _intentionalPause = true;
  int _recoveryAttempts = 0;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  Stream<VoicePlaybackState> get stateStream => _controller.stream;

  void _initHtmlAudioListeners() {
    _onLoadedMetadata = ((web.Event _) {
      _diag('html:loadedmetadata');
      _updateHtmlDuration();
      _emit();
    }).toJS;
    _onLoadedData = ((web.Event _) {
      _diag('html:loadeddata');
    }).toJS;
    _onCanPlay = ((web.Event _) {
      _diag('html:canplay');
    }).toJS;
    _onDurationChange = ((web.Event _) {
      _diag('html:durationchange');
      _updateHtmlDuration();
      _emit();
    }).toJS;
    _onTimeUpdate = ((web.Event _) {
      if (_engine != _WebAudioEngine.htmlBlob) return;
      final seconds = _audio.currentTime;
      if (seconds.isFinite && seconds >= 0) {
        _position = Duration(milliseconds: (seconds * 1000).round());
      }
      _emit();
    }).toJS;
    _onPlay = ((web.Event _) {
      if (_engine != _WebAudioEngine.htmlBlob) return;
      _diag('html:play');
      _isPlaying = true;
      _isCompleted = false;
      _emit();
    }).toJS;
    _onPlaying = ((web.Event _) {
      if (_engine != _WebAudioEngine.htmlBlob) return;
      _diag('html:playing');
      _isPlaying = true;
      _isCompleted = false;
      _emit();
    }).toJS;
    _onWaiting = ((web.Event _) {
      _diag('html:waiting');
    }).toJS;
    _onStalled = ((web.Event _) {
      _diag('html:stalled');
    }).toJS;
    _onPause = ((web.Event _) {
      if (_engine != _WebAudioEngine.htmlBlob) return;
      _diag(
        'html:pause',
        'intentional=$_intentionalPause completed=$_isCompleted '
            'disposed=$_isDisposed attempts=$_recoveryAttempts/$_maxRecoveryAttempts',
      );
      if (_shouldAttemptHtmlPauseRecovery()) {
        _recoveryAttempts++;
        final attempt = _recoveryAttempts;
        _diag(
          'html:pause_recovery_attempt',
          'attempt=$attempt/$_maxRecoveryAttempts',
        );
        unawaited(_recoverHtmlPause(attempt));
        return;
      }
      if (!_isCompleted) {
        _isPlaying = false;
        _emit();
      }
    }).toJS;
    _onEnded = ((web.Event _) {
      if (_engine != _WebAudioEngine.htmlBlob) return;
      _diag('html:ended');
      _isPlaying = false;
      _isCompleted = true;
      if (_duration > Duration.zero) {
        _position = _duration;
      }
      _emit();
    }).toJS;
    _onError = ((web.Event _) {
      if (_engine != _WebAudioEngine.htmlBlob) return;
      _diag('html:error');
      _isPlaying = false;
      _emit();
    }).toJS;

    _audio.addEventListener('loadedmetadata', _onLoadedMetadata);
    _audio.addEventListener('loadeddata', _onLoadedData);
    _audio.addEventListener('canplay', _onCanPlay);
    _audio.addEventListener('durationchange', _onDurationChange);
    _audio.addEventListener('timeupdate', _onTimeUpdate);
    _audio.addEventListener('play', _onPlay);
    _audio.addEventListener('playing', _onPlaying);
    _audio.addEventListener('waiting', _onWaiting);
    _audio.addEventListener('stalled', _onStalled);
    _audio.addEventListener('pause', _onPause);
    _audio.addEventListener('ended', _onEnded);
    _audio.addEventListener('error', _onError);
  }

  void _diag(String label, [String extra = '']) {
    if (!kDebugMode) return;
    final msg = '[VoicePlayerWeb#$_id +${_diagWatch.elapsedMilliseconds}ms] '
        '$label engine=${_engine.name} '
        'pos=${_position.inMilliseconds}ms dur=${_duration.inMilliseconds}ms '
        'playing=$_isPlaying completed=$_isCompleted'
        '${extra.isEmpty ? '' : ' | $extra'}';
    debugPrint(msg);
    web.console.log(msg.toJS);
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

  web.AudioContext _ensureAudioContext() {
    final existing = _audioContext;
    if (existing != null && existing.state != 'closed') {
      return existing;
    }
    final created = web.AudioContext();
    _audioContext = created;
    return created;
  }

  double _currentWebAudioPositionSec() {
    final maxSec = _audioBuffer?.duration ?? (_duration.inMilliseconds / 1000.0);
    if (_isPlaying && _audioContext != null) {
      final elapsed = math.max(0.0, _audioContext!.currentTime - _startContextTime);
      return (_offsetSec + elapsed).clamp(0.0, maxSec > 0 ? maxSec : double.infinity);
    }
    return _offsetSec.clamp(0.0, maxSec > 0 ? maxSec : double.infinity);
  }

  void _startPositionTimer() {
    _positionTimer?.cancel();
    _positionTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (_isDisposed || !_isPlaying || _engine != _WebAudioEngine.webAudio) {
        return;
      }
      final posSec = _currentWebAudioPositionSec();
      _position = Duration(milliseconds: (posSec * 1000).round());
      _emit();
    });
  }

  void _stopPositionTimer() {
    _positionTimer?.cancel();
    _positionTimer = null;
  }

  void _stopWebAudioSource({required bool preserveOffset}) {
    _sourceGeneration++;
    _stopPositionTimer();
    final source = _sourceNode;
    _sourceNode = null;
    if (source != null) {
      source.onended = null;
      try {
        source.stop();
      } catch (_) {}
      try {
        source.disconnect();
      } catch (_) {}
    }
    if (!preserveOffset) {
      _offsetSec = 0.0;
    }
  }

  Future<void> _startWebAudioSource() async {
    final buffer = _audioBuffer;
    if (_isDisposed || buffer == null) {
      throw VoicePlayerException('No audio loaded.');
    }

    final ctx = _ensureAudioContext();
    if (ctx.state == 'suspended') {
      await ctx.resume().toDart;
    }
    if (_isDisposed || _audioBuffer == null || ctx.state == 'closed') {
      return;
    }

    _stopWebAudioSource(preserveOffset: true);

    final durSec = buffer.duration;
    _offsetSec = durSec > 0 ? _offsetSec.clamp(0.0, durSec) : 0.0;
    if (durSec > 0 && _offsetSec >= durSec) {
      _offsetSec = 0.0;
    }

    final source = ctx.createBufferSource();
    source.buffer = buffer;
    source.connect(ctx.destination);

    final generation = ++_sourceGeneration;
    source.onended = ((web.Event _) {
      if (_isDisposed || generation != _sourceGeneration || !_isPlaying) {
        return;
      }
      _sourceNode = null;
      _stopPositionTimer();
      _isPlaying = false;
      _isCompleted = true;
      _offsetSec = buffer.duration;
      _position = _duration;
      _diag('webAudio:ended');
      _emit();
    }).toJS;

    _sourceNode = source;
    _startContextTime = ctx.currentTime;
    source.start(0, _offsetSec);
    _isPlaying = true;
    _isCompleted = false;
    _position = Duration(milliseconds: (_offsetSec * 1000).round());
    _startPositionTimer();
    _diag('webAudio:started', 'offset=${_offsetSec.toStringAsFixed(3)}s');
    _emit();
  }

  void _logDecodedPcmSummary(web.AudioBuffer decoded) {
    if (!kDebugMode) return;
    try {
      final ch = decoded.getChannelData(0).toDart;
      final sr = decoded.sampleRate;
      final win = math.max(1, (sr * 0.25).round());
      final parts = <String>[];
      for (var i = 0; i < ch.length; i += win) {
        var sum = 0.0;
        final end = math.min(i + win, ch.length);
        for (var j = i; j < end; j++) {
          final v = ch[j];
          sum += v * v;
        }
        final rms = math.sqrt(sum / (end - i));
        parts.add('${(i / sr).toStringAsFixed(2)}s:${rms.toStringAsFixed(3)}');
      }
      _diag(
        'webAudio:decoded',
        'sr=${sr.toInt()} dur=${decoded.duration.toStringAsFixed(3)}s '
            'pcmRMS=${parts.join(' ')}',
      );
    } catch (_) {}
  }

  void _updateHtmlDuration() {
    final seconds = _audio.duration;
    if (seconds.isFinite && seconds > 0) {
      _duration = Duration(milliseconds: (seconds * 1000).round());
    }
  }

  bool _shouldAttemptHtmlPauseRecovery() {
    if (_intentionalPause || _isCompleted || _isDisposed || _blobUrl == null) {
      return false;
    }
    if (_recoveryAttempts >= _maxRecoveryAttempts) {
      return false;
    }
    final pos = _audio.currentTime;
    if (!pos.isFinite || pos < 0) return false;
    final dur = _audio.duration;
    if (dur.isFinite && dur > 0) {
      return pos < (dur - 0.15);
    }
    return !_audio.ended;
  }

  Future<void> _recoverHtmlPause(int attempt) async {
    if (_isDisposed || _intentionalPause || _isCompleted || _blobUrl == null) {
      return;
    }
    try {
      await _audio.play().toDart;
      if (_isDisposed || _intentionalPause || _isCompleted) {
        if (!_audio.paused) {
          _audio.pause();
        }
        return;
      }
      _diag('html:pause_recovery_success', 'attempt=$attempt');
    } catch (e) {
      _diag('html:pause_recovery_failed', 'attempt=$attempt error=$e');
      _isPlaying = false;
      _emit();
    }
  }

  void _revokeCurrentBlob() {
    _intentionalPause = true;
    final url = _blobUrl;
    if (url == null) return;
    _diag('html:revokeBlob', 'url=$url');
    _blobUrl = null;
    _audio.pause();
    _audio.removeAttribute('src');
    _audio.load();
    web.URL.revokeObjectURL(url);
  }

  Future<void> _loadHtmlBlobFallback(Uint8List bytes, String mimeType) async {
    final blob = web.Blob(
      <JSUint8Array>[bytes.toJS].toJS,
      web.BlobPropertyBag(type: mimeType),
    );
    final url = web.URL.createObjectURL(blob);
    _blobUrl = url;

    final readyCompleter = Completer<void>();
    late final JSFunction onCanPlayThrough;
    late final JSFunction onLoadError;

    void cleanupLoadListeners() {
      _audio.removeEventListener('canplaythrough', onCanPlayThrough);
      _audio.removeEventListener('error', onLoadError);
    }

    onCanPlayThrough = ((web.Event _) {
      cleanupLoadListeners();
      _updateHtmlDuration();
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

    _audio.addEventListener('canplaythrough', onCanPlayThrough);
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
  }

  @override
  Future<void> loadBytes(Uint8List bytes, String mimeType) async {
    if (_isDisposed) return;
    if (bytes.isEmpty) {
      throw VoicePlayerException('Audio recording is empty.');
    }

    _diag('loadBytes:start', 'bytes=${bytes.length} mime=$mimeType');
    _stopWebAudioSource(preserveOffset: false);
    _audioBuffer = null;
    _revokeCurrentBlob();
    _engine = _WebAudioEngine.none;
    _isPlaying = false;
    _isCompleted = false;
    _position = Duration.zero;
    _duration = Duration.zero;

    try {
      final ctx = _ensureAudioContext();
      final copy = Uint8List.fromList(bytes);
      final decoded = await ctx.decodeAudioData(copy.buffer.toJS).toDart;
      if (_isDisposed) return;

      _audioBuffer = decoded;
      _engine = _WebAudioEngine.webAudio;
      _offsetSec = 0.0;
      _duration = Duration(milliseconds: (decoded.duration * 1000).round());
      _logDecodedPcmSummary(decoded);
      _emit();
      return;
    } catch (e) {
      _diag('webAudio:decode_failed_fallback', 'error=$e');
      if (_isDisposed) return;
    }

    _engine = _WebAudioEngine.htmlBlob;
    await _loadHtmlBlobFallback(bytes, mimeType);
    _diag('html:loaded');
    _emit();
  }

  @override
  Future<void> play() async {
    if (_isDisposed || _engine == _WebAudioEngine.none) {
      throw VoicePlayerException('No audio loaded.');
    }

    if (_engine == _WebAudioEngine.webAudio) {
      if (_audioBuffer == null) {
        throw VoicePlayerException('No audio loaded.');
      }
      if (_isCompleted) {
        _offsetSec = 0.0;
        _position = Duration.zero;
        _isCompleted = false;
      }
      try {
        await _startWebAudioSource();
      } catch (e) {
        _isPlaying = false;
        _emit();
        throw VoicePlayerException('Browser blocked or failed playback: $e');
      }
      return;
    }

    if (_blobUrl == null) {
      throw VoicePlayerException('No audio loaded.');
    }
    _intentionalPause = false;
    _recoveryAttempts = 0;
    _diag('html:play_call');
    if (_isCompleted) {
      _audio.currentTime = 0;
      _position = Duration.zero;
      _isCompleted = false;
    }

    try {
      await _audio.play().toDart;
      _diag('html:play_resolved');
    } catch (e) {
      _intentionalPause = true;
      _isPlaying = false;
      _emit();
      throw VoicePlayerException('Browser blocked or failed playback: $e');
    }
  }

  @override
  Future<void> pause() async {
    if (_isDisposed) return;

    if (_engine == _WebAudioEngine.webAudio) {
      _offsetSec = _currentWebAudioPositionSec();
      _position = Duration(milliseconds: (_offsetSec * 1000).round());
      _stopWebAudioSource(preserveOffset: true);
      _isPlaying = false;
      _diag('webAudio:paused', 'offset=${_offsetSec.toStringAsFixed(3)}s');
      _emit();
      return;
    }

    _intentionalPause = true;
    _diag('html:pause_call');
    _audio.pause();
    _isPlaying = false;
    _emit();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_isDisposed) return;

    if (_engine == _WebAudioEngine.webAudio) {
      final maxSec = _audioBuffer?.duration ?? 0.0;
      final targetSec = maxSec > 0
          ? (position.inMilliseconds / 1000.0).clamp(0.0, maxSec)
          : math.max(0.0, position.inMilliseconds / 1000.0);
      final wasPlaying = _isPlaying;
      _offsetSec = targetSec;
      _position = Duration(milliseconds: (targetSec * 1000).round());
      if (_isCompleted && _position < _duration) {
        _isCompleted = false;
      }
      _diag('webAudio:seek', 'target=${targetSec.toStringAsFixed(3)}s');
      if (wasPlaying) {
        await _startWebAudioSource();
      } else {
        _emit();
      }
      return;
    }

    _diag('html:seek', 'targetMs=${position.inMilliseconds}');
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

    if (_engine == _WebAudioEngine.webAudio) {
      _stopWebAudioSource(preserveOffset: false);
      _isPlaying = false;
      _isCompleted = false;
      _position = Duration.zero;
      _diag('webAudio:stopped');
      _emit();
      return;
    }

    _intentionalPause = true;
    _diag('html:stop_call');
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
    _diag('dispose');
    _isDisposed = true;
    _intentionalPause = true;

    _stopWebAudioSource(preserveOffset: false);
    _audioBuffer = null;
    final ctx = _audioContext;
    _audioContext = null;
    if (ctx != null && ctx.state != 'closed') {
      unawaited(ctx.close().toDart.catchError((_) => null));
    }

    _audio.removeEventListener('loadedmetadata', _onLoadedMetadata);
    _audio.removeEventListener('loadeddata', _onLoadedData);
    _audio.removeEventListener('canplay', _onCanPlay);
    _audio.removeEventListener('durationchange', _onDurationChange);
    _audio.removeEventListener('timeupdate', _onTimeUpdate);
    _audio.removeEventListener('play', _onPlay);
    _audio.removeEventListener('playing', _onPlaying);
    _audio.removeEventListener('waiting', _onWaiting);
    _audio.removeEventListener('stalled', _onStalled);
    _audio.removeEventListener('pause', _onPause);
    _audio.removeEventListener('ended', _onEnded);
    _audio.removeEventListener('error', _onError);
    _revokeCurrentBlob();
    await _controller.close();
  }
}
