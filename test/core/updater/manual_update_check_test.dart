import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/updater/manual_update_check.dart';

import '../../helpers/fake_gateway.dart';
import '../../helpers/fake_http.dart';

final _l10n = lookupAppL10n(const Locale('en'));

Widget _app(Gateway gateway) => ProviderScope(
  overrides: [apiGatewayProvider.overrideWithValue(gateway)],
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: Scaffold(
      body: Consumer(
        builder: (context, ref, _) => Builder(
          builder: (buttonContext) => TextButton(
            onPressed: () => handleManualUpdateCheck(ref, buttonContext),
            child: const Text('check'),
          ),
        ),
      ),
    ),
  ),
);

Future<void> _clearSnackBars(WidgetTester tester) async {
  tester
      .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
      .clearSnackBars();
  await tester.pumpAndSettle();
}

void main() {
  group('compareVersions', () {
    test('equal versions compare to zero', () {
      expect(compareVersions('1.3.0-20261013.0', '1.3.0-20261013.0'), 0);
      expect(compareVersions('1.3.0', '1.3.0'), 0);
    });

    test('older current version compares negative', () {
      expect(compareVersions('1.2.0-20261013.0', '1.3.0-20261013.0'), lessThan(0));
      expect(compareVersions('1.3.0-20261012.0', '1.3.0-20261013.0'), lessThan(0));
      expect(compareVersions('1.3.0', '1.3.1'), lessThan(0));
    });

    test('newer current version compares positive', () {
      expect(
        compareVersions('1.4.0-20261014.0', '1.3.0-20261013.0'),
        greaterThan(0),
      );
    });

    test('missing segments count as zero', () {
      expect(compareVersions('1.3', '1.3.0'), 0);
      expect(compareVersions('1.3.0', '1.3'), 0);
    });

    test('numeric (not lexicographic) segment comparison', () {
      expect(compareVersions('1.3.0-20261013.9', '1.3.0-20261013.10'), lessThan(0));
    });
  });

  group('handleManualUpdateCheck', () {
    Future<void> start(WidgetTester tester, Gateway gateway) async {
      await tester.pumpWidget(_app(gateway));
      await tester.tap(find.text('check'));
      // Finish the entrance animation so the snackbar auto-dismiss timer starts.
      await tester.pumpAndSettle();
    }

    testWidgets('reports an up-to-date client', (tester) async {
      await start(
        tester,
        FakeGateway(
          FakeHttp.replying(
            (_) => {'status': 'ok', 'version': '1.0.0'},
          ),
        ),
      );
      expect(find.text(_l10n.updaterChecking), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.updaterNoUpdate), findsOneWidget);

      await _clearSnackBars(tester);
    });

    testWidgets('emits the update event when the server is newer', (
      tester,
    ) async {
      final events = <ClientUpdateRequiredEvent>[];
      final sub = eventBus.on<ClientUpdateRequiredEvent>().listen(events.add);
      addTearDown(sub.cancel);

      await start(
        tester,
        FakeGateway(
          FakeHttp.replying(
            (_) => {'status': 'ok', 'version': '99.0.0'},
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(events, hasLength(1));
      expect(events.single.minVersion, '99.0.0');
      expect(find.text(_l10n.updaterNoUpdate), findsNothing);

      await _clearSnackBars(tester);
    });

    testWidgets('reports a failed check', (tester) async {
      await start(tester, FakeGateway.failure());
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(find.text(_l10n.updaterCheckFailed), findsOneWidget);

      await _clearSnackBars(tester);
    });

    testWidgets('treats a reply without a version as a failure', (
      tester,
    ) async {
      await start(
        tester,
        FakeGateway(FakeHttp.replying((_) => {'status': 'ok'})),
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(find.text(_l10n.updaterCheckFailed), findsOneWidget);

      await _clearSnackBars(tester);
    });
  });
}
