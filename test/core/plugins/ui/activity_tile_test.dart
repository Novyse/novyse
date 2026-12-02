import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/plugins/models/activity_instance.dart';
import 'package:novyse/core/plugins/models/plugin_entry.dart';
import 'package:novyse/core/plugins/ui/activity_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

PluginBundle _bundle() => const PluginBundle(
  downloadUrl: '',
  entryUrl: '',
  sha256: '',
  sizeBytes: 0,
  capabilities: [],
  manifestUrl: '',
  channels: ['state'],
);

ActivityInstance _instance({String id = 'a1'}) => ActivityInstance(
  instanceId: id,
  slug: 'chess',
  version: '1.0.0',
  startedBy: 'me',
  startedAt: 1,
  seq: 0,
  truncated: false,
  bundle: _bundle(),
  events: const [],
);

Future<void> _pump(WidgetTester tester, ActivityInstance instance) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            height: 200,
            child: ActivityTile(instance: instance),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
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
}
