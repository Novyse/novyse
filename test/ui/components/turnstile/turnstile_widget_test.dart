import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/turnstile/turnstile_widget.dart';
import 'package:webview_core/webview_all.dart';

import '../../../helpers/fake_webview_bridge.dart';

/// The challenge runs on the VM against [FakeWebViewBridge]: the widget asks
/// for a document and the test answers as the page would, by posting JSON on
/// the `TurnstileBridge` channel.
void main() {
  late FakeWebViewBridge webview;
  late List<String> tokens;
  late int expirations;
  late List<String> errors;

  setUp(() {
    tokens = <String>[];
    expirations = 0;
    errors = <String>[];
  });

  Future<void> pump(
    WidgetTester tester, {
    String siteKey = 'test-site-key',
    String theme = 'dark',
    String? action = 'login',
    String? language = 'it',
    bool withCallbacks = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TurnstileWidget(
              siteKey: siteKey,
              baseUrl: 'https://api.test',
              theme: theme,
              action: action,
              language: language,
              onTokenReceived: withCallbacks ? tokens.add : null,
              onTokenExpired: withCallbacks ? () => expirations++ : null,
              onError: withCallbacks ? errors.add : null,
            ),
          ),
        ),
      ),
    );
    // The view is created only after the container was laid out.
    await tester.pump();
    await tester.pump();
    await tester.pump();
  }

  void send(Map<String, Object?> payload) {
    webview.sendMessage(
      webview.onlyViewId,
      jsonEncode(payload),
      channel: 'TurnstileBridge',
    );
  }

  testWidgets('shows the loader until the challenge is mounted', (
    tester,
  ) async {
    webview = FakeWebViewBridge.use(addTearDown);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: TurnstileWidget(siteKey: 'k', baseUrl: 'https://api.test'),
          ),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(WebViewWidget), findsNothing);
  });

  testWidgets('loads a challenge for the configured key', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await pump(tester);

    expect(find.byType(WebViewWidget), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    final html = webview.htmlLoads.single.html;
    expect(html, contains('"test-site-key"'));
    expect(html, contains('"dark"'));
    expect(html, contains('action: "login"'));
    expect(html, contains('language: "it"'));
    expect(html, contains('challenges.cloudflare.com'));
    expect(webview.htmlLoads.single.baseUrl, 'https://api.test');

    // The configuration applied before mount travels with the view.
    final params = webview.creationParams[webview.onlyViewId]!;
    expect(params.javaScriptEnabled, isTrue);
    expect(params.channelNames, contains('TurnstileBridge'));
    expect(params.backgroundColor, Colors.transparent);
  });

  testWidgets('omits action and language when they are not given', (
    tester,
  ) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await pump(tester, action: null, language: null, theme: 'light');

    final html = webview.htmlLoads.single.html;
    expect(html, contains('"light"'));
    expect(html, isNot(contains('action:')));
    expect(html, isNot(contains('language:')));
  });

  testWidgets('a token closes the loop with the host', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await pump(tester);

    send(<String, Object?>{'type': 'token', 'value': 'solved-token'});
    await tester.pump();

    expect(tokens, <String>['solved-token']);
    expect(errors, isEmpty);
  });

  testWidgets('an empty token is ignored', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await pump(tester);

    send(<String, Object?>{'type': 'token', 'value': ''});
    send(<String, Object?>{'type': 'token'});
    await tester.pump();

    expect(tokens, isEmpty);
  });

  testWidgets('an expired challenge is reported', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await pump(tester);

    send(<String, Object?>{'type': 'expired'});
    await tester.pump();

    expect(expirations, 1);
  });

  testWidgets('an error is reported with its text', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await pump(tester);

    send(<String, Object?>{'type': 'error', 'value': 'turnstile-load-timeout'});
    await tester.pump();

    expect(errors, <String>['turnstile-load-timeout']);
  });

  testWidgets('an error without a value still reports something', (
    tester,
  ) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await pump(tester);

    send(<String, Object?>{'type': 'error'});
    await tester.pump();

    expect(errors, <String>['unknown error']);
  });

  testWidgets('unknown message types are ignored', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await pump(tester);

    send(<String, Object?>{'type': 'something-else', 'value': 'x'});
    await tester.pump();

    expect(tokens, isEmpty);
    expect(errors, isEmpty);
    expect(expirations, 0);
  });

  testWidgets('a message that is not JSON is reported as an error', (
    tester,
  ) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await pump(tester);

    webview.sendMessage(
      webview.onlyViewId,
      'not json',
      channel: 'TurnstileBridge',
    );
    await tester.pump();

    expect(errors.single, contains('FormatException'));
  });

  testWidgets('the widget survives a host without callbacks', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await pump(tester, withCallbacks: false);

    send(<String, Object?>{'type': 'token', 'value': 'solved'});
    send(<String, Object?>{'type': 'expired'});
    send(<String, Object?>{'type': 'error', 'value': 'nope'});
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('unmounting disposes the controller', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await pump(tester);
    final id = webview.onlyViewId;

    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    await tester.pump();

    expect(webview.disposedControllers, contains(id));
  });
}
