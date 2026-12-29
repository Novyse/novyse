import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/bridge/bridge_protocol.dart';
import 'package:novyse/core/plugins/bridge/webview_all_bridge.dart';
import 'package:novyse/core/plugins/models/frame_origins.dart';
import 'package:novyse/core/plugins/plugin_build.dart';

import '../../../helpers/fake_webview_bridge.dart';
/// The sandbox never sees an engine in these tests: the fake bridge records
/// what the bridge asks of it, and stands in for the page with
/// [FakeWebViewBridge.sendMessage].
PluginBuild _document({
  String slug = 'demo',
  String html = '<html><head></head><body>app</body></html>',
  FrameOrigins frameOrigins = FrameOrigins.none,
}) => PluginBuild(
  slug: slug,
  version: '1.0.0',
  html: html,
  frameOrigins: frameOrigins,
);

/// Mounts the sandbox of [bridge] and lets the post-frame configuration run.
Future<void> _mount(WidgetTester tester, WebViewAllPluginBridge bridge) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        width: 400,
        height: 300,
        child: Builder(builder: (context) => bridge.build(context)),
      ),
    ),
  );
  // First frame schedules the configuration, then it runs.
  await tester.pump();
  await tester.pump();
}

/// Lets the document probe finish, so no timer outlives the test.
Future<void> _drainProbe(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 800));
  await tester.pump();
}

void main() {
  late FakeWebViewBridge webview;
  late List<BridgeRequest> requests;
  late BridgeReply Function(BridgeRequest request)? answer;

  setUp(() {
    requests = <BridgeRequest>[];
    answer = null;
  });

  WebViewAllPluginBridge buildBridge({String instanceId = 'tile-1'}) =>
      WebViewAllPluginBridge(
        instanceId: instanceId,
        onRequest: (request) async {
          requests.add(request);
          final handler = answer;
          if (handler != null) return handler(request);
          return BridgeReply.success(request.id, <String, Object?>{
            'echo': request.method,
          });
        },
      );

  testWidgets('nothing is built before a build is loaded', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    final bridge = buildBridge();

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(builder: (context) => bridge.build(context)),
      ),
    );

    expect(
      tester.widget(find.byType(SizedBox)),
      isA<SizedBox>(),
    );
    expect(webview.viewBuilds, isEmpty);
  });

  testWidgets('loading a document configures and mounts the sandbox', (
    tester,
  ) async {
    webview = FakeWebViewBridge.use(addTearDown);
    final bridge = buildBridge();

    await bridge.load(_document());
    await _mount(tester, bridge);

    final id = webview.onlyViewId;
    expect(webview.javaScriptEnabled, contains(true));
    expect(webview.backgrounds, contains(const Color(0xFF000000)));
    expect(webview.channels, contains(BridgeProtocol.handlerName));
    expect(webview.creationParams, contains(id));
    expect(
      webview.htmlLoads.map((load) => load.html),
      contains(contains('<body>app</body>')),
    );

    await _drainProbe(tester);
  });

  testWidgets('events wait for the document and then go in order', (
    tester,
  ) async {
    webview = FakeWebViewBridge.use(addTearDown);
    final bridge = buildBridge();

    await bridge.load(_document());
    await _mount(tester, bridge);
    final id = webview.onlyViewId;

    await bridge.emit('state', <String, Object?>{'n': 1});
    await bridge.emit('state', <String, Object?>{'n': 2});

    expect(
      webview.scripts.where((s) => s.contains('__appSdkEmit')),
      isEmpty,
      reason: 'nothing can be delivered before the plugin calls back',
    );

    webview.sendMessage(id, '{"id":1,"method":"state.get"}');
    await tester.pump();
    await tester.pump();

    final emits = webview.scripts
        .where((s) => s.contains('__appSdkEmit'))
        .toList();
    expect(emits, hasLength(2));
    expect(emits.first, contains('"n":1'));
    expect(emits.last, contains('"n":2'));
    expect(requests.single.method, 'state.get');
    expect(webview.lastScript, contains(BridgeProtocol.replyFunction));

    await _drainProbe(tester);
  });

  testWidgets('the queue of an unborn document is capped', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    final bridge = buildBridge();

    await bridge.load(_document());
    await _mount(tester, bridge);
    final id = webview.onlyViewId;

    for (var i = 0; i < 40; i++) {
      await bridge.emit('state', <String, Object?>{'n': i});
    }

    webview.sendMessage(id, '{"id":1,"method":"state.get"}');
    await tester.pump();
    await tester.pump();

    final emits = webview.scripts
        .where((s) => s.contains('__appSdkEmit'))
        .toList();
    expect(emits, hasLength(32));
    expect(emits.first, contains('"n":8'));
    expect(emits.last, contains('"n":39'));

    await _drainProbe(tester);
  });

  testWidgets('once the plugin is live an event goes straight through', (
    tester,
  ) async {
    webview = FakeWebViewBridge.use(addTearDown);
    final bridge = buildBridge();

    await bridge.load(_document());
    await _mount(tester, bridge);
    webview.sendMessage(webview.onlyViewId, '{"id":1,"method":"state.get"}');
    await tester.pump();

    await bridge.emit('state', <String, Object?>{'n': 9});
    await tester.pump();

    expect(
      webview.scripts.where((s) => s.contains('__appSdkEmit')).single,
      contains('"n":9'),
    );

    await _drainProbe(tester);
  });

  testWidgets('a malformed message is still answered', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    final bridge = buildBridge();

    await bridge.load(_document());
    await _mount(tester, bridge);

    webview.sendMessage(webview.onlyViewId, 'not a request');
    await tester.pump();
    await tester.pump();

    expect(requests, isEmpty);
    expect(webview.lastScript, contains('E_INTERNAL'));
    expect(webview.lastScript, contains('Malformed request'));

    await _drainProbe(tester);
  });

  testWidgets('a throwing host handler becomes an E_INTERNAL reply', (
    tester,
  ) async {
    webview = FakeWebViewBridge.use(addTearDown);
    final bridge = buildBridge();

    await bridge.load(_document());
    await _mount(tester, bridge);

    answer = (request) => throw StateError('boom');
    webview.sendMessage(webview.onlyViewId, '{"id":4,"method":"users.get"}');
    await tester.pump();
    await tester.pump();

    expect(requests.single.id, 4);
    expect(webview.lastScript, contains('E_INTERNAL'));
    expect(webview.lastScript, contains('boom'));

    await _drainProbe(tester);
  });

  group('navigation delegation', () {
    Future<bool Function(String, {bool mainFrame})> policyFor(
      WidgetTester tester, {
      FrameOrigins frameOrigins = FrameOrigins.none,
    }) async {
      webview = FakeWebViewBridge.use(addTearDown);
      final bridge = buildBridge();
      await bridge.load(_document(frameOrigins: frameOrigins));
      await _mount(tester, bridge);

      final id = webview.onlyViewId;
      return (url, {bool mainFrame = true}) =>
          webview.allowsNavigation(id, url, mainFrame: mainFrame);
    }

    testWidgets('local schemes stay inside the sandbox', (tester) async {
      final allows = await policyFor(tester);

      for (final url in <String>[
        'file:///tmp/plugin/index.html',
        'about:blank',
        'data:text/html,<p>x</p>',
        'blob:https://api.test/1234',
      ]) {
        expect(allows(url), isTrue, reason: url);
      }

      await _drainProbe(tester);
    });

    testWidgets('external main-frame links are blocked', (tester) async {
      final allows = await policyFor(tester);

      expect(allows('https://example.com/away'), isFalse);

      await _drainProbe(tester);
    });

    testWidgets('a subframe keeps its own navigation', (tester) async {
      final allows = await policyFor(tester);

      expect(allows('https://example.com/embed', mainFrame: false), isTrue);

      await _drainProbe(tester);
    });

    testWidgets('a declared frame origin is allowed in the main frame', (
      tester,
    ) async {
      final allows = await policyFor(
        tester,
        frameOrigins: FrameOrigins.from(<String>['https://player.test']),
      );

      expect(allows('https://player.test/watch'), isTrue);
      expect(allows('https://other.test/watch'), isFalse);

      await _drainProbe(tester);
    });
  });

  testWidgets('a refresh of the same build mounts once', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    final bridge = buildBridge();

    await bridge.load(_document());
    await _mount(tester, bridge);
    await _mount(tester, bridge);

    expect(webview.viewBuilds.toSet(), hasLength(1));

    await _drainProbe(tester);
  });

  testWidgets('dispose tears the controller down and stops delivery', (
    tester,
  ) async {
    webview = FakeWebViewBridge.use(addTearDown);
    final bridge = buildBridge();

    await bridge.load(_document());
    await _mount(tester, bridge);
    final id = webview.onlyViewId;

    await _drainProbe(tester);
    await bridge.dispose();
    await tester.pump();

    expect(webview.disposedControllers, contains(id));

    final before = webview.scripts.length;
    await bridge.emit('state', <String, Object?>{'n': 1});
    expect(webview.scripts, hasLength(before));
  });

  testWidgets('a build served from disk is loaded by url', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    final bridge = buildBridge();

    final directory = Directory.systemTemp.createTempSync('novyse_bridge');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/index.html')
      ..writeAsStringSync('<html><body>on disk</body></html>');

    await tester.runAsync(() async {
      await bridge.load(
        PluginBuild(slug: 'disk', version: '1.0.0', filePath: file.path),
      );
    });
    await _mount(tester, bridge);
    await tester.pump();

    expect(webview.requestLoads, isNotEmpty);
    expect(webview.requestLoads.single, startsWith('http://127.0.0.1:'));

    // The server is real I/O: stopping it needs a real event loop.
    await tester.runAsync(bridge.dispose);
    await tester.pump(const Duration(seconds: 3));
    await _drainProbe(tester);
  });

  testWidgets('a document that never arrived is loaded again', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown)
      ..jsResult = '{"ready":"complete","href":"about:blank"}';
    final bridge = buildBridge();

    final directory = Directory.systemTemp.createTempSync('novyse_bridge');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/index.html')
      ..writeAsStringSync('<html><body>on disk</body></html>');

    await tester.runAsync(() async {
      await bridge.load(
        PluginBuild(slug: 'disk', version: '1.0.0', filePath: file.path),
      );
    });
    await _mount(tester, bridge);
    expect(webview.requestLoads, hasLength(1));

    // Two watch cycles: the first reloads, the second also asks for the url.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();

    expect(webview.requestLoads.length, greaterThan(1));

    // The plugin connecting ends the watch loop.
    webview.sendMessage(webview.onlyViewId, '{"id":1,"method":"state.get"}');
    await tester.pump(const Duration(seconds: 2));
    await tester.runAsync(bridge.dispose);
    await tester.pump(const Duration(seconds: 3));
    await _drainProbe(tester);
  });
}
