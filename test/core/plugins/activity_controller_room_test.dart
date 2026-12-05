import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/plugins/activity_controller.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/services/realtime_service.dart';

import '../../helpers/fake_gateway.dart';
import '../../helpers/fake_http.dart';

/// The call is not a real connection here: the test drives its state, which
/// is the input the controller follows.
class _SeedComms extends CommsNotifier {
  @override
  CommsState build() => const CommsState();

  void emit(CommsState value) => state = value;
}

Map<String, dynamic> _activity() => {
  'instanceId': 'i1',
  'slug': 'clock',
  'version': '0.2.0',
  'startedBy': 'me',
  'startedAt': 0,
  'seq': 0,
  'truncated': false,
  'bundle': {
    'downloadUrl': '',
    'entryUrl': '',
    'sha256': '',
    'sizeBytes': 0,
    'capabilities': const <String>[],
    'manifestUrl': '',
    'channels': const <String>[],
  },
  'events': const <Object>[],
};

void main() {
  late ProviderContainer container;
  late _SeedComms comms;
  late FakeGateway gateway;

  /// Lets the unawaited join of the listener reach its snapshot.
  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  setUp(() {
    gateway = FakeGateway(
      FakeHttp.replying(
        (_) => envelope(
          data: {
            'serverNow': 1796501502217,
            'activities': [_activity()],
          },
        ),
      ),
    );
    setApiGatewayForTesting(gateway);

    container = ProviderContainer(
      overrides: [
        commsProvider.overrideWith(_SeedComms.new),
        socketServiceProvider.overrideWith(
          (_) => throw StateError('no realtime connection'),
        ),
      ],
    );

    comms = container.read(commsProvider.notifier) as _SeedComms;

    // Register the listener of the controller before the call changes.
    container.read(activityControllerProvider);
  });

  tearDown(() async {
    await container.read(activityControllerProvider.notifier).leave();
    container.dispose();
    setApiGatewayForTesting(null);
  });

  test('joins the room the call joined without the page asking', () async {
    comms.emit(
      const CommsState(
        connected: true,
        currentChatUUID: 'room-1',
        currentSub: 2,
      ),
    );
    await settle();

    final state = container.read(activityControllerProvider);

    expect(state.chatUUID, 'room-1');
    expect(state.subID, 2);
    expect(state.instances.map((instance) => instance.slug), ['clock']);
  });

  test('shows the activities again after the call is rejoined', () async {
    comms.emit(
      const CommsState(
        connected: true,
        currentChatUUID: 'room-1',
        currentSub: 2,
      ),
    );
    await settle();

    // The leave button disconnects the call, which drops the activities of
    // the room even though the page stays on screen.
    comms.emit(const CommsState());
    await settle();

    expect(container.read(activityControllerProvider).chatUUID, isNull);

    // Joining the same room again, before its empty timeout, has to bring the
    // activities back: the server kept them, and starting the plugin from an
    // empty client is refused with `E_INTERNAL`.
    comms.emit(
      const CommsState(
        connected: true,
        currentChatUUID: 'room-1',
        currentSub: 2,
      ),
    );
    await settle();

    final state = container.read(activityControllerProvider);

    expect(state.chatUUID, 'room-1');
    expect(state.instances.map((instance) => instance.slug), ['clock']);
    expect(
      gateway.requests.where((request) => request.path == '/comms/activities'),
      hasLength(2),
    );
  });

  test('keeps the activities while the call is reconnecting', () async {
    comms.emit(
      const CommsState(
        connected: true,
        currentChatUUID: 'room-1',
        currentSub: 2,
      ),
    );
    await settle();

    // A call that is still connecting to the same room is not a reason to
    // empty the grid: the page joined its activities before the call did.
    comms.emit(
      const CommsState(
        connecting: true,
        currentChatUUID: 'room-1',
        currentSub: 2,
      ),
    );
    await settle();

    final state = container.read(activityControllerProvider);

    expect(state.chatUUID, 'room-1');
    expect(state.instances.map((instance) => instance.slug), ['clock']);
  });
}
