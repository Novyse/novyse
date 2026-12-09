import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/activity_controller.dart';
import 'package:novyse/core/plugins/models/activity_instance.dart';
import 'package:novyse/core/plugins/models/plugin_entry.dart';
import 'package:novyse/core/plugins/plugin_exception.dart';

/// Lifecycle and guards of the controller: everything that answers before a
/// live channel or a gateway call is involved.
class _SeedController extends ActivityController {
  void seed(ActivitiesState value) => state = value;
}

PluginBundle _bundle() => const PluginBundle(
  downloadUrl: '',
  entryUrl: '',
  sha256: '',
  sizeBytes: 0,
  capabilities: ['stream'],
  manifestUrl: '',
  channels: ['state', 'action', 'stream'],
);

ActivityInstance _instance(String id, {String slug = 'chess'}) =>
    ActivityInstance(
      instanceId: id,
      slug: slug,
      version: '1.0.0',
      startedBy: 'me',
      startedAt: 1000,
      seq: 1,
      truncated: false,
      bundle: _bundle(),
      events: const [],
    );

void main() {
  late ProviderContainer container;
  late _SeedController controller;

  setUp(() {
    container = ProviderContainer(
      overrides: [activityControllerProvider.overrideWith(_SeedController.new)],
    );
    controller =
        container.read(activityControllerProvider.notifier) as _SeedController;
  });

  tearDown(() => container.dispose());

  ActivitiesState read() => container.read(activityControllerProvider);

  void seed({
    List<ActivityInstance> instances = const [],
    Map<String, String> nativePlayers = const {},
  }) {
    controller.seed(
      ActivitiesState(
        chatUUID: 'room-1',
        subID: 2,
        instances: instances,
        nativePlayers: nativePlayers,
      ),
    );
  }

  test('outside a room every write is refused', () async {
    expect(await controller.start('chess'), isNull);
    await controller.stop('a1');

    expect(
      () => controller.sendState('a1', 'STATE', const {}),
      throwsA(
        isA<PluginApiException>().having(
          (error) => error.code,
          'code',
          'E_NOT_IN_ROOM',
        ),
      ),
    );
    expect(
      () => controller.sendAction('a1', 'ACTION', const {}),
      throwsA(
        isA<PluginApiException>().having(
          (error) => error.code,
          'code',
          'E_NOT_IN_ROOM',
        ),
      ),
    );
    expect(
      () => controller.sendStream('a1', Uint8List(1)),
      throwsA(
        isA<PluginApiException>().having(
          (error) => error.code,
          'code',
          'E_NOT_IN_ROOM',
        ),
      ),
    );
  });

  test('starting a plugin already running returns the same activity', () async {
    final running = _instance('a1');
    seed(instances: [running]);

    expect(await controller.start('chess'), same(running));
    expect(read().error, isNull);
  });

  test('the fourth activity is refused locally', () async {
    seed(
      instances: [
        _instance('a1', slug: 'one'),
        _instance('a2', slug: 'two'),
        _instance('a3', slug: 'three'),
      ],
    );

    expect(await controller.start('four'), isNull);
    expect(read().error, 'E_LIMIT');
  });

  test('a state larger than the protocol limit is refused', () async {
    seed(instances: [_instance('a1')]);

    expect(
      () => controller.sendState(
        'a1',
        'STATE',
        'x' * (ActivityController.maxStateBytes + 1),
      ),
      throwsA(
        isA<PluginApiException>().having(
          (error) => error.code,
          'code',
          'E_TOO_LARGE',
        ),
      ),
    );
  });

  test('closing a native player drops only that instance', () {
    seed(nativePlayers: const {'a1': 'file:///one.mp4', 'a2': 'two.mp4'});

    controller.closeNativePlayer('a1');
    expect(read().nativePlayers, {'a2': 'two.mp4'});

    controller.closeNativePlayer('missing');
    expect(read().nativePlayers, {'a2': 'two.mp4'});
  });

  test('leaving clears the room and is safe to repeat', () async {
    seed(instances: [_instance('a1')], nativePlayers: const {'a1': 'one.mp4'});

    await controller.leave();
    expect(read().chatUUID, isNull);
    expect(read().instances, isEmpty);
    expect(read().nativePlayers, isEmpty);

    await controller.leave();
    expect(read().chatUUID, isNull);
  });
}
