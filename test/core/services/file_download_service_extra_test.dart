import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/services/file_download_service.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/storage/file/file_storage.dart';
import 'package:novyse/core/storage/file/s3_adapter.dart';

import '../../helpers/fake_gateway.dart';
import '../../helpers/fake_http.dart';

class _BytesAdapter implements HttpClientAdapter {
  _BytesAdapter(this.bytes);

  final List<int> bytes;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes(bytes, 200);

  @override
  void close({bool force = false}) {}
}

class _FailingAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => throw DioException(
    requestOptions: options,
    message: 'transport down',
  );

  @override
  void close({bool force = false}) {}
}

Dio _dio(HttpClientAdapter adapter) => Dio()..httpClientAdapter = adapter;

final FileDownloadService _service = FileDownloadService.instance;

Map<String, Object?> _metadata({
  String? downloadURL = 'https://s3.example/f1',
  String? name = 'doc.txt',
  String? mimeType = 'text/plain',
  int? size = 3,
}) => <String, Object?>{
  'downloadURL': ?downloadURL,
  'name': ?name,
  'mimeType': ?mimeType,
  'size': ?size,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late AppDatabase db;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('download_test_');
    FileStorage.instance.setCustomStoragePath(tmp.path);
    FileStorage.instance.setCurrentUser('me');

    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
  });

  tearDown(() async {
    setApiGatewayForTesting(null);
    S3Adapter.debugInstance = null;
    if (db.isOpen) await db.close();
    FileStorage.instance.setCustomStoragePath(null);
    FileStorage.instance.setCurrentUser(null);
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  test('no transfer is reported before the first download', () {
    expect(_service.isDownloading('f1'), isFalse);
  });

  test('an empty file UUID resolves to null', () async {
    expect(await _service.downloadFile(fileUUID: ''), isNull);
  });

  test('a download URL that is not presigned resolves to null', () async {
    setApiGatewayForTesting(
      FakeGateway(FakeHttp.always(_metadata(downloadURL: null))),
    );
    S3Adapter.debugInstance = S3Adapter(dio: _dio(_BytesAdapter([1, 2, 3])));

    expect(await _service.downloadFile(fileUUID: 'f1'), isNull);
    expect(await db.file.get.ref('f1'), isNull);
  });

  test('a failed metadata envelope resolves to null', () async {
    setApiGatewayForTesting(FakeGateway.failure());
    S3Adapter.debugInstance = S3Adapter(dio: _dio(_BytesAdapter([1, 2, 3])));

    expect(await _service.downloadFile(fileUUID: 'f1'), isNull);
  });

  test('an empty S3 body resolves to null', () async {
    setApiGatewayForTesting(FakeGateway(FakeHttp.always(_metadata())));
    S3Adapter.debugInstance = S3Adapter(dio: _dio(_BytesAdapter(<int>[])));

    expect(await _service.downloadFile(fileUUID: 'f1'), isNull);
  });

  test('a transport error resolves to null', () async {
    setApiGatewayForTesting(FakeGateway(FakeHttp.always(_metadata())));
    S3Adapter.debugInstance = S3Adapter(dio: _dio(_FailingAdapter()));

    expect(await _service.downloadFile(fileUUID: 'f1'), isNull);
  });

  test('a successful download stores bytes and updates the ref', () async {
    setApiGatewayForTesting(FakeGateway(FakeHttp.always(_metadata())));
    S3Adapter.debugInstance = S3Adapter(dio: _dio(_BytesAdapter([7, 8, 9])));

    final uri = await _service.downloadFile(fileUUID: 'f1');

    expect(uri, isNotNull);
    expect(uri!, contains('f1.txt'));
    expect(File.fromUri(Uri.parse(uri)).readAsBytesSync(), <int>[7, 8, 9]);
    expect(await db.file.get.ref('f1'), 'f1.txt');
  });

  test('an already stored ref is returned without any request', () async {
    final saved = await FileStorage.instance.save.byBytes(<int>[1], 'local.bin');
    setApiGatewayForTesting(FakeGateway.offline());
    S3Adapter.debugInstance = S3Adapter(dio: _dio(_FailingAdapter()));

    final uri = await _service.getOrDownloadFile(
      fileUUID: 'unknown',
      ref: saved.ref,
    );

    expect(uri, isNotNull);
    expect(uri!, contains('local.bin'));
  });

  test('the ref stored in the database is reused', () async {
    setApiGatewayForTesting(FakeGateway(FakeHttp.always(_metadata())));
    S3Adapter.debugInstance = S3Adapter(dio: _dio(_BytesAdapter([4, 5])));

    final downloaded = await _service.downloadFile(fileUUID: 'f1');
    setApiGatewayForTesting(FakeGateway.offline());

    final reused = await _service.getOrDownloadFile(fileUUID: 'f1');

    expect(reused, downloaded);
  });

  test('a missing file with autoDownload off resolves to null', () async {
    setApiGatewayForTesting(FakeGateway.offline());

    expect(
      await _service.getOrDownloadFile(fileUUID: 'f1', autoDownload: false),
      isNull,
    );
  });

  test('a missing file with autoDownload on is downloaded', () async {
    setApiGatewayForTesting(FakeGateway(FakeHttp.always(_metadata())));
    S3Adapter.debugInstance = S3Adapter(dio: _dio(_BytesAdapter([2, 4, 6])));

    final uri = await _service.getOrDownloadFile(fileUUID: 'f1');

    expect(uri, isNotNull);
    expect(File.fromUri(Uri.parse(uri!)).readAsBytesSync(), <int>[2, 4, 6]);
  });

  test('an empty file UUID never reaches the network', () async {
    setApiGatewayForTesting(FakeGateway.offline());

    expect(await _service.getOrDownloadFile(fileUUID: ''), isNull);
  });
}
