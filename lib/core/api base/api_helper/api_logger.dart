import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class ApiLogger extends Interceptor {
  static const _startedAtKey = '_apiLogStartedAt';
  static const _callerStackTraceKey = '_apiLogCallerStackTrace';
  static final _sensitiveKey = RegExp(
    r'authorization|cookie|token|password|secret|api[-_]?key',
    caseSensitive: false,
  );

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (kDebugMode) {
      options.extra[_startedAtKey] = DateTime.now();
      options.extra[_callerStackTraceKey] = StackTrace.current;
      _printBlock(
        title: 'API REQUEST',
        color: 36,
        lines: [
          '${options.method} ${_formatUri(options.uri)}',
          'Headers: ${_format(options.headers)}',
          if (options.queryParameters.isNotEmpty)
            'Query: ${_format(options.queryParameters)}',
          if (options.data != null) 'Body: ${_format(options.data)}',
        ],
      );
    }

    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    if (kDebugMode) {
      final options = response.requestOptions;
      final elapsed = _elapsed(options);
      final statusCode = response.statusCode;
      _printBlock(
        title: 'API RESPONSE',
        color: statusCode != null && statusCode >= 400 ? 31 : 32,
        lines: [
          '${options.method} ${_formatUri(options.uri)}',
          'Status: ${statusCode ?? 'unknown'} ${response.statusMessage ?? ''}'
              .trim(),
          'Duration: ${elapsed ?? 'unknown'}',
          if (response.data != null) 'Body: ${_format(response.data)}',
        ],
      );
      options.extra.remove(_startedAtKey);
      options.extra.remove(_callerStackTraceKey);
    }

    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (kDebugMode) {
      final options = err.requestOptions;
      final statusCode = err.response?.statusCode;
      final callerStackTrace =
          options.extra[_callerStackTraceKey] as StackTrace?;
      final stackTrace = _usefulStackTrace(err.stackTrace, callerStackTrace);
      _printBlock(
        title: 'API ERROR',
        color: 31,
        lines: [
          '${options.method} ${_formatUri(options.uri)}',
          'Status: ${statusCode ?? 'unavailable'}'
              '${err.response?.statusMessage == null ? '' : ' ${err.response!.statusMessage}'}',
          'Duration: ${_elapsed(options) ?? 'unknown'}',
          'Type: ${err.type.name}',
          'Message: ${err.message ?? err.error ?? 'No error message provided'}',
          if (err.response?.data != null)
            'Response: ${_format(err.response!.data)}',
          'Request origin: ${_sourceLocation(callerStackTrace) ?? 'not found in stack trace'}',
          'Stack trace:\n$stackTrace',
        ],
      );
      options.extra.remove(_startedAtKey);
      options.extra.remove(_callerStackTraceKey);
    }

    handler.next(err);
  }

  static void logProcessingError(
    Object error,
    StackTrace stackTrace, {
    Response<dynamic>? response,
  }) {
    if (!kDebugMode) return;

    final requestOptions = response?.requestOptions;
    final rootLocation = _sourceLocation(stackTrace);
    _printBlock(
      title: 'API PROCESSING ERROR',
      color: 31,
      lines: [
        if (requestOptions != null)
          '${requestOptions.method} ${_formatUri(requestOptions.uri)}',
        if (response != null)
          'Status: ${response.statusCode ?? 'unknown'} ${response.statusMessage ?? ''}'
              .trim(),
        'Error: ${error.runtimeType}: $error',
        'Root cause: ${rootLocation ?? 'not found in stack trace'}',
        'Stack trace:\n$stackTrace',
      ],
    );
  }

  static String? _elapsed(RequestOptions options) {
    final startedAt = options.extra.remove(_startedAtKey);
    if (startedAt is! DateTime) return null;

    return '${DateTime.now().difference(startedAt).inMilliseconds} ms';
  }

  static StackTrace _usefulStackTrace(
    StackTrace? errorStackTrace,
    StackTrace? callerStackTrace,
  ) {
    if (errorStackTrace != null &&
        _sourceLocation(errorStackTrace, appOnly: true) != null) {
      return errorStackTrace;
    }
    return callerStackTrace ?? errorStackTrace ?? StackTrace.current;
  }

  static String? _sourceLocation(
    StackTrace? stackTrace, {
    bool appOnly = false,
  }) {
    if (stackTrace == null) return null;

    String? fallback;
    for (final line in stackTrace.toString().split('\n')) {
      final openParen = line.lastIndexOf('(');
      final locationLine = openParen < 0 ? line : line.substring(openParen + 1);
      final match = RegExp(r'(.+\.dart):(\d+):(\d+)').firstMatch(locationLine);
      if (match == null) continue;

      final filePath = match.group(1)!;
      final normalizedPath = filePath.replaceAll('\\', '/');
      if (normalizedPath.contains('/api_logger.dart') ||
          normalizedPath.contains('/api_interceptor.dart') ||
          normalizedPath.contains('/api_method.dart') ||
          normalizedPath.contains('/api_call.dart') ||
          normalizedPath.contains('/api_helper.dart') ||
          normalizedPath.contains('/packages/dio/') ||
          normalizedPath.contains('package:dio/')) {
        continue;
      }

      final location = '$filePath:${match.group(2)}:${match.group(3)}';
      if (normalizedPath.contains('/lib/') ||
          normalizedPath.startsWith('package:project_structure/')) {
        return location;
      }
      if (appOnly) continue;
      fallback ??= location;
    }
    return fallback;
  }

  static String _format(Object? value) {
    final sanitized = _sanitize(value);
    final String formatted;
    try {
      formatted = const JsonEncoder.withIndent('  ').convert(sanitized);
    } on JsonUnsupportedObjectError {
      return sanitized.toString();
    }

    const maxLength = 12000;
    if (formatted.length <= maxLength) return formatted;
    return '${formatted.substring(0, maxLength)}\n... output truncated';
  }

  static String _formatUri(Uri uri) {
    final queryParameters = {
      for (final entry in uri.queryParametersAll.entries)
        entry.key: _sensitiveKey.hasMatch(entry.key)
            ? ['[REDACTED]']
            : entry.value,
    };
    return uri
        .replace(
          userInfo: uri.userInfo.isEmpty ? null : '[REDACTED]',
          queryParameters: queryParameters,
        )
        .toString();
  }

  static Object? _sanitize(Object? value) {
    if (value is FormData) {
      return {
        'fields': _sanitizeMap(value.fields),
        'files': value.files
            .map(
              (entry) => {'field': entry.key, 'filename': entry.value.filename},
            )
            .toList(),
      };
    }
    if (value is Map) return _sanitizeMap(value.entries);
    if (value is Iterable) return value.map(_sanitize).toList();
    if (value == null || value is num || value is bool || value is String) {
      return value;
    }
    return value.toString();
  }

  static Map<String, Object?> _sanitizeMap(Iterable entries) {
    return {
      for (final entry in entries)
        entry.key.toString(): _sensitiveKey.hasMatch(entry.key.toString())
            ? '[REDACTED]'
            : _sanitize(entry.value),
    };
  }

  static void _printBlock({
    required String title,
    required int color,
    required List<String> lines,
  }) {
    final output = StringBuffer()
      ..writeln(_color('========== $title ==========', color));
    for (final line in lines) {
      output.writeln('${_color('|', color)} $line');
    }
    output.write(_color('============================', color));
    debugPrint(output.toString());
  }

  static String _color(String value, int color) {
    return '\x1B[${color}m$value\x1B[0m';
  }
}
