import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

Future<String> createTempRecordingPath() async => '';

Future<Uint8List> readRecordedAudioBytes(String path) async {
  final response = await http.get(Uri.parse(path));
  return response.bodyBytes;
}

Future<void> cleanupRecordedAudio(String? path) async {
  if (path == null || path.isEmpty) return;
  if (path.startsWith('blob:')) {
    web.URL.revokeObjectURL(path);
  }
}

String defaultRecordingMimeType() => 'audio/webm';
