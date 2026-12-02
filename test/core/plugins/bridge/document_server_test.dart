import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/bridge/document_server.dart';
import 'package:path/path.dart' as p;

Future<HttpClientResponse> _get(String url) async {
  final client = HttpClient();
  final request = await client.getUrl(Uri.parse(url));
  return request.close();
}

Future<String> _body(HttpClientResponse response) =>
    utf8.decoder.bind(response).join();

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('plugin_docs');
    File(p.join(root.path, 'index.html')).writeAsStringSync('<h1>hi</h1>');
    Directory(p.join(root.path, 'assets')).createSync();
    File(p.join(root.path, 'assets', 'app.js')).writeAsStringSync('console.log(1)');
    File(p.join(root.path, 'style.css')).writeAsStringSync('body{}');
    File(p.join(root.path, 'data.json')).writeAsStringSync('{}');
    File(p.join(root.path, 'image.svg')).writeAsStringSync('<svg/>');
    File(p.join(root.path, 'blob.bin')).writeAsBytesSync([1, 2, 3]);
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('has no origin before it starts', () {
    final server = PluginDocumentServer(instanceId: 'tile-1');

    expect(server.origin, isNull);
  });

  test('serves the entry document over loopback', () async {
    final entry = File(p.join(root.path, 'index.html'));
    final server = PluginDocumentServer(instanceId: 'tile-1');
    addTearDown(server.stop);

    final url = await server.start(entry);

    expect(server.origin, isNotNull);
    expect(url, startsWith(server.origin!));
    expect(url, endsWith('index.html'));

    final response = await _get(url);
    expect(response.statusCode, HttpStatus.ok);
    expect(response.headers.contentType?.mimeType, 'text/html');
    expect(await _body(response), '<h1>hi</h1>');
  });

  test('serves nested files with their content type', () async {
    final entry = File(p.join(root.path, 'index.html'));
    final server = PluginDocumentServer(instanceId: 'tile-1');
    addTearDown(server.stop);
    await server.start(entry);

    final js = await _get('${server.origin}assets/app.js');
    expect(js.statusCode, HttpStatus.ok);
    expect(js.headers.contentType?.mimeType, 'text/javascript');
    await js.drain<void>();

    final css = await _get('${server.origin}style.css');
    expect(css.headers.contentType?.mimeType, 'text/css');
    await css.drain<void>();

    final json = await _get('${server.origin}data.json');
    expect(json.headers.contentType?.mimeType, 'application/json');
    await json.drain<void>();

    final svg = await _get('${server.origin}image.svg');
    expect(svg.headers.contentType?.mimeType, 'image/svg+xml');
    await svg.drain<void>();

    final bin = await _get('${server.origin}blob.bin');
    expect(bin.headers.contentType?.mimeType, 'application/octet-stream');
    await bin.drain<void>();
  });

  test('answers 404 for missing files and the bare origin', () async {
    final entry = File(p.join(root.path, 'index.html'));
    final server = PluginDocumentServer(instanceId: 'tile-1');
    addTearDown(server.stop);
    await server.start(entry);

    final missing = await _get('${server.origin}missing.html');
    expect(missing.statusCode, HttpStatus.notFound);
    await missing.drain<void>();

    final bare = await _get(server.origin!);
    expect(bare.statusCode, HttpStatus.notFound);
    await bare.drain<void>();
  });

  test('reuses the running server for the same directory', () async {
    final entry = File(p.join(root.path, 'index.html'));
    final server = PluginDocumentServer(instanceId: 'tile-1');
    addTearDown(server.stop);

    final first = await server.start(entry);
    final second = await server.start(entry);

    expect(second, first);
  });

  test('restarts on a new directory and stops cleanly', () async {
    final first = File(p.join(root.path, 'index.html'));
    final other = Directory.systemTemp.createTempSync('plugin_docs_2');
    addTearDown(() {
      if (other.existsSync()) other.deleteSync(recursive: true);
    });
    final otherEntry = File(p.join(other.path, 'index.html'))
      ..writeAsStringSync('<h1>two</h1>');

    final server = PluginDocumentServer(instanceId: 'tile-1');
    final firstUrl = await server.start(first);
    final secondUrl = await server.start(otherEntry);

    expect(secondUrl, isNot(firstUrl));
    final response = await _get(secondUrl);
    expect(await _body(response), '<h1>two</h1>');

    await server.stop();
    expect(server.origin, isNull);
    // Stopping twice is a no-op.
    await server.stop();
  });
}
