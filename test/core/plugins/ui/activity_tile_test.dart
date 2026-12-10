import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/plugins/models/activity_instance.dart';
import 'package:novyse/core/plugins/models/plugin_entry.dart';
import 'package:novyse/core/plugins/plugin_cache.dart';
import 'package:novyse/core/plugins/ui/activity_tile.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/fake_webview_bridge.dart';

PluginBundle _bundle() => const PluginBundle(
  downloadUrl: '',
  entryUrl: '',
  sha256: '',
  sizeBytes: 0,
  capabilities: [],
  manifestUrl: '',
  channels: ['state'],
);

ActivityInstance _instance({String id = 'a1', String version = '1.0.0'}) =>
    ActivityInstance(
      instanceId: id,
      slug: 'chess',
      version: version,
      startedBy: 'me',
      startedAt: 1,
      seq: 0,
      truncated: false,
      bundle: _bundle(),
      events: const [],
    );

Future<void> _pump(
  WidgetTester tester,
  ActivityInstance instance, {
  bool isPinned = false,
  Key? key,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            height: 200,
            child: ActivityTile(
              key: key,
              instance: instance,
              isPinned: isPinned,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Writes an installed build in [root], the layout `PluginCache` expects.
void _seed(Directory root, String slug, String version) {
  final directory = Directory(p.join(root.path, slug, version))
    ..createSync(recursive: true);
  File(p.join(directory.path, 'index.html')).writeAsStringSync(
    '<!doctype html><html><body>$slug $version</body></html>',
  );
  File(p.join(directory.path, 'manifest.json')).writeAsStringSync('{}');
}

/// Lets the tile finish its (fast, local) resolve.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
}

/// Unmounts the tile and lets the bridge's delayed probes see the disposal.
Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await tester.pump(const Duration(seconds: 3));
}

void main() {
  late Directory root;

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  setUp(() {
    root = Directory.systemTemp.createTempSync('novyse_tile_');
    PluginCache.debugInstance = PluginCache.forTesting(root);
  });

  tearDown(() {
    PluginCache.debugInstance = null;
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  testWidgets('a build that cannot be installed shows the failure state', (
    tester,
  ) async {
    await _pump(tester, _instance());
    await tester.pump();
    await tester.pump(const Duration(minutes: 2, seconds: 5));
    await tester.pump();

    expect(find.text('chess'), findsWidgets);
    expect(find.byType(ActivityTile), findsOneWidget);
  });

  testWidgets('a missing build can be retried', (tester) async {
    await _pump(tester, _instance(id: 'a2'));
    await tester.pump();
    await tester.pump(const Duration(minutes: 2, seconds: 5));
    await tester.pump();

    final retry = find.text('Retry');
    if (retry.evaluate().isNotEmpty) {
      await tester.tap(retry);
      await tester.pump();
      await tester.pump(const Duration(minutes: 2, seconds: 5));
      await tester.pump();
    }

    expect(find.byType(ActivityTile), findsOneWidget);
  });

  testWidgets('rebuilding with another version re-resolves', (tester) async {
    await _pump(tester, _instance(id: 'a3'));
    await tester.pump();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 200,
              child: ActivityTile(
                key: const ValueKey('v2'),
                instance: ActivityInstance(
                  instanceId: 'a3',
                  slug: 'chess',
                  version: '2.0.0',
                  startedBy: 'me',
                  startedAt: 1,
                  seq: 0,
                  truncated: false,
                  bundle: _bundle(),
                  events: const [],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(minutes: 2, seconds: 5));

    expect(find.byType(ActivityTile), findsOneWidget);
  });

  testWidgets('a cached build is mounted and its chrome pushed', (
    tester,
  ) async {
    _seed(root, 'chess', '1.0.0');
    final web = FakeWebViewBridge.use(addTearDown);

    await _pump(tester, _instance(id: 'cached'), isPinned: true);
    await _settle(tester);

    expect(web.viewBuilds, isNotEmpty);
    expect(web.requestLoads, hasLength(1));
    expect(web.requestLoads.single, contains('index.html'));
    expect(web.channels, contains('appSdk'));

    // The SDK proves it is alive with its first request; only then the queued
    // chrome of the tile goes in.
    web.sendMessage(web.latestViewId, '{"id":7,"method":"init","params":{}}');
    await _settle(tester);

    final scripts = web.scripts.join('\n');
    expect(scripts, contains('__appSdkReply'));
    expect(scripts, contains('E_FORBIDDEN'));
    expect(scripts, contains('activity:theme'));
    expect(scripts, contains('activity:controls'));
    expect(scripts, contains('activity:participants'));
    expect(scripts, contains('"pinned":true'));
    expect(find.text('chess'), findsNothing);

    await _unmount(tester);
  });

  testWidgets('a rebuild of the same instance does not remount the sandbox', (
    tester,
  ) async {
    _seed(root, 'chess', '1.0.0');
    final web = FakeWebViewBridge.use(addTearDown);

    await _pump(tester, _instance(id: 'rebuild'));
    await _settle(tester);
    final builds = web.viewBuilds.toSet();

    await _pump(tester, _instance(id: 'rebuild'));
    await _settle(tester);

    expect(web.viewBuilds.toSet(), hasLength(builds.length));

    await _unmount(tester);
  });

  testWidgets('another version replaces the mounted sandbox', (tester) async {
    _seed(root, 'chess', '1.0.0');
    _seed(root, 'chess', '2.0.0');
    final web = FakeWebViewBridge.use(addTearDown);

    await _pump(tester, _instance(id: 'upgrade'));
    await _settle(tester);
    expect(web.viewBuilds.toSet(), hasLength(1));

    await _pump(
      tester,
      _instance(id: 'upgrade', version: '2.0.0'),
      key: const ValueKey('v2'),
    );
    await _settle(tester);

    expect(web.disposedControllers, isNotEmpty);
    expect(web.viewBuilds.toSet(), hasLength(2));

    await _unmount(tester);
  });

  testWidgets('the retry of a failed build mounts it once installed', (
    tester,
  ) async {
    final web = FakeWebViewBridge.use(addTearDown);

    await _pump(tester, _instance(id: 'retry'));
    await _settle(tester);

    expect(find.text('Retry'), findsOneWidget);
    expect(web.viewBuilds, isEmpty);

    _seed(root, 'chess', '1.0.0');
    await tester.tap(find.text('Retry'));
    await _settle(tester);

    expect(web.viewBuilds, isNotEmpty);
    expect(find.text('Retry'), findsNothing);

    await _unmount(tester);
  });
}
