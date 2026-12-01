import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/activity_controller.dart';
import 'package:novyse/core/plugins/bridge/bridge_protocol.dart';
import 'package:novyse/core/plugins/models/activity_instance.dart';
import 'package:novyse/core/plugins/models/plugin_entry.dart';

/// The controller keeps its state private; a test subclass can seed it
/// without going through a room join (which needs a live connection).
class _SeedController extends ActivityController {
  void seed(ActivitiesState value) => state = value;
}

PluginBundle _bundle({
  List<String> capabilities = const ['stream'],
  List<String> channels = const ['state', 'action', 'stream', 'file'],
}) => PluginBundle(
  downloadUrl: '',
  entryUrl: '',
  sha256: '',
  sizeBytes: 0,
  capabilities: capabilities,
  manifestUrl: '',
  channels: channels,
);

ActivityInstance _instance({
  String id = 'a1',
  PluginBundle? bundle,
}) => ActivityInstance(
  instanceId: id,
  slug: 'chess',
  version: '1.0.0',
  startedBy: 'me',
  startedAt: 1000,
  seq: 7,
  truncated: false,
  bundle: bundle ?? _bundle(),
  events: const [],
);

BridgeRequest _request(
  String method, {
  Map<String, dynamic>? params,
  int id = 1,
}) => BridgeRequest(id: id, method: method, params: params);

void main() {
  late ProviderContainer container;
  late _SeedController controller;

  void seed({
    List<ActivityInstance>? instances,
    bool readOnly = false,
  }) {
    controller.seed(
      ActivitiesState(
        chatUUID: 'room-1',
        subID: 2,
        instances: instances ?? [_instance()],
        participants: const ['me_session', 'other_session'],
        readOnly: readOnly,
        nativePlayers: const {},
      ),
    );
  }

  setUp(() {
    container = ProviderContainer(
      overrides: [activityControllerProvider.overrideWith(_SeedController.new)],
    );
    controller =
        container.read(activityControllerProvider.notifier) as _SeedController;
  });

  tearDown(() => container.dispose());

  group('state', () {
    test('exposes the server clock', () {
      final before = DateTime.now().millisecondsSinceEpoch;
      seed();

      expect(controller.serverNow, greaterThanOrEqualTo(before));
    });

    test('isRoom and byId answer for the seeded room', () {
      seed();

      final state = container.read(activityControllerProvider);
      expect(state.isRoom('room-1', 2), isTrue);
      expect(state.isRoom('room-1', 0), isFalse);
      expect(state.byId('a1')?.slug, 'chess');
      expect(state.byId('missing'), isNull);
      expect(controller.participants, ['me_session', 'other_session']);
    });

    test('copyWith can clear the room and the error', () {
      const state = ActivitiesState(chatUUID: 'c', error: 'E', loading: true);

      final cleared = state.copyWith(chatUUID: () => null, error: () => null);

      expect(cleared.chatUUID, isNull);
      expect(cleared.error, isNull);
      expect(cleared.loading, isTrue);
    });

    test('commands carry the anchor of the menu', () {
      const command = ActivityCommand(
        'a1',
        ActivityCommandKind.menu,
        anchor: Offset(1, 2),
      );

      expect(command.withAnchor(const Offset(3, 4)).anchor, const Offset(3, 4));
      expect(command.instanceId, 'a1');
    });
  });

  group('init', () {
    test('answers with the instance, the room and the theme', () async {
      seed();

      final reply = await controller.handleRequest('a1', _request('init'));

      expect(reply.ok, isTrue);
      final payload = reply.result! as Map<String, Object?>;
      expect(payload['instanceId'], 'a1');
      expect(payload['plugin'], {'slug': 'chess', 'version': '1.0.0'});
      expect(payload['room'], {'chatUUID': 'room-1', 'subID': 2});
      expect(payload['participants'], ['me_session', 'other_session']);
      expect(payload['readOnly'], isFalse);
      expect(payload['capabilities'], ['stream']);
      expect((payload['state']! as Map)['seq'], 7);
      expect(payload['theme'], isA<String>());
      expect(payload['locale'], isA<String>());
    });

    test('refuses an unknown instance', () async {
      seed();

      final reply = await controller.handleRequest('missing', _request('init'));

      expect(reply.ok, isFalse);
      expect(reply.code, 'E_FORBIDDEN');
    });
  });

  group('state.send', () {
    test('refuses a read only room', () async {
      seed(readOnly: true);

      final reply = await controller.handleRequest(
        'a1',
        _request('state.send', params: {'type': 't', 'data': {}}),
      );

      expect(reply.code, 'E_FORBIDDEN');
      expect(reply.message, 'Read only');
    });

    test('refuses an unknown instance', () async {
      seed();

      final reply = await controller.handleRequest(
        'missing',
        _request('state.send', params: {'type': 't'}),
      );

      expect(reply.code, 'E_FORBIDDEN');
    });

    test('refuses a bundle without the state channel', () async {
      seed(instances: [_instance(bundle: _bundle(channels: ['action']))]);

      final reply = await controller.handleRequest(
        'a1',
        _request('state.send', params: {'type': 't'}),
      );

      expect(reply.code, 'E_CAPABILITY');
    });

    test('refuses a missing type', () async {
      seed();

      final reply = await controller.handleRequest(
        'a1',
        _request('state.send', params: {'data': {}}),
      );

      expect(reply.code, 'E_INTERNAL');
      expect(reply.message, 'No type');
    });
  });

  group('action.send', () {
    test('refuses a read only room', () async {
      seed(readOnly: true);

      final reply = await controller.handleRequest(
        'a1',
        _request('action.send', params: {'type': 'tap'}),
      );

      expect(reply.code, 'E_FORBIDDEN');
    });

    test('refuses a missing type', () async {
      seed();

      final reply = await controller.handleRequest(
        'a1',
        _request('action.send', params: {}),
      );

      expect(reply.code, 'E_INTERNAL');
    });

    test('refuses an unknown instance', () async {
      seed();

      final reply = await controller.handleRequest(
        'missing',
        _request('action.send', params: {'type': 'tap'}),
      );

      expect(reply.code, 'E_FORBIDDEN');
    });

    test('refuses a bundle without the action channel', () async {
      seed(instances: [_instance(bundle: _bundle(channels: ['state']))]);

      final reply = await controller.handleRequest(
        'a1',
        _request('action.send', params: {'type': 'tap'}),
      );

      expect(reply.code, 'E_CAPABILITY');
    });
  });

  group('stream.send', () {
    test('refuses an unknown instance', () async {
      seed();

      final reply = await controller.handleRequest(
        'missing',
        _request('stream.send', params: {'data': base64Encode([1])}),
      );

      expect(reply.code, 'E_FORBIDDEN');
    });

    test('refuses a bundle without the stream capability', () async {
      seed(
        instances: [
          _instance(bundle: _bundle(capabilities: [], channels: ['stream'])),
        ],
      );

      final reply = await controller.handleRequest(
        'a1',
        _request('stream.send', params: {'data': base64Encode([1])}),
      );

      expect(reply.code, 'E_CAPABILITY');
    });

    test('refuses a bundle without the stream channel', () async {
      seed(
        instances: [
          _instance(
            bundle: _bundle(capabilities: ['stream'], channels: ['state']),
          ),
        ],
      );

      final reply = await controller.handleRequest(
        'a1',
        _request('stream.send', params: {'data': base64Encode([1])}),
      );

      expect(reply.code, 'E_CAPABILITY');
    });

    test('refuses a read only room', () async {
      seed(readOnly: true);

      final reply = await controller.handleRequest(
        'a1',
        _request('stream.send', params: {'data': base64Encode([1])}),
      );

      expect(reply.code, 'E_FORBIDDEN');
    });

    test('refuses missing data', () async {
      seed();

      final reply = await controller.handleRequest(
        'a1',
        _request('stream.send'),
      );

      expect(reply.code, 'E_INTERNAL');
      expect(reply.message, 'No data');
    });

    test('refuses an oversized packet', () async {
      seed();

      final reply = await controller.handleRequest(
        'a1',
        _request(
          'stream.send',
          params: {'data': base64Encode(List.filled(9000, 0))},
        ),
      );

      expect(reply.code, 'E_TOO_LARGE');
    });
  });

  group('player', () {
    test('opens only http(s) urls', () async {
      seed();

      for (final url in ['ftp://a.b', 'javascript:1', '/tmp/a.mp4', '']) {
        final reply = await controller.handleRequest(
          'a1',
          _request('player.open', params: {'url': url}),
        );
        expect(reply.code, 'E_UNSUPPORTED', reason: url);
      }

      final ok = await controller.handleRequest(
        'a1',
        _request('player.open', params: {'url': 'https://cdn.test/a.mp4'}),
      );

      expect(ok.ok, isTrue);
      expect(
        container.read(activityControllerProvider).nativePlayers['a1'],
        'https://cdn.test/a.mp4',
      );
    });

    test('closes the native player', () async {
      seed();
      await controller.handleRequest(
        'a1',
        _request('player.open', params: {'url': 'https://cdn.test/a.mp4'}),
      );

      final reply = await controller.handleRequest(
        'a1',
        _request('player.close'),
      );

      expect(reply.ok, isTrue);
      expect(
        container.read(activityControllerProvider).nativePlayers,
        isEmpty,
      );
    });

    test('sync requires a position and reports playing', () async {
      seed();

      final missing = await controller.handleRequest(
        'a1',
        _request('player.sync', params: {}),
      );
      expect(missing.code, 'E_INTERNAL');

      final events = <({String instanceId, bool playing, double position})>[];
      final sub = controller.nativePlayerSync.listen(events.add);
      addTearDown(sub.cancel);

      final reply = await controller.handleRequest(
        'a1',
        _request(
          'player.sync',
          params: {'position': 12.5, 'playing': true},
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(reply.ok, isTrue);
      expect(events.single.instanceId, 'a1');
      expect(events.single.playing, isTrue);
      expect(events.single.position, 12.5);
    });
  });

  group('users and storage', () {
    test('users.get answers null for unknown users', () async {
      seed();

      final reply = await controller.handleRequest(
        'a1',
        _request('users.get', params: {'uuid': 'unknown'}),
      );

      expect(reply.ok, isTrue);
      expect(reply.result, isNull);

      final missing = await controller.handleRequest(
        'a1',
        _request('users.get'),
      );
      expect(missing.result, isNull);
    });

    test('storage round-trips values per instance', () async {
      seed();

      final set = await controller.handleRequest(
        'a1',
        _request('storage.set', params: {'key': 'k', 'value': {'a': 1}}),
      );
      expect(set.ok, isTrue);

      final get = await controller.handleRequest(
        'a1',
        _request('storage.get', params: {'key': 'k'}),
      );
      expect(get.result, {'a': 1});

      final missing = await controller.handleRequest(
        'a1',
        _request('storage.get', params: {'key': 'other'}),
      );
      expect(missing.result, isNull);

      final deleted = await controller.handleRequest(
        'a1',
        _request('storage.delete', params: {'key': 'k'}),
      );
      expect(deleted.ok, isTrue);

      final after = await controller.handleRequest(
        'a1',
        _request('storage.get', params: {'key': 'k'}),
      );
      expect(after.result, isNull);
    });

    test('storage.set refuses a missing key', () async {
      seed();

      final reply = await controller.handleRequest(
        'a1',
        _request('storage.set', params: {'value': 1}),
      );

      expect(reply.code, 'E_INTERNAL');
    });

    test('storage.set refuses a key over the ceiling', () async {
      seed();

      final reply = await controller.handleRequest(
        'a1',
        _request(
          'storage.set',
          params: {'key': 'k' * (32 * 1024 + 1), 'value': 1},
        ),
      );

      expect(reply.code, 'E_TOO_LARGE');
      expect(reply.message, 'Key too big');
    });

    test('storage.set refuses to exceed the total budget', () async {
      seed();
      final big = 'x' * (200 * 1024);

      final first = await controller.handleRequest(
        'a1',
        _request('storage.set', params: {'key': 'k1', 'value': big}),
      );
      expect(first.ok, isTrue);

      final second = await controller.handleRequest(
        'a1',
        _request('storage.set', params: {'key': 'k2', 'value': big}),
      );

      expect(second.code, 'E_TOO_LARGE');
      expect(second.message, 'Storage full');
    });
  });

  group('files', () {
    test('upload validates instance, channel, room and metadata', () async {
      seed();

      expect(
        (await controller.handleRequest(
          'missing',
          _request('file.upload'),
        )).code,
        'E_FORBIDDEN',
      );

      seed(instances: [_instance(bundle: _bundle(channels: ['state']))]);
      expect(
        (await controller.handleRequest(
          'a1',
          _request('file.upload'),
        )).code,
        'E_CAPABILITY',
      );

      seed(readOnly: true);
      expect(
        (await controller.handleRequest(
          'a1',
          _request('file.upload'),
        )).code,
        'E_FORBIDDEN',
      );

      seed();
      expect(
        (await controller.handleRequest(
          'a1',
          _request('file.upload', params: {'name': 'a'}),
        )).code,
        'E_INTERNAL',
      );

      expect(
        (await controller.handleRequest(
          'a1',
          _request(
            'file.upload',
            params: {'name': 'a', 'mimeType': 'image/png', 'size': 0},
          ),
        )).code,
        'E_TOO_LARGE',
      );

      expect(
        (await controller.handleRequest(
          'a1',
          _request(
            'file.upload',
            params: {
              'name': 'a',
              'mimeType': 'image/png',
              'size': 51 * 1024 * 1024,
            },
          ),
        )).code,
        'E_TOO_LARGE',
      );
    });

    test('confirm, download and remove validate the uuid', () async {
      seed();

      for (final method in ['file.confirm', 'file.download', 'file.remove']) {
        final missingUuid = await controller.handleRequest(
          'a1',
          _request(method),
        );
        expect(missingUuid.code, 'E_INTERNAL', reason: method);

        final unknown = await controller.handleRequest(
          'missing',
          _request(method, params: {'fileUUID': 'f1'}),
        );
        expect(unknown.code, 'E_FORBIDDEN', reason: method);
      }

      seed(readOnly: true);
      expect(
        (await controller.handleRequest(
          'a1',
          _request('file.remove', params: {'fileUUID': 'f1'}),
        )).code,
        'E_FORBIDDEN',
      );
    });
  });

  group('ui commands', () {
    test('maps every ui method to a command', () async {
      seed();
      final commands = <ActivityCommand>[];
      final sub = controller.commands.listen(commands.add);
      addTearDown(sub.cancel);

      for (final method in [
        'ui.fullscreen',
        'ui.restore',
        'ui.close',
        'ui.pin',
        'ui.unpin',
        'ui.menu',
      ]) {
        final reply = await controller.handleRequest(
          'a1',
          _request(
            method,
            params: {
              'anchor': {'x': 10, 'y': 20, 'height': 30},
            },
          ),
        );
        expect(reply.ok, isTrue, reason: method);
      }
      await Future<void>.delayed(Duration.zero);

      expect(commands.map((c) => c.kind), [
        ActivityCommandKind.fullscreen,
        ActivityCommandKind.restore,
        ActivityCommandKind.close,
        ActivityCommandKind.pin,
        ActivityCommandKind.unpin,
        ActivityCommandKind.menu,
      ]);
      expect(commands.last.anchor, const Offset(10, 54));
    });

    test('ui.menu without a valid anchor has none', () async {
      seed();
      ActivityCommand? command;
      final sub = controller.commands.listen((c) => command = c);
      addTearDown(sub.cancel);

      await controller.handleRequest(
        'a1',
        _request('ui.menu', params: {'anchor': 'nope'}),
      );
      await Future<void>.delayed(Duration.zero);

      expect(command!.anchor, isNull);
    });
  });

  group('misc', () {
    test('log is accepted and unknown methods are refused', () async {
      seed();

      expect(
        (await controller.handleRequest(
          'a1',
          _request('log', params: {'args': ['x']}),
        )).ok,
        isTrue,
      );

      final unknown = await controller.handleRequest(
        'a1',
        _request('nope'),
      );

      expect(unknown.ok, isFalse);
      expect(unknown.code, 'E_INTERNAL');
      expect(unknown.message, contains('Unknown method'));
    });
  });
}
