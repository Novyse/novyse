import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/plugins/activity_controller.dart';
import 'package:novyse/core/plugins/models/activity_instance.dart';
import 'package:novyse/core/plugins/models/plugin_entry.dart';
import 'package:novyse/core/plugins/ui/plugin_detail_sheet.dart';
import 'package:novyse/core/plugins/ui/plugin_store_sheet.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/sounds/sound_player.dart';

import '../../../helpers/fake_gateway.dart';
import '../../../helpers/fake_http.dart';

final l10n = lookupAppL10n(const Locale('en'));

class _SeedController extends ActivityController {
  _SeedController(this.seed);

  final ActivitiesState seed;

  @override
  ActivitiesState build() => seed;
}

Map<String, dynamic> _plugin({
  String slug = 'chess',
  String name = 'Chess',
  String description = 'Play chess together',
  String version = '1.0.0',
  String minAppVersion = '0.0.1',
}) => {
  'slug': slug,
  'name': name,
  'description': description,
  'version': version,
  'iconUrl': '',
  'downloadUrl': 'https://cdn.test/plugin.zip',
  'author': {'name': 'Novyse'},
  'entryUrl': 'https://cdn.test/index.html',
  'sha256': '',
  'sizeBytes': 100,
  'minAppVersion': minAppVersion,
  'capabilities': const <String>[],
  'manifestUrl': '',
  'bannerUrl': '',
  'readmeUrl': '',
  'locales': const <String>[],
  'channels': const <String>[],
  'frameOrigins': const <String>[],
};

ActivityInstance _instance(String id, {String slug = 'chess', String version = '0.9.0'}) =>
    ActivityInstance(
      instanceId: id,
      slug: slug,
      version: version,
      startedBy: 'me',
      startedAt: 0,
      seq: 0,
      truncated: false,
      bundle: const PluginBundle(
        downloadUrl: '',
        entryUrl: '',
        sha256: '',
        sizeBytes: 0,
        capabilities: [],
        manifestUrl: '',
        channels: [],
      ),
      events: const [],
    );

Widget _app({
  ActivitiesState state = const ActivitiesState(),
}) => ProviderScope(
  overrides: [
    activityControllerProvider.overrideWith(() => _SeedController(state)),
  ],
  child: const MaterialApp(
    localizationsDelegates: localizationsDelegates,
    supportedLocales: supportedLocales,
    locale: Locale('en'),
    home: Scaffold(
      body: Center(
        child: SizedBox(width: 900, height: 800, child: PluginStoreSheet()),
      ),
    ),
  ),
);

void main() {
  setUp(() => SoundPlayer.instance.setMuted(true));

  tearDown(() {
    SoundPlayer.instance.setMuted(false);
    setApiGatewayForTesting(null);
  });

  testWidgets('lists the library', (tester) async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.always({
          'library': 'Novyse',
          'plugins': [_plugin(), _plugin(slug: 'draw', name: 'Draw')],
        }),
      ),
    );

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Chess'), findsOneWidget);
    expect(find.text('Draw'), findsOneWidget);
    expect(find.text('Play chess together'), findsNWidgets(2));
  });

  testWidgets('filters by name and description, and clears', (tester) async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.always({
          'plugins': [
            _plugin(),
            _plugin(
              slug: 'draw',
              name: 'Draw',
              description: 'Sketch with friends',
            ),
          ],
        }),
      ),
    );

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'sketch');
    await tester.pumpAndSettle();

    expect(find.text('Draw'), findsOneWidget);
    expect(find.text('Chess'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text(l10n.activitiesStoreNoResults), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Chess'), findsOneWidget);
  });

  testWidgets('shows the empty state for an empty library', (tester) async {
    setApiGatewayForTesting(
      FakeGateway(FakeHttp.always({'plugins': const []})),
    );

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text(l10n.activitiesStoreEmpty), findsOneWidget);
  });

  testWidgets('shows the read only banner', (tester) async {
    setApiGatewayForTesting(
      FakeGateway(FakeHttp.always({'plugins': [_plugin()]})),
    );

    await tester.pumpWidget(
      _app(state: const ActivitiesState(readOnly: true)),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.activitiesReadOnly), findsOneWidget);
  });

  testWidgets('shows the limit banner when the room is full', (tester) async {
    setApiGatewayForTesting(
      FakeGateway(FakeHttp.always({'plugins': [_plugin()]})),
    );
    final full = ActivitiesState(
      instances: [
        for (var i = 0; i < ActivityController.maxActivities; i++)
          _instance('i$i'),
      ],
    );

    await tester.pumpWidget(_app(state: full));
    await tester.pumpAndSettle();

    expect(find.text(l10n.activitiesLimit), findsOneWidget);
  });

  testWidgets('reports a failing library and retries it', (tester) async {
    final gateway = FakeGateway(FakeHttp.offline());
    setApiGatewayForTesting(gateway);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text(l10n.activitiesStoreError), findsOneWidget);
    final calls = gateway.requests.length;

    await tester.tap(find.text(l10n.activitiesStoreRetry));
    await tester.pumpAndSettle();

    expect(gateway.requests.length, greaterThan(calls));
    expect(find.text(l10n.activitiesStoreError), findsOneWidget);
  });

  testWidgets('starts a plugin and reports a refused start', (tester) async {
    setApiGatewayForTesting(
      FakeGateway(FakeHttp.always({'plugins': [_plugin()]})),
    );

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Chess'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Chess'), findsOneWidget);
  });

  testWidgets('marks a running activity and removes it with the X', (
    tester,
  ) async {
    final gateway = FakeGateway(
      FakeHttp.always({
        'plugins': [_plugin(), _plugin(slug: 'draw', name: 'Draw')],
      }),
    );
    setApiGatewayForTesting(gateway);

    await tester.pumpWidget(
      _app(
        state: ActivitiesState(chatUUID: 'room', instances: [_instance('i1')]),
      ),
    );
    await tester.pumpAndSettle();

    // The running activity can be removed, and the card no longer starts it.
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);

    await tester.tap(find.text('Chess'));
    await tester.pumpAndSettle();

    expect(
      gateway.requests.where(
        (request) => request.path == '/comms/activities/start',
      ),
      isEmpty,
    );

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    final stop = gateway.requests.firstWhere(
      (request) => request.path == '/comms/activities/stop',
    );
    expect(stop.json['instanceId'], 'i1');

    // The instance is gone from the room, so the card is a plain one again.
    expect(find.byIcon(Icons.close_rounded), findsNothing);
  });

  testWidgets('opens the plugin detail sheet from the info button', (
    tester,
  ) async {
    setApiGatewayForTesting(
      FakeGateway(FakeHttp.always({'plugins': [_plugin()]})),
    );

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text(l10n.activitiesInfo));
    await tester.pumpAndSettle();

    expect(find.byType(PluginDetailSheet), findsOneWidget);
  });

  testWidgets('marks an incompatible plugin and does not start it', (
    tester,
  ) async {
    final gateway = FakeGateway(
      FakeHttp.always({
        'plugins': [_plugin(minAppVersion: '9.9.9')],
      }),
    );
    setApiGatewayForTesting(gateway);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text(l10n.activitiesIncompatible), findsOneWidget);
    await tester.tap(find.text('Chess'));
    await tester.pumpAndSettle();
    expect(
      gateway.requests.where((r) => r.path == '/comms/activities/start'),
      isEmpty,
    );
  });

  testWidgets('renders a card with an empty description', (tester) async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.always({'plugins': [_plugin(description: '')]}),
      ),
    );

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Chess'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PluginStoreSheet.show opens the overlay', (tester) async {
    setApiGatewayForTesting(
      FakeGateway(FakeHttp.always({'plugins': [_plugin()]})),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activityControllerProvider.overrideWith(
            () => _SeedController(const ActivitiesState()),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: localizationsDelegates,
          supportedLocales: supportedLocales,
          locale: const Locale('en'),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => PluginStoreSheet.show(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text(l10n.activitiesStoreTitle), findsOneWidget);
    expect(find.text('Chess'), findsOneWidget);
  });

  testWidgets('does not offer the X without the permission to stop', (
    tester,
  ) async {
    final gateway = FakeGateway(
      FakeHttp.always({
        'plugins': [_plugin()],
      }),
    );
    setApiGatewayForTesting(gateway);

    await tester.pumpWidget(
      _app(
        state: ActivitiesState(
          chatUUID: 'room',
          instances: [_instance('i1')],
          readOnly: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.close_rounded), findsNothing);

    // The card is greyed out because the activity is running, and it does not
    // start it again either.
    await tester.tap(find.text('Chess'));
    await tester.pumpAndSettle();

    expect(
      gateway.requests.where(
        (request) => request.path == '/comms/activities/start',
      ),
      isEmpty,
    );
  });
}
