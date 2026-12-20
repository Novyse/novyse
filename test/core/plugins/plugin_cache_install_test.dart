import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/models/plugin_entry.dart';
import 'package:novyse/core/plugins/plugin_cache_io.dart';
import 'package:novyse/core/plugins/plugin_exception.dart';

/// Serves in-memory bytes as a streaming response, without a network.
class _StreamAdapter implements HttpClientAdapter {
  _StreamAdapter(this.bytes, {this.gate, this.failure});

  final List<int> bytes;
  final Future<void>? gate;
  final DioException? failure;

  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    if (gate != null) await gate;
    if (failure != null) throw failure!;
    return ResponseBody.fromBytes(bytes, 200);
  }

  @override
  void close({bool force = false}) {}
}

Uint8List _zip(Map<String, String> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    final bytes = utf8.encode(entry.value);
    archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Uint8List _validBundle({String? manifest}) => _zip({
  'index.html': '<html><head><title>tile</title></head><body>ok</body></html>',
  'manifest.json':
      manifest ??
      '{"permissions":{"frame":["https://frames.example.com"]}}',
});

PluginBundle _bundle(
  Uint8List zip, {
  String? sha,
  int? size,
  String url = 'https://cdn.test/bundle.zip',
}) {
  return PluginBundle(
    downloadUrl: url,
    entryUrl: 'https://cdn.test/index.html',
    sha256: sha ?? sha256.convert(zip).toString(),
    sizeBytes: size ?? zip.length,
    capabilities: const <String>[],
    manifestUrl: '',
    channels: const <String>[],
  );
}

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('plugin_cache_install_');
  });

  tearDown(() async {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  PluginCache cacheWith(_StreamAdapter adapter) {
    final dio = Dio(BaseOptions(baseUrl: 'https://cdn.test'));
    dio.httpClientAdapter = adapter;
    return PluginCache.forTesting(root, dio: dio);
  }

  test('installs a bundle, rewrites the document and reads origins', () async {
    final zip = _validBundle();
    final adapter = _StreamAdapter(zip);
    final cache = cacheWith(adapter);

    final progress = <int>[];
    final build = await cache.load(
      slug: 'clock',
      version: '1.2.0',
      bundle: _bundle(zip),
      onProgress: (received, total) => progress.add(received),
    );

    expect(adapter.calls, 1);
    expect(build.slug, 'clock');
    expect(build.version, '1.2.0');
    expect(build.isFile, isTrue);
    expect(build.filePath, endsWith('index.html'));
    expect(build.frameOrigins.allows('https://frames.example.com/x'), isTrue);

    final document = File(build.filePath!).readAsStringSync();
    expect(document, contains('Content-Security-Policy'));
    expect(document, contains('__appSdkEmit'));

    expect(progress, isNotEmpty);
    expect(progress.last, zip.length);
    expect(Directory('${root.path}/clock/1.2.0.tmp').existsSync(), isFalse);
    expect(File('${root.path}/clock/1.2.0.zip').existsSync(), isFalse);
  });

  test('reuses the build already on disk without touching the network', () async {
    final entry = File('${root.path}/clock/1.2.0/index.html');
    entry.parent.createSync(recursive: true);
    entry.writeAsStringSync('<html><head></head></html>');
    File('${entry.parent.path}/manifest.json').writeAsStringSync(
      '{"permissions":{"frame":["https://*.example.com"]}}',
    );

    final adapter = _StreamAdapter(_validBundle());
    final cache = cacheWith(adapter);

    final build = await cache.load(
      slug: 'clock',
      version: '1.2.0',
      bundle: _bundle(_validBundle(), url: ''),
    );

    expect(adapter.calls, 0);
    expect(build.filePath, entry.path);
    expect(build.frameOrigins.allows('https://a.example.com'), isTrue);
    expect(build.frameOrigins.allows('https://example.com'), isFalse);
    // The LRU marker of a build in use was rewritten.
    expect(File('${entry.parent.path}/.used').existsSync(), isTrue);
  });

  test('a bundle without a download URL is refused', () async {
    final cache = cacheWith(_StreamAdapter(_validBundle()));

    await expectLater(
      cache.load(
        slug: 'clock',
        version: '1.0.0',
        bundle: _bundle(_validBundle(), url: ''),
      ),
      throwsA(
        isA<PluginCacheException>().having((e) => e.code, 'code', 'download_failed'),
      ),
    );
  });

  test('a digest that does not match the registry leaves nothing behind', () async {
    final zip = _validBundle();
    final cache = cacheWith(_StreamAdapter(zip));

    await expectLater(
      cache.load(
        slug: 'clock',
        version: '1.0.0',
        bundle: _bundle(zip, sha: 'deadbeef'),
      ),
      throwsA(
        isA<PluginCacheException>().having((e) => e.code, 'code', 'corrupt_bundle'),
      ),
    );

    expect(File('${root.path}/clock/1.0.0.zip.part').existsSync(), isFalse);
    expect(Directory('${root.path}/clock/1.0.0').existsSync(), isFalse);
  });

  test('an archive larger than declared stops while streaming', () async {
    final zip = _validBundle();
    final cache = cacheWith(_StreamAdapter(zip));

    await expectLater(
      cache.load(
        slug: 'clock',
        version: '1.0.0',
        bundle: _bundle(zip, size: 10),
      ),
      throwsA(isA<PluginCacheException>()),
    );

    expect(File('${root.path}/clock/1.0.0.zip.part').existsSync(), isFalse);
  });

  test('a transport error is reported as a download failure', () async {
    final zip = _validBundle();
    final dio = Dio(BaseOptions(baseUrl: 'https://cdn.test'));
    final adapter = _StreamAdapter(
      zip,
      failure: DioException.connectionError(
        requestOptions: RequestOptions(path: '/bundle.zip'),
        reason: 'offline',
      ),
    );
    dio.httpClientAdapter = adapter;
    final cache = PluginCache.forTesting(root, dio: dio);

    await expectLater(
      cache.load(slug: 'clock', version: '1.0.0', bundle: _bundle(zip)),
      throwsA(
        isA<PluginCacheException>().having((e) => e.code, 'code', 'download_failed'),
      ),
    );
  });

  test('an entry that escapes the staging directory is refused', () async {
    final zip = _zip({
      'index.html': '<html><head></head></html>',
      'manifest.json': '{}',
      '../escaped.txt': 'nope',
    });
    final cache = cacheWith(_StreamAdapter(zip));

    await expectLater(
      cache.load(slug: 'clock', version: '1.0.0', bundle: _bundle(zip)),
      throwsA(
        isA<PluginCacheException>().having((e) => e.code, 'code', 'corrupt_bundle'),
      ),
    );

    expect(File('${root.path}/clock/escaped.txt').existsSync(), isFalse);
    expect(Directory('${root.path}/clock/1.0.0.tmp').existsSync(), isFalse);
  });

  test('a build without a manifest or an entry document is refused', () async {
    final noManifest = _zip({
      'index.html': '<html><head></head></html>',
    });
    await expectLater(
      cacheWith(_StreamAdapter(noManifest)).load(
        slug: 'clock',
        version: '1.0.0',
        bundle: _bundle(noManifest),
      ),
      throwsA(
        isA<PluginCacheException>().having((e) => e.code, 'code', 'corrupt_bundle'),
      ),
    );

    final noEntry = _zip({'manifest.json': '{}'});
    await expectLater(
      cacheWith(_StreamAdapter(noEntry)).load(
        slug: 'clock',
        version: '1.0.0',
        bundle: _bundle(noEntry),
      ),
      throwsA(
        isA<PluginCacheException>().having((e) => e.code, 'code', 'corrupt_bundle'),
      ),
    );

    final badJson = _zip({
      'index.html': '<html><head></head></html>',
      'manifest.json': 'not json',
    });
    await expectLater(
      cacheWith(_StreamAdapter(badJson)).load(
        slug: 'clock',
        version: '1.0.0',
        bundle: _bundle(badJson),
      ),
      throwsA(
        isA<PluginCacheException>().having((e) => e.code, 'code', 'corrupt_bundle'),
      ),
    );
  });

  test('the second tile of the same build joins the running install', () async {
    final zip = _validBundle();
    final gate = Completer<void>();
    final adapter = _StreamAdapter(zip, gate: gate.future);
    final cache = cacheWith(adapter);

    final first = cache.load(
      slug: 'clock',
      version: '1.0.0',
      bundle: _bundle(zip),
    );
    final second = cache.load(
      slug: 'clock',
      version: '1.0.0',
      bundle: _bundle(zip),
    );

    expect(identical(first, second), isTrue);

    gate.complete();
    expect((await first).filePath, endsWith('index.html'));
    expect(adapter.calls, 1);

    // Once completed, the entry is on disk and the next load is a cache hit.
    final third = await cache.load(
      slug: 'clock',
      version: '1.0.0',
      bundle: _bundle(zip),
    );
    expect(third.isFile, isTrue);
    expect(adapter.calls, 1);
  });

  test('a build pinned by a running tile survives the next install', () async {
    final pinned = Directory('${root.path}/clock/0.9.0');
    pinned.createSync(recursive: true);
    File('${pinned.path}/index.html').writeAsStringSync('<html></html>');

    final firstZip = _validBundle();
    final cache = cacheWith(_StreamAdapter(firstZip));
    await cache.protect('clock', '0.9.0');

    final first = await cache.load(
      slug: 'clock',
      version: '1.0.0',
      bundle: _bundle(firstZip),
    );
    expect(first.isFile, isTrue);
    expect(pinned.existsSync(), isTrue);

    await cache.release('clock', '0.9.0');
    cacheWith(_StreamAdapter(firstZip));
    final secondZip = _validBundle();
    await cacheWith(_StreamAdapter(secondZip)).load(
      slug: 'clock',
      version: '1.0.1',
      bundle: _bundle(secondZip),
    );

    expect(pinned.existsSync(), isFalse);
  });

  test('clear keeps the SDK marker and removes every build', () async {
    final cache = cacheWith(_StreamAdapter(_validBundle()));
    final marker = File('${root.path}/${PluginCache.sdkMarker}')
      ..writeAsStringSync('digest');
    final buildDir = Directory('${root.path}/clock/1.0.0')
      ..createSync(recursive: true);
    File('${buildDir.path}/index.html').writeAsStringSync('<html></html>');

    await cache.clear();

    expect(marker.existsSync(), isTrue);
    expect(buildDir.existsSync(), isFalse);
  });

  test('a non-zip payload is refused as a corrupt bundle', () async {
    final bytes = Uint8List.fromList([1, 2, 3, 4]);
    final cache = cacheWith(_StreamAdapter(bytes));

    await expectLater(
      cache.load(slug: 'clock', version: '1.0.0', bundle: _bundle(bytes)),
      throwsA(
        isA<PluginCacheException>().having((e) => e.code, 'code', 'corrupt_bundle'),
      ),
    );
    expect(Directory('${root.path}/clock/1.0.0.tmp').existsSync(), isFalse);
  });

  test('replaces an empty target, collects old versions and enforces the budget', (
    ) async {
    final target = Directory('${root.path}/clock/1.0.0')..createSync(recursive: true);
    final oldSame = Directory('${root.path}/clock/0.9.0')..createSync(recursive: true);
    File('${oldSame.path}/index.html').writeAsStringSync('<html></html>');
    final other = Directory('${root.path}/other/0.1.0')
      ..createSync(recursive: true);
    final big = File('${other.path}/big.bin');
    final raf = big.openSync(mode: FileMode.write);
    raf.truncateSync(PluginCache.budgetBytes + 1);
    raf.closeSync();
    File('${other.path}/index.html').writeAsStringSync('<html></html>');

    final zip = _validBundle();
    final cache = cacheWith(_StreamAdapter(zip));
    final build = await cache.load(
      slug: 'clock',
      version: '1.0.0',
      bundle: _bundle(zip),
    );

    expect(build.isFile, isTrue);
    expect(target.existsSync(), isTrue);
    expect(oldSame.existsSync(), isFalse);
    expect(other.existsSync(), isFalse);
  });
}
