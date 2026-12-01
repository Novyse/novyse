import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/file/s3_adapter.dart';

/// Adapter that ignores the request body (uploads stream their bytes) and
/// replies with a fixed status and payload.
class _StaticAdapter implements HttpClientAdapter {
  _StaticAdapter(this.status, [this.body = const <int>[]]);

  final int status;
  final List<int> body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes(body, status);

  @override
  void close({bool force = false}) {}
}

Dio _dio(int status, [List<int> body = const <int>[]]) =>
    Dio()..httpClientAdapter = _StaticAdapter(status, body);

void main() {
  group('argument validation', () {
    test('upload rejects an empty URL', () async {
      final adapter = S3Adapter(dio: _dio(200));

      expect(
        adapter.upload(uploadURL: '', fileUUID: 'f1', bytes: Uint8List(1)),
        throwsArgumentError,
      );
    });

    test('download rejects an empty URL', () async {
      final adapter = S3Adapter(dio: _dio(200));

      expect(
        adapter.download(downloadURL: '', fileUUID: 'f1'),
        throwsArgumentError,
      );
    });
  });

  group('upload', () {
    test('returns false without bytes or a readable source', () async {
      final adapter = S3Adapter(dio: _dio(200));

      expect(
        await adapter.upload(uploadURL: 'https://s3.test/put', fileUUID: 'f1'),
        isFalse,
      );
    });

    test('reports a successful PUT', () async {
      final adapter = S3Adapter(dio: _dio(200));
      final progress = <int>[];

      final ok = await adapter.upload(
        uploadURL: 'https://s3.test/put',
        fileUUID: 'f1',
        bytes: Uint8List.fromList([1, 2, 3]),
        onProgress: (sent, _) => progress.add(sent),
      );

      expect(ok, isTrue);
      expect(progress, isNotEmpty);
      expect(S3Adapter.isActive('f1'), isFalse);
    });

    test('rejects a non-2xx response', () async {
      final adapter = S3Adapter(dio: _dio(500));

      expect(
        await adapter.upload(
          uploadURL: 'https://s3.test/put',
          fileUUID: 'f1',
          bytes: Uint8List.fromList([1]),
        ),
        isFalse,
      );
    });

    test('returns false for an already cancelled token', () async {
      final adapter = S3Adapter(dio: _dio(200));
      final token = CancelToken()..cancel('stop');

      expect(
        await adapter.upload(
          uploadURL: 'https://s3.test/put',
          fileUUID: 'f1',
          bytes: Uint8List.fromList([1]),
          cancelToken: token,
        ),
        isFalse,
      );
    });
  });

  group('download', () {
    test('returns the downloaded bytes', () async {
      final adapter = S3Adapter(dio: _dio(200, [1, 2, 3]));
      final progress = <int>[];

      final bytes = await adapter.download(
        downloadURL: 'https://s3.test/get',
        fileUUID: 'f1',
        onProgress: (received, _) => progress.add(received),
      );

      expect(bytes, [1, 2, 3]);
      expect(progress, isNotEmpty);
      expect(S3Adapter.isActive('f1'), isFalse);
    });

    test('throws on a non-2xx response', () async {
      final adapter = S3Adapter(dio: _dio(404));

      expect(
        adapter.download(downloadURL: 'https://s3.test/get', fileUUID: 'f1'),
        throwsA(isA<Exception>()),
      );
    });

    test('throws when the transfer is cancelled', () async {
      final adapter = S3Adapter(dio: _dio(200, [1]));
      final token = CancelToken()..cancel('stop');

      expect(
        adapter.download(
          downloadURL: 'https://s3.test/get',
          fileUUID: 'f1',
          cancelToken: token,
        ),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('transfer registry', () {
    test('reports unknown transfers as inactive', () {
      expect(S3Adapter.isActive('missing'), isFalse);
    });

    test('cancelling an unknown transfer is a no-op', () {
      expect(() => S3Adapter.cancel('missing'), returnsNormally);
    });
  });
}
