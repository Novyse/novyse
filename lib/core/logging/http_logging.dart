import 'dart:convert';

import 'package:dio/dio.dart';

import 'body_shape.dart';
import 'correlation.dart';
import 'log.dart';
import 'log_events.dart';

/// Logs Dio calls without ever serializing a body.
class HttpLoggingInterceptor extends Interceptor {
  static const String _startedAt = 'novyse.log.startedAt';
  static const String _correlationKey = 'novyse.log.correlationId';
  static final String _correlationHeader = CorrelationId.header.toLowerCase();

  /// Bodies above this size get no byte count, to avoid a second encoding.
  static const int _maxBodyForBytes = 256 * 1024;

  /// Request headers that may be written.
  static const Set<String> allowedHeaders = <String>{
    'content-type',
    'accept',
    'content-length',
    'x-platform',
    'x-operating-system',
    'x-app-version',
    'user-agent',
  };

  static final RegExp _headerValue = RegExp(
    r'^[A-Za-z0-9_.,;:+/= ()-]{1,200}$',
  );

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_startedAt] = Stopwatch()..start();
    _ensureCorrelationId(options);

    final http = _httpBlock(options, status: null);
    final data = <String, Object?>{'http': http};

    final body = _shapeOf(options.data);
    if (body != null) data['request'] = body;

    final headers = _safeHeaders(options.headers);
    if (headers.isNotEmpty) data['headers'] = headers;

    AppLog.info(
      LogEvents.httpRequest,
      message: '${_method(options)} ${options.uri.path}',
      data: data,
    );

    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final options = response.requestOptions;
    final http = _httpBlock(options, status: response.statusCode, stop: true);

    final bytes = _byteLength(response.data);
    if (bytes != null) http['resBytes'] = bytes;

    final data = <String, Object?>{'http': http};

    final body = _shapeOf(options.data);
    if (body != null) data['request'] = body;

    final shape = _shapeOf(response.data);
    if (shape != null) data['response'] = shape;

    AppLog.info(
      LogEvents.httpResponse,
      message: '${_method(options)} ${options.uri.path} ${response.statusCode}',
      data: data,
    );

    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final options = err.requestOptions;
    final response = err.response;
    final cancelled = err.type == DioExceptionType.cancel;

    final http = _httpBlock(options, status: response?.statusCode, stop: true);
    http['transport'] = err.type.name;
    http['retryable'] = _retryable(err);

    if (response != null) {
      final bytes = _byteLength(response.data);
      if (bytes != null) http['resBytes'] = bytes;
    }

    final data = <String, Object?>{'http': http};

    final body = _shapeOf(options.data);
    if (body != null) data['request'] = body;

    final shape = _shapeOf(response?.data);
    if (shape != null) data['response'] = shape;

    final status = response?.statusCode;
    final message =
        '${_method(options)} ${options.uri.path} failed'
        '${status == null ? '' : ' ($status)'}';

    if (cancelled) {
      AppLog.warn(LogEvents.httpCancel, message: message, data: data, err: err);
    } else {
      AppLog.error(LogEvents.httpError, message: message, data: data, err: err);
    }

    handler.next(err);
  }

  static Map<String, Object?> _httpBlock(
    RequestOptions options, {
    required int? status,
    bool stop = false,
  }) {
    final http = <String, Object?>{
      'method': _method(options),
      'path': options.uri.path,
      'attempt': 1,
    };

    final correlationId = options.extra[_correlationKey];
    if (correlationId is String && correlationId.isNotEmpty) {
      http['correlationId'] = correlationId;
    }

    if (status != null) http['status'] = status;

    final watch = options.extra[_startedAt];
    if (watch is Stopwatch) {
      http['durationMs'] = watch.elapsedMilliseconds;
      if (stop) watch.stop();
    }

    final bytes = _requestBytes(options);
    if (bytes != null) http['reqBytes'] = bytes;

    return http;
  }

  static String _method(RequestOptions options) => options.method.toUpperCase();

  /// Sends the correlation identifier to the server and keeps it for the log.
  static void _ensureCorrelationId(RequestOptions options) {
    String? existing;

    for (final entry in options.headers.entries) {
      if (entry.key.toLowerCase() != _correlationHeader) continue;
      final value = entry.value?.toString().trim();
      if (value != null && value.isNotEmpty) {
        existing = value;
        break;
      }
    }

    final id = existing ?? CorrelationId.current ?? CorrelationId.newId();
    if (existing == null) {
      options.headers[CorrelationId.header] = id;
    }

    options.extra[_correlationKey] = id;
  }

  /// A 4xx or a cancel is not retryable; a timeout, a transport failure or a
  /// 5xx is.
  static bool _retryable(DioException err) {
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        return true;
      case DioExceptionType.badResponse:
        final status = err.response?.statusCode;
        return status != null && status >= 500;
      case DioExceptionType.badCertificate:
      case DioExceptionType.cancel:
      case DioExceptionType.transformTimeout:
        return false;
    }
  }

  static Map<String, Object?> _safeHeaders(Map<String, dynamic> headers) {
    final safe = <String, Object?>{};

    for (final entry in headers.entries) {
      final name = entry.key.toLowerCase();
      if (!allowedHeaders.contains(name)) continue;

      final value = entry.value;
      if (value == null) continue;

      final text = value is Iterable ? value.join(', ') : value.toString();
      if (text.isEmpty || !_headerValue.hasMatch(text)) continue;

      safe[name] = text.length > 128 ? text.substring(0, 128) : text;
    }

    return safe;
  }

  static int? _requestBytes(RequestOptions options) {
    final declared =
        options.headers['content-length'] ?? options.headers['Content-Length'];
    if (declared != null) {
      final parsed = int.tryParse(declared.toString());
      if (parsed != null) return parsed;
    }

    return _byteLength(options.data);
  }

  static int? _byteLength(Object? data) {
    if (data == null) return 0;
    if (data is String) return utf8.encode(data).length;
    if (data is List<int>) return data.length;

    if (data is FormData) {
      var total = 0;
      for (final field in data.fields) {
        total += utf8.encode(field.key).length;
        total += utf8.encode(field.value).length;
        total += 2;
      }
      for (final file in data.files) {
        total += file.value.length;
      }
      return total;
    }

    if (data is Map || data is List) {
      try {
        final encoded = jsonEncode(data);
        if (encoded.length <= _maxBodyForBytes) {
          return utf8.encode(encoded).length;
        }
      } catch (_) {
        return null;
      }
    }

    return null;
  }

  static Map<String, Object?>? _shapeOf(Object? data) {
    if (data == null) return null;

    if (data is FormData) {
      return <String, Object?>{
        'type': 'form',
        'fields': data.fields.length,
        'files': data.files.length,
      };
    }

    if (data is String) {
      return <String, Object?>{'type': 'string', 'len': data.length};
    }

    if (data is List<int>) {
      return <String, Object?>{'type': 'bytes', 'len': data.length};
    }

    return BodyShape.shape(data);
  }
}
