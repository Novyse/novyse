import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/plugin_exception.dart';

DioException _error({int? status, Object? data, String? message}) {
  final options = RequestOptions(path: '/plugins');
  return DioException(
    requestOptions: options,
    message: message,
    response: status == null
        ? null
        : Response<dynamic>(
            requestOptions: options,
            statusCode: status,
            data: data,
          ),
  );
}

void main() {
  group('PluginApiException.fromDio', () {
    test('maps HTTP statuses to the SDK error codes', () {
      expect(PluginApiException.fromDio(_error(status: 403)).code, 'E_FORBIDDEN');
      expect(
        PluginApiException.fromDio(_error(status: 404)).code,
        'E_NOT_IN_ROOM',
      );
      expect(PluginApiException.fromDio(_error(status: 409)).code, 'E_LIMIT');
      expect(
        PluginApiException.fromDio(_error(status: 413)).code,
        'E_TOO_LARGE',
      );
      expect(
        PluginApiException.fromDio(_error(status: 429)).code,
        'E_RATE_LIMITED',
      );
      expect(
        PluginApiException.fromDio(_error(status: 426)).code,
        'E_UPDATE_REQUIRED',
      );
      expect(
        PluginApiException.fromDio(_error(status: 503)).code,
        'E_UNAVAILABLE',
      );
    });

    test('treats a missing response as a network error', () {
      final exception = PluginApiException.fromDio(_error(message: 'offline'));

      expect(exception.status, 0);
      expect(exception.code, 'E_NETWORK');
      expect(exception.message, 'offline');
    });

    test('treats other server errors as network errors', () {
      expect(
        PluginApiException.fromDio(_error(status: 500)).code,
        'E_NETWORK',
      );
      expect(
        PluginApiException.fromDio(_error(status: 502)).code,
        'E_NETWORK',
      );
    });

    test('treats other client errors as internal errors', () {
      expect(
        PluginApiException.fromDio(_error(status: 400)).code,
        'E_INTERNAL',
      );
      expect(
        PluginApiException.fromDio(_error(status: 418)).code,
        'E_INTERNAL',
      );
    });

    test('prefers the API envelope message', () {
      final exception = PluginApiException.fromDio(
        _error(
          status: 403,
          data: {'message': 'not allowed here'},
          message: 'fallback',
        ),
      );

      expect(exception.message, 'not allowed here');
      expect(exception.status, 403);
    });

    test('falls back to the Dio message for non-map payloads', () {
      final exception = PluginApiException.fromDio(
        _error(status: 400, data: 'plain', message: 'fallback'),
      );

      expect(exception.message, 'fallback');
    });

    test('renders status, code and message in toString', () {
      const exception = PluginApiException(429, 'E_RATE_LIMITED', 'slow down');

      expect(
        exception.toString(),
        'PluginApiException(429, E_RATE_LIMITED): slow down',
      );
    });
  });

  group('PluginCacheException', () {
    test('carries the code used by the retry decision', () {
      const exception = PluginCacheException(
        'corrupt_bundle',
        'checksum mismatch',
      );

      expect(exception.code, 'corrupt_bundle');
      expect(exception.message, 'checksum mismatch');
      expect(
        exception.toString(),
        'PluginCacheException(corrupt_bundle): checksum mismatch',
      );
    });
  });
}
