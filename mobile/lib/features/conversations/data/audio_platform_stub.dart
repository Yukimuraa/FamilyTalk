import 'dart:io';
import 'dart:typed_data';

Future<String> createTempRecordingPath() async {
  final ts = DateTime.now().millisecondsSinceEpoch;
  return '${Directory.systemTemp.path}/ft_voice_$ts.m4a';
}

Future<Uint8List> readRecordedAudioBytes(String path) async {
  return File(path).readAsBytes();
}

Future<void> cleanupRecordedAudio(String? path) async {
  if (path == null || path.isEmpty) return;
  final file = File(path);
  if (await file.exists()) {
    await file.delete();
  }
}

String defaultRecordingMimeType() => 'audio/mp4';
