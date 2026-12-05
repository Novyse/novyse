import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/button/app_button.dart';
import 'package:novyse/ui/components/status/status_message.dart';
import 'package:novyse/ui/components/turnstile/turnstile_modal.dart';
import 'package:novyse/ui/components/turnstile/turnstile_widget.dart';

import '../../../helpers/fake_webview_bridge.dart';

final l10n = lookupAppL10n(const Locale('en'));

/// The modal is the host around the challenge: it closes itself with the token
/// and turns a failure into a retry. The challenge itself runs on
/// [FakeWebViewBridge].
void main() {
  late FakeWebViewBridge webview;
  late String? result;
  late bool popped;

  setUp(() {
    result = null;
    popped = false;
  });

  Future<void> open(WidgetTester tester, {String siteKey = 'key'}) async {
    popped = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<String>(
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        body: TurnstileModal(siteKey: siteKey, action: 'login'),
                      ),
                    ),
                  );
                  popped = true;
                },
                child: const Text('verify'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('verify'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
  }

  void send(Map<String, Object?> payload) {
    webview.sendMessage(
      webview.latestViewId,
      jsonEncode(payload),
      channel: 'TurnstileBridge',
    );
  }

  testWidgets('opens the challenge without an error banner', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);

    await open(tester);

    expect(find.byType(TurnstileWidget), findsOneWidget);
    expect(find.byType(StatusMessage), findsNothing);
    expect(find.byType(AppButton), findsNothing);
    expect(popped, isFalse);
  });

  testWidgets('solving the challenge closes the modal with the token', (
    tester,
  ) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await open(tester);

    send(<String, Object?>{'type': 'token', 'value': 'verified-token'});
    await tester.pumpAndSettle();

    expect(popped, isTrue);
    expect(result, 'verified-token');
  });

  testWidgets('a failure shows the error and a retry', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await open(tester);

    send(<String, Object?>{'type': 'error', 'value': 'load-timeout'});
    await tester.pump();
    await tester.pump();

    expect(find.byType(StatusMessage), findsOneWidget);
    expect(find.text(l10n.turnstileVerificationFailed), findsOneWidget);
    expect(find.widgetWithText(AppButton, l10n.retry), findsOneWidget);
    expect(popped, isFalse);
  });

  testWidgets('an expired challenge is a failure', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await open(tester);

    send(<String, Object?>{'type': 'expired'});
    await tester.pump();
    await tester.pump();

    expect(find.text(l10n.turnstileVerificationFailed), findsOneWidget);
  });

  testWidgets('retry clears the error and mounts a fresh challenge', (
    tester,
  ) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await open(tester);
    final firstController = webview.onlyViewId;

    send(<String, Object?>{'type': 'error', 'value': 'boom'});
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.turnstileVerificationFailed), findsOneWidget);

    await tester.tap(find.widgetWithText(AppButton, l10n.retry));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.byType(StatusMessage), findsNothing);
    expect(find.byType(TurnstileWidget), findsOneWidget);
    expect(webview.latestViewId, isNot(firstController));

    // The new challenge can still succeed.
    send(<String, Object?>{'type': 'token', 'value': 'after-retry'});
    await tester.pumpAndSettle();

    expect(result, 'after-retry');
  });

  testWidgets('an empty token does not close the modal', (tester) async {
    webview = FakeWebViewBridge.use(addTearDown);
    await open(tester);

    send(<String, Object?>{'type': 'token', 'value': ''});
    await tester.pump();

    expect(popped, isFalse);
    expect(find.byType(TurnstileWidget), findsOneWidget);
  });
}
