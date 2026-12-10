import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/plugin_cache_io.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PluginCache', () {
    late Directory root;
    late PluginCache cache;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('plugin_cache_');
      cache = PluginCache.forTesting(root);
      PluginCache.debugInstance = cache;
    });

    tearDown(() async {
      PluginCache.debugInstance = null;
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    test('protect and release track keys', () async {
      await cache.protect('slug', '1.0');
      // load would need network; just release
      await cache.release('slug', '1.0');
    });

    test('clear empties the root', () async {
      final f = File('${root.path}/leftover.txt');
      await f.writeAsString('x');
      await cache.clear();
      expect(f.existsSync(), isFalse);
    });

    test('instance returns debugInstance when set', () {
      expect(PluginCache.instance, same(cache));
    });
  });
}
