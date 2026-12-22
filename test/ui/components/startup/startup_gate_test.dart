import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/bootstrap/app_bootstrap.dart';
import 'package:novyse/ui/components/startup/startup_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBootstrap implements StartupBootstrap {
  _FakeBootstrap(this._ready);

  final Completer<AppBootstrapResult> _ready;
  int deferredCalls = 0;
  int logReadyCalls = 0;

  @override
  Future<AppBootstrapResult> get ready => _ready.future;

  @override
  int get elapsedMs => 0;

  @override
  Future<void> startDeferred() async {
    deferredCalls++;
  }

  @override
  void logReady() {
    logReadyCalls++;
  }
}

void main() {
  testWidgets('shows the splash, then the app, then deferred work', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await SharedPreferences.getInstance();
    final completer = Completer<AppBootstrapResult>();
    final bootstrap = _FakeBootstrap(completer);
    var starts = 0;

    await tester.pumpWidget(
      ProviderScope(
        child: StartupGate(
          args: const <String>[],
          starter: (_) {
            starts++;
            return bootstrap;
          },
          appBuilder: () => const SizedBox(key: Key('app')),
        ),
      ),
    );

    expect(find.byType(StartupSplash), findsOneWidget);
    expect(find.byKey(const Key('app')), findsNothing);
    expect(starts, 1);
    expect(bootstrap.deferredCalls, 0);

    completer.complete(
      AppBootstrapResult(preferences: preferences, phaseMs: const {}),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('app')), findsOneWidget);
    expect(find.byType(StartupSplash), findsNothing);
    expect(bootstrap.logReadyCalls, 1);
    expect(bootstrap.deferredCalls, 1);

    await tester.pump();
    expect(bootstrap.deferredCalls, 1);
  });

  testWidgets('shows the error view and retries the startup', (tester) async {
    final first = _FakeBootstrap(Completer<AppBootstrapResult>());
    final second = _FakeBootstrap(Completer<AppBootstrapResult>());
    final bootstraps = <_FakeBootstrap>[first, second];
    var index = 0;

    await tester.pumpWidget(
      StartupGate(
        args: const <String>[],
        starter: (_) => bootstraps[index++],
        appBuilder: () => const SizedBox(key: Key('app')),
      ),
    );

    first._ready.completeError(StateError('preferences failed'));
    await tester.pump();
    await tester.pump();

    expect(find.byType(StartupErrorView), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(index, 2);
    expect(find.byType(StartupSplash), findsOneWidget);
    expect(find.byType(StartupErrorView), findsNothing);
  });
}
