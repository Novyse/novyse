import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/models/frame_origins.dart';
import 'package:novyse/core/plugins/plugin_build.dart';

void main() {
  group('PluginBuild', () {
    test('reports a build on disk', () {
      const build = PluginBuild(
        slug: 'paint',
        version: '1.0.0',
        filePath: '/tmp/paint/index.html',
      );

      expect(build.isFile, isTrue);
      expect(build.isDocument, isFalse);
    });

    test('reports an in-memory document', () {
      const build = PluginBuild(
        slug: 'paint',
        version: '1.0.0',
        html: '<html></html>',
      );

      expect(build.isFile, isFalse);
      expect(build.isDocument, isTrue);
    });

    test('treats empty paths and html as absent', () {
      const build = PluginBuild(
        slug: 'paint',
        version: '1.0.0',
        filePath: '',
        html: '',
      );

      expect(build.isFile, isFalse);
      expect(build.isDocument, isFalse);
      expect(build.frameOrigins.isEmpty, isTrue);
    });
  });

  group('prepareDocument', () {
    const html = '<html><head><title>Plugin</title></head><body></body></html>';

    test('injects the policy and the SDK inside the head', () {
      final prepared = prepareDocument(html);

      final headEnd = prepared.indexOf('</head>');
      expect(prepared.indexOf('Content-Security-Policy'), greaterThan(0));
      expect(prepared.indexOf('Content-Security-Policy'), lessThan(headEnd));
      expect(prepared.indexOf('<script>'), greaterThan(0));
      expect(prepared.indexOf('<script>'), lessThan(headEnd));
    });

    test('denies every frame when no origin is declared', () {
      final prepared = prepareDocument(html);

      expect(prepared, contains("frame-src 'none'"));
      expect(prepared, contains('default-src'));
      expect(prepared, contains("script-src 'unsafe-inline'"));
      expect(prepared, isNot(contains('unsafe-eval')));
    });

    test('declares the allowed frame origins', () {
      final prepared = prepareDocument(
        html,
        frameOrigins: FrameOrigins.from(['https://a.test', 'https://b.test']),
      );

      expect(prepared, contains('frame-src https://a.test https://b.test'));
    });

    test('is idempotent once the SDK is present', () {
      final once = prepareDocument(html);
      final twice = prepareDocument(once);

      expect(twice, once);
    });

    test('prepends the injection to a document without head', () {
      final prepared = prepareDocument('<body>hi</body>');

      expect(prepared, startsWith('<meta http-equiv="Content-Security-Policy"'));
      expect(prepared, endsWith('<body>hi</body>'));
    });

    test('matches the head tag case-insensitively', () {
      final prepared = prepareDocument('<HTML><HEAD></HEAD><BODY></BODY>');

      expect(prepared, contains('Content-Security-Policy'));
      expect(prepared.indexOf('Content-Security-Policy'), lessThan(prepared.indexOf('</HEAD>')));
    });

    test('keeps the plugin scripts after the SDK', () {
      final prepared = prepareDocument(
        '<html><head><script src="plugin.js"></script></head></html>',
      );

      expect(
        prepared.indexOf('<script>'),
        lessThan(prepared.indexOf('plugin.js')),
      );
    });
  });
}
