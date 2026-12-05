import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:webview_core/src/platform_bridge.dart';
import 'package:webview_core/webview_all.dart';

/// A [WebViewPlatformBridge] that never touches a native view.
///
/// `webview_core` resolves its bridge through
/// `WebViewPlatformBridge.debugOverrideInstance`, so installing this fake is
/// enough to drive every widget built on a `WebViewController` on the VM:
/// nothing is rendered and nothing is loaded, the calls are recorded instead.
///
/// The fake also stands in for the platform side of the lifecycle. A real
/// engine reports the creation of its view with `handleViewCreated`, which is
/// what flushes the operations queued before mount; tests that need those
/// commands to run call [attach] (or just mount a `WebViewWidget`, which calls
/// [buildView]).
class FakeWebViewBridge extends WebViewPlatformBridge {
  /// The bridges installed by [use], in order, so a test can restore the
  /// previous one with [restore].
  static final List<FakeWebViewBridge?> _installed = <FakeWebViewBridge?>[];

  /// Installs a fake bridge for the current test.
  ///
  /// The returned bridge records everything the widget under test asks the
  /// engine to do. [addTearDown] restores the previous bridge.
  static FakeWebViewBridge use(void Function(void Function()) addTearDown) {
    final previous = WebViewPlatformBridge.active;
    final bridge = FakeWebViewBridge();
    _installed.add(bridge);
    WebViewPlatformBridge.debugOverrideInstance = bridge;
    addTearDown(() {
      WebViewPlatformBridge.debugOverrideInstance = previous;
      _installed.removeLast();
    });
    return bridge;
  }

  /// Callback sink of every controller, by id.
  final Map<int, WebViewPlatformCallbacks> callbacks =
      <int, WebViewPlatformCallbacks>{};

  /// Parameters of every view the widgets asked to build, by controller id.
  final Map<int, WebViewCreationParams> creationParams =
      <int, WebViewCreationParams>{};

  /// Controller ids whose view was built, once per `buildView` call.
  final List<int> viewBuilds = <int>[];

  /// HTML handed to `loadHtmlString`, with the base url that came with it.
  final List<({String html, String? baseUrl})> htmlLoads =
      <({String html, String? baseUrl})>[];

  /// Requests handed to `loadRequest`.
  final List<String> requestLoads = <String>[];

  /// Paths handed to `loadFile`.
  final List<String> fileLoads = <String>[];

  /// Assets handed to `loadFlutterAsset`.
  final List<String> assetLoads = <String>[];

  /// Scripts handed to `runJavaScript(ReturningResult)`.
  final List<String> scripts = <String>[];

  /// JavaScript mode of every `setJavaScriptEnabled` call.
  final List<bool> javaScriptEnabled = <bool>[];

  /// Background colors of every `setBackgroundColor` call.
  final List<Color> backgrounds = <Color>[];

  /// User agents of every `setUserAgent` call.
  final List<String?> userAgents = <String?>[];


  /// Names of the channels registered, in order.
  final List<String> channels = <String>[];

  /// Controller ids passed to `dispose`.
  final List<int> disposedControllers = <int>[];

  /// Value returned by `runJavaScriptReturningResult`.
  ///
  /// Defaults to a finished document, which is what the sandbox probes for: a
  /// probe that never finishes would leave its timer pending after the test.
  /// Set [onScript] instead when the answer has to depend on the script.
  Object? jsResult = '{"ready":"complete","href":"https://plugin.test/"}';

  /// Answers `runJavaScriptReturningResult`; wins over [jsResult].
  Object? Function(String script)? onScript;

  /// Scripts whose evaluation was asked to throw.
  String? throwOnScriptContaining;

  /// The most recent script sent to the page.
  String? get lastScript => scripts.isEmpty ? null : scripts.last;

  /// The controller id of the most recently built view.
  ///
  /// Use this instead of [onlyViewId] when the widget under test replaces its
  /// controller (a retry, a new source) and the old one may still be mounted.
  int get latestViewId {
    if (viewBuilds.isEmpty) throw StateError('No view was built');
    return viewBuilds.last;
  }

  /// The controller id of the only controller that owns a view.
  int get onlyViewId {
    final ids = viewBuilds.toSet();
    if (ids.length != 1) {
      throw StateError('Expected 1 view, got ${ids.length}');
    }
    return ids.single;
  }

  /// Asks [controllerId] whether [url] may load, as its engine would.
  ///
  /// `webview_core` keeps the navigation policy on the controller, so the
  /// question travels through the callback sink rather than the bridge.
  bool allowsNavigation(
    int controllerId,
    String url, {
    bool mainFrame = true,
  }) {
    final sink = callbacks[controllerId];
    if (sink == null) {
      throw StateError('No callbacks for $controllerId');
    }
    return sink.handleNavigationRequest(
          controllerId,
          NavigationRequest(url: url, isMainFrame: mainFrame),
        )
        as bool;
  }

  /// Tells the controller its view exists, flushing the queued operations.
  void attach(int controllerId) =>
      callbacks[controllerId]?.handleViewCreated(controllerId);

  /// Delivers a JavaScript message on [channel], as the engine would.
  void sendMessage(
    int controllerId,
    String message, {
    String channel = 'appSdk',
  }) {
    callbacks[controllerId]?.handleJavaScriptMessage(
      controllerId,
      channel,
      message,
    );
  }

  /// The url the page reports, for the reload watcher.
  String? currentUrlValue;

  @override
  Future<String?> currentUrl(int controllerId) async => currentUrlValue;

  @override
  Future<String?> getTitle(int controllerId) async => null;

  @override
  Future<bool> canGoBack(int controllerId) async => false;

  @override
  Future<bool> canGoForward(int controllerId) async => false;

  /// Reports that the page at [url] started loading.
  void pageStarted(int controllerId, String url) =>
      callbacks[controllerId]?.handlePageStarted(controllerId, url);

  /// Reports that the page at [url] finished loading.
  void pageFinished(int controllerId, String url) =>
      callbacks[controllerId]?.handlePageFinished(controllerId, url);

  @override
  void registerController(int controllerId, WebViewPlatformCallbacks sink) {
    callbacks[controllerId] = sink;
  }

  @override
  void unregisterController(int controllerId) {
    callbacks.remove(controllerId);
  }

  @override
  Widget buildView({
    required BuildContext context,
    required WebViewCreationParams params,
    Key? key,
  }) {
    viewBuilds.add(params.controllerId);
    creationParams[params.controllerId] = params;
    final html = params.initialHtml;
    if (html != null) {
      htmlLoads.add((html: html, baseUrl: params.initialBaseUrl));
    }
    final url = params.initialUrl;
    if (url != null) {
      requestLoads.add(url);
    }
    attach(params.controllerId);
    return SizedBox.expand(key: key);
  }

  @override
  Future<void> loadHtmlString(
    int controllerId,
    String html, {
    String? baseUrl,
  }) async {
    htmlLoads.add((html: html, baseUrl: baseUrl));
  }

  @override
  Future<void> loadRequest(
    int controllerId, {
    required String url,
    required String method,
    required Map<String, String> headers,
    Uint8List? body,
  }) async {
    requestLoads.add(url);
  }

  @override
  Future<void> loadFile(int controllerId, String path) async {
    fileLoads.add(path);
  }

  @override
  Future<void> loadFlutterAsset(int controllerId, String assetKey) async {
    assetLoads.add(assetKey);
  }

  @override
  Future<void> setJavaScriptEnabled(int controllerId, bool enabled) async {
    javaScriptEnabled.add(enabled);
  }

  @override
  Future<void> setBackgroundColor(int controllerId, Color color) async {
    backgrounds.add(color);
  }

  @override
  Future<void> setUserAgent(int controllerId, String? userAgent) async {
    userAgents.add(userAgent);
  }

  @override
  Future<void> setHasNavigationDecision(int controllerId, bool enabled) async {}

  @override
  Future<void> addJavaScriptChannel(int controllerId, String name) async {
    channels.add(name);
  }

  @override
  Future<void> removeJavaScriptChannel(int controllerId, String name) async {
    channels.remove(name);
  }

  @override
  Future<void> runJavaScript(int controllerId, String script) async {
    scripts.add(script);
    _throwIfAsked(script);
  }

  @override
  Future<Object?> runJavaScriptReturningResult(
    int controllerId,
    String script,
  ) async {
    scripts.add(script);
    _throwIfAsked(script);
    final answer = onScript;
    return answer == null ? jsResult : answer(script);
  }

  @override
  Future<void> dispose(int controllerId) async {
    disposedControllers.add(controllerId);
    callbacks.remove(controllerId);
  }

  void _throwIfAsked(String script) {
    final needle = throwOnScriptContaining;
    if (needle != null && script.contains(needle)) {
      throw StateError('script rejected: $needle');
    }
  }

  /// Everything not used by these tests answers successfully and quietly.
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName.toString().contains('buildView')) {
      return const SizedBox.shrink();
    }
    return Future<dynamic>.value();
  }

}
