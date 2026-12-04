import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import '../constants/api_constants.dart';

/// Structured exception representing an API or network failure.
class ApiException implements Exception {
  ApiException({
    required this.message,
    this.statusCode,
    this.fieldErrors = const {},
  });

  final String message;
  final int? statusCode;
  final Map<String, String> fieldErrors;

  @override
  String toString() => message;
}

/// Lightweight HTTP client for communicating with the Laravel REST API.
class ApiClient {
  ApiClient({http.Client? httpClient, String? baseUrl})
      : _http = httpClient ?? http.Client(),
        _baseUrl = baseUrl ?? ApiConstants.baseUrl;

  final http.Client _http;
  final String _baseUrl;

  Future<Map<String, dynamic>> get(
    String path, {
    String? token,
  }) {
    return _send(
      () => _http.get(
        _uri(path),
        headers: _headers(token),
      ),
    );
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) {
    return _send(
      () => _http.post(
        _uri(path),
        headers: _headers(token),
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) {
    return _send(
      () => _http.patch(
        _uri(path),
        headers: _headers(token),
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) {
    return _send(
      () => _http.put(
        _uri(path),
        headers: _headers(token),
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) {
    return _send(
      () => _http.delete(
        _uri(path),
        headers: _headers(token),
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<Uint8List> getBytes(
    String path, {
    String? token,
  }) async {
    try {
      final response = await _http
          .get(
            _uri(path),
            headers: {
              'Accept': '*/*',
              if (token != null && token.isNotEmpty)
                'Authorization': 'Bearer $token',
            },
          )
          .timeout(ApiConstants.requestTimeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response.bodyBytes;
      }

      throw _buildException(response.statusCode, _decodeJson(response.body));
    } on TimeoutException {
      throw ApiException(
        message: 'Loading audio took too long. Please try again.',
      );
    } on http.ClientException {
      throw ApiException(
        message: 'Could not connect to the FamilyTalk server.',
      );
    }
  }

  Future<Map<String, dynamic>> postMultipart(
    String path, {
    required String fieldName,
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    Map<String, String> fields = const {},
    String? token,
  }) async {
    try {
      final request = http.MultipartRequest('POST', _uri(path));
      request.headers['Accept'] = 'application/json';
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      request.fields.addAll(fields);
      final parsedContentType = _safeMediaType(mimeType);
      request.files.add(
        http.MultipartFile.fromBytes(
          fieldName,
          bytes,
          filename: filename,
          contentType: parsedContentType,
        ),
      );

      final streamed =
          await _http.send(request).timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamed);
      final decoded = _decodeJson(response.body);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }

      if (kDebugMode) {
        debugPrint(
          '[ApiClient] Multipart POST $path failed (HTTP ${response.statusCode})',
        );
      }

      throw _buildException(response.statusCode, decoded);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
        message: 'Uploading took too long. Please try again.',
      );
    } on http.ClientException catch (e) {
      if (kDebugMode) {
        debugPrint('[ApiClient] Multipart ClientException on $path: $e');
      }
      throw ApiException(
        message: 'Could not connect to the FamilyTalk server.',
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ApiClient] Unexpected multipart error on $path: $e');
      }
      throw ApiException(
        message: 'Upload failed before reaching the server. Please try again.',
      );
    }
  }

  MediaType _safeMediaType(String rawMimeType) {
    final trimmed = rawMimeType.trim();
    if (trimmed.isNotEmpty) {
      try {
        return MediaType.parse(trimmed);
      } on FormatException {
        // Fall back to octet-stream when platform MIME metadata is malformed.
      }
    }
    return MediaType('application', 'octet-stream');
  }

  Uri _uri(String path) {
    final normalized = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$_baseUrl$normalized');
  }

  Map<String, String> _headers(String? token) {
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() requestFn,
  ) async {
    try {
      final response = await requestFn().timeout(ApiConstants.requestTimeout);
      final decoded = _decodeJson(response.body);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }

      throw _buildException(response.statusCode, decoded);
    } on TimeoutException {
      throw ApiException(
        message: 'The server took too long to respond. Please try again.',
      );
    } on http.ClientException {
      throw ApiException(
        message: 'Could not connect to the FamilyTalk server.',
      );
    }
  }

  Map<String, dynamic> _decodeJson(String body) {
    if (body.trim().isEmpty) return const {};
    try {
      final parsed = jsonDecode(body);
      if (parsed is Map<String, dynamic>) return parsed;
      return const {};
    } on FormatException {
      return const {};
    }
  }

  ApiException _buildException(int statusCode, Map<String, dynamic> body) {
    final errors = <String, String>{};
    if (body['code'] != null) {
      errors['code'] = body['code'].toString();
    }
    final rawErrors = body['errors'];
    if (rawErrors is Map<String, dynamic>) {
      for (final entry in rawErrors.entries) {
        final value = entry.value;
        if (value is List && value.isNotEmpty) {
          errors[entry.key] = value.first.toString();
        } else if (value != null) {
          errors[entry.key] = value.toString();
        }
      }
    }

    final firstFieldError =
        errors.values.isNotEmpty ? errors.values.first : null;
    final defaultMessage = switch (statusCode) {
      401 => 'Your session has expired. Please sign in again.',
      403 => 'You do not have permission to perform this action.',
      413 => 'The selected file is too large to upload.',
      >= 500 => 'Server error while processing your request (HTTP $statusCode).',
      _ => 'Something went wrong (HTTP $statusCode).',
    };

    final message =
        body['message']?.toString() ?? firstFieldError ?? defaultMessage;

    return ApiException(
      message: message,
      statusCode: statusCode,
      fieldErrors: errors,
    );
  }
}
