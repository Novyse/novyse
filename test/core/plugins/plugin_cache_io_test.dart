import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/models/frame_origins.dart';
import 'package:novyse/core/plugins/models/plugin_entry.dart';
import 'package:novyse/core/plugins/plugin_cache_io.dart';
import 'package:novyse/core/plugins/plugin_exception.dart';
import 'package:path/path.dart' as p;

/// Serves [body] for every request, optionally waiting on a gate first.
class _ArchiveAdapter implements HttpClientAdapter {
  _ArchiveAdapter(this.body, {this.status = 200, this.gate});

  final List<int> body;
  final int status;
  final Completer<void>? gate;

  int requests = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    if (gate != null) await gate!.future;
    return ResponseBody.fromBytes(body, status);
  }

  @override
  void close({bool force = false}) {}
}

List<int> _zip(Map<String, String> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    final bytes = utf8.encode(entry.value);
    archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
  }
  return ZipEncoder().encode(archive);
}

List<int> _bundle({
  String index = '<html><head></head><body>hi</body></html>',
  String manifest = '{"permissions":{"frame":["https://example.com"]}}',
}) => _zip({'index.html': index, 'manifest.json': manifest});

PluginBundle _bundleFor(
  List<int> archive, {
  bool withDigest = true,
  bool withSize = true,
}) => PluginBundle(
  downloadUrl: 'https://cdn.test/plugin.zip',
  entryUrl: 'https://cdn.test/index.html',
  sha256: withDigest ? sha256.convert(archive).toString() : '',
  sizeBytes: withSize ? archive.length : 0,
  capabilities: const [],
  manifestUrl: '',
  channels: const [],
);

/// 26 MB sparse file: the cache only reads its length.
void _sparse(File file) {
  final handle = file.openSync(mode: FileMode.write);
  handle.truncateSync(26 * 1024 * 1024);
  handle.closeSync();
}

PluginCache _cache(Directory root, HttpClientAdapter adapter) =>
    PluginCache.forTesting(root, dio: Dio()..httpClientAdapter = adapter);

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('novyse_cache_test');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Directory existingBuild(String slug, String version) {
    final dir = Directory(p.join(root.path, slug, version))
      ..createSync(recursive: true);
    File(p.join(dir.path, 'index.html')).writeAsStringSync('<html></html>');
    File(
      p.join(dir.path, 'manifest.json'),
    ).writeAsStringSync('{"permissions":{"frame":["https://example.com"]}}');
    return dir;
  }

  test('returns a build already on disk without downloading it', () async {
    final dir = existingBuild('hello', '1.0.0');
    final adapter = _ArchiveAdapter(_bundle());
    final cache = _cache(root, adapter);

    final build = await cache.load(
      slug: 'hello',
      version: '1.0.0',
      bundle: _bundleFor(_bundle()),
    );

    expect(adapter.requests, 0);
    expect(build.filePath, p.join(dir.path, 'index.html'));
    expect(build.frameOrigins.values, ['https://example.com']);
    expect(File(p.join(dir.path, PluginCache.usedMarker)).existsSync(), isTrue);
  });

  test('a cached build without a manifest declares no frame', () async {
    final dir = Directory(p.join(root.path, 'hello', '1.0.0'))
      ..createSync(recursive: true);
    File(p.join(dir.path, 'index.html')).writeAsStringSync('<html></html>');

    final build = await _cache(root, _ArchiveAdapter(_bundle())).load(
      slug: 'hello',
      version: '1.0.0',
      bundle: _bundleFor(_bundle()),
    );

    expect(build.frameOrigins, FrameOrigins.none);
  });

  test('joins the install already in flight', () async {
    final gate = Completer<void>();
    final archive = _bundle();
    final adapter = _ArchiveAdapter(archive, gate: gate);
    final cache = _cache(root, adapter);
    final bundle = _bundleFor(archive);

    final first = cache.load(slug: 'hello', version: '1.0.0', bundle: bundle);
    final second = cache.load(slug: 'hello', version: '1.0.0', bundle: bundle);
    gate.complete();

    final builds = await Future.wait([first, second]);

    expect(adapter.requests, 1);
    expect(builds.first.filePath, builds.last.filePath);
  });

  test('refuses a bundle without a download url', () async {
    final cache = _cache(root, _ArchiveAdapter(_bundle()));

    await expectLater(
      cache.load(
        slug: 'hello',
        version: '1.0.0',
        bundle: const PluginBundle(
          downloadUrl: '',
          entryUrl: '',
          sha256: '',
          sizeBytes: 0,
          capabilities: [],
          manifestUrl: '',
          channels: [],
        ),
      ),
      throwsA(
        isA<PluginCacheException>().having(
          (e) => e.code,
          'code',
          'download_failed',
        ),
      ),
    );
  });

  test('downloads, verifies and installs a build', () async {
    final archive = _bundle();
    final adapter = _ArchiveAdapter(archive);
    final cache = _cache(root, adapter);
    final progress = <int>[];

    final build = await cache.load(
      slug: 'hello',
      version: '1.0.0',
      bundle: _bundleFor(archive),
      onProgress: (received, total) => progress.add(received),
    );

    expect(adapter.requests, 1);
    expect(build.filePath, p.join(root.path, 'hello', '1.0.0', 'index.html'));
    expect(File(build.filePath!).existsSync(), isTrue);
    expect(File(build.filePath!).readAsStringSync(), contains('hi'));
    expect(build.frameOrigins.values, ['https://example.com']);
    expect(progress, isNotEmpty);
    expect(progress.last, archive.length);
    expect(File(p.join(root.path, 'hello', '1.0.0.zip')).existsSync(), isFalse);
  });

  test('reports progress with an unknown total as zero', () async {
    final archive = _bundle();
    final cache = _cache(root, _ArchiveAdapter(archive));
    final totals = <int>[];

    await cache.load(
      slug: 'hello',
      version: '1.0.0',
      bundle: _bundleFor(archive, withSize: false),
      onProgress: (_, total) => totals.add(total),
    );

    expect(totals, isNotEmpty);
    expect(totals.every((total) => total == 0), isTrue);
  });

  test('rejects a digest that does not match the registry', () async {
    final archive = _bundle();
    final cache = _cache(root, _ArchiveAdapter(archive));

    await expectLater(
      cache.load(
        slug: 'hello',
        version: '1.0.0',
        bundle: PluginBundle(
          downloadUrl: 'https://cdn.test/plugin.zip',
          entryUrl: 'https://cdn.test/index.html',
          sha256: 'f' * 64,
          sizeBytes: archive.length,
          capabilities: const [],
          manifestUrl: '',
          channels: const [],
        ),
      ),
      throwsA(
        isA<PluginCacheException>().having(
          (e) => e.code,
          'code',
          'corrupt_bundle',
        ),
      ),
    );
    expect(
      File(p.join(root.path, 'hello', '1.0.0.zip.part')).existsSync(),
      isFalse,
    );
  });

  test('rejects a size that does not match the registry', () async {
    final archive = _bundle();
    final cache = _cache(root, _ArchiveAdapter(archive));

    await expectLater(
      cache.load(
        slug: 'hello',
        version: '1.0.0',
        bundle: PluginBundle(
          downloadUrl: 'https://cdn.test/plugin.zip',
          entryUrl: 'https://cdn.test/index.html',
          sha256: sha256.convert(archive).toString(),
          sizeBytes: archive.length + 10,
          capabilities: const [],
          manifestUrl: '',
          channels: const [],
        ),
      ),
      throwsA(isA<PluginCacheException>()),
    );
  });

  test('rejects an archive larger than declared while streaming', () async {
    final archive = _bundle();
    final cache = _cache(root, _ArchiveAdapter(archive));

    await expectLater(
      cache.load(
        slug: 'hello',
        version: '1.0.0',
        bundle: const PluginBundle(
          downloadUrl: 'https://cdn.test/plugin.zip',
          entryUrl: 'https://cdn.test/index.html',
          sha256: '',
          sizeBytes: 10,
          capabilities: [],
          manifestUrl: '',
          channels: [],
        ),
      ),
      throwsA(
        isA<PluginCacheException>().having(
          (e) => e.code,
          'code',
          'corrupt_bundle',
        ),
      ),
    );
    expect(File(p.join(root.path, 'hello', '1.0.0.zip')).existsSync(), isFalse);
  });

  test('maps an HTTP failure to download_failed', () async {
    final cache = _cache(root, _ArchiveAdapter(<int>[], status: 404));

    await expectLater(
      cache.load(
        slug: 'hello',
        version: '1.0.0',
        bundle: _bundleFor(_bundle()),
      ),
      throwsA(
        isA<PluginCacheException>().having(
          (e) => e.code,
          'code',
          'download_failed',
        ),
      ),
    );
  });

  test('rejects a build without index.html', () async {
    final archive = _zip({'manifest.json': '{}'});
    final cache = _cache(root, _ArchiveAdapter(archive));

    await expectLater(
      cache.load(slug: 'hello', version: '1.0.0', bundle: _bundleFor(archive)),
      throwsA(
        isA<PluginCacheException>().having(
          (e) => e.message,
          'message',
          contains('index.html'),
        ),
      ),
    );
    expect(Directory(p.join(root.path, 'hello', '1.0.0')).existsSync(), isFalse);
  });

  test('rejects a build without manifest.json', () async {
    final archive = _zip({'index.html': '<html></html>'});
    final cache = _cache(root, _ArchiveAdapter(archive));

    await expectLater(
      cache.load(slug: 'hello', version: '1.0.0', bundle: _bundleFor(archive)),
      throwsA(
        isA<PluginCacheException>().having(
          (e) => e.message,
          'message',
          contains('manifest.json'),
        ),
      ),
    );
  });

  test('rejects an invalid manifest', () async {
    final archive = _zip({
      'index.html': '<html></html>',
      'manifest.json': 'not json',
    });
    final cache = _cache(root, _ArchiveAdapter(archive));

    await expectLater(
      cache.load(slug: 'hello', version: '1.0.0', bundle: _bundleFor(archive)),
      throwsA(isA<PluginCacheException>()),
    );
  });

  test('rejects an archive that is not a zip', () async {
    final archive = utf8.encode('plain text');
    final cache = _cache(root, _ArchiveAdapter(archive));

    await expectLater(
      cache.load(slug: 'hello', version: '1.0.0', bundle: _bundleFor(archive)),
      throwsA(
        isA<PluginCacheException>().having(
          (e) => e.code,
          'code',
          'corrupt_bundle',
        ),
      ),
    );
  });

  test('refuses an entry that escapes the staging directory', () async {
    final archive = _zip({
      'index.html': '<html></html>',
      'manifest.json': '{}',
      '../evil.txt': 'nope',
    });
    final cache = _cache(root, _ArchiveAdapter(archive));

    await expectLater(
      cache.load(slug: 'hello', version: '1.0.0', bundle: _bundleFor(archive)),
      throwsA(
        isA<PluginCacheException>().having(
          (e) => e.message,
          'message',
          contains('Unsafe archive entry'),
        ),
      ),
    );
    expect(File(p.join(root.path, 'hello', 'evil.txt')).existsSync(), isFalse);
  });

  test('drops the other versions unless they are protected', () async {
    final cache = _cache(root, _ArchiveAdapter(_bundle()));
    final old = existingBuild('hello', '1.0.0');

    await cache.protect('hello', '1.0.0');

    final first = await cache.load(
      slug: 'hello',
      version: '2.0.0',
      bundle: _bundleFor(_bundle()),
    );
    expect(old.existsSync(), isTrue);
    expect(first.filePath, contains('2.0.0'));

    await cache.release('hello', '1.0.0');
    await cache.load(
      slug: 'hello',
      version: '3.0.0',
      bundle: _bundleFor(_bundle()),
    );

    expect(old.existsSync(), isFalse);
  });

  test('keeps the least recently used builds within the budget', () async {
    final oldest = Directory(p.join(root.path, 'old', '1.0.0'))
      ..createSync(recursive: true);
    // Sparse files: the cache only reads their length.
    _sparse(File(p.join(oldest.path, 'big.bin')));
    final newer = Directory(p.join(root.path, 'new', '1.0.0'))
      ..createSync(recursive: true);
    _sparse(File(p.join(newer.path, 'big.bin')));
    File(p.join(oldest.path, PluginCache.usedMarker)).writeAsStringSync('');
    File(p.join(newer.path, PluginCache.usedMarker))
      ..writeAsStringSync('')
      ..setLastModifiedSync(DateTime.now().add(const Duration(minutes: 1)));

    final cache = _cache(root, _ArchiveAdapter(_bundle()));
    await cache.load(
      slug: 'tiny',
      version: '1.0.0',
      bundle: _bundleFor(_bundle()),
    );

    expect(oldest.existsSync(), isFalse);
    expect(newer.existsSync(), isTrue);
  });

  test('never collects a protected build under budget pressure', () async {
    final oldest = Directory(p.join(root.path, 'old', '1.0.0'))
      ..createSync(recursive: true);
    _sparse(File(p.join(oldest.path, 'big.bin')));
    final newer = Directory(p.join(root.path, 'new', '1.0.0'))
      ..createSync(recursive: true);
    _sparse(File(p.join(newer.path, 'big.bin')));
    File(p.join(newer.path, PluginCache.usedMarker))
      ..writeAsStringSync('')
      ..setLastModifiedSync(DateTime.now().add(const Duration(minutes: 1)));

    final cache = _cache(root, _ArchiveAdapter(_bundle()));
    await cache.protect('old', '1.0.0');
    await cache.load(
      slug: 'tiny',
      version: '1.0.0',
      bundle: _bundleFor(_bundle()),
    );

    expect(oldest.existsSync(), isTrue);
    expect(newer.existsSync(), isFalse);
    await cache.release('old', '1.0.0');
  });

  test('clears every build but keeps the SDK marker', () async {
    final cache = _cache(root, _ArchiveAdapter(_bundle()));
    await cache.load(
      slug: 'hello',
      version: '1.0.0',
      bundle: _bundleFor(_bundle()),
    );
    expect(Directory(p.join(root.path, 'hello')).existsSync(), isTrue);
    File(p.join(root.path, PluginCache.sdkMarker)).writeAsStringSync('sdk');

    await cache.clear();

    expect(Directory(p.join(root.path, 'hello')).existsSync(), isFalse);
    expect(File(p.join(root.path, PluginCache.sdkMarker)).existsSync(), isTrue);
  });

}
