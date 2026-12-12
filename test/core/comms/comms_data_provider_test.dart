import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_data_provider.dart';
import 'package:novyse/core/comms/comms_models.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/plugins/activity_controller.dart';
import 'package:novyse/core/services/api_gateway.dart';

import '../../helpers/fake_gateway.dart';
import '../../helpers/fake_http.dart';

class _Comms extends CommsNotifier {
  _Comms(this.seed);

  final CommsState seed;

  @override
  CommsState build() => seed;
}

class _Activities extends ActivityController {
  @override
  ActivitiesState build() => const ActivitiesState();
}

const _room = (chatUUID: 'chat-1', sub: 0);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer? container;

  tearDown(() {
    setApiGatewayForTesting(null);
    container?.dispose();
    container = null;
  });

  void seed({CommsState state = const CommsState()}) {
    container?.dispose();
    container = ProviderContainer(
      overrides: [
        commsProvider.overrideWith(() => _Comms(state)),
        activityControllerProvider.overrideWith(_Activities.new),
      ],
    );
  }

  test('a share keeps its tile unless it is muted and shown', () {
    expect(sharePublicationHasTile(videoHidden: false, muted: false), isTrue);
    expect(sharePublicationHasTile(videoHidden: true, muted: true), isTrue);
    expect(sharePublicationHasTile(videoHidden: false, muted: true), isFalse);
  });

  test('room view data copies and compares by value', () {
    const empty = CommsRoomViewData();
    final full = empty.copyWith(
      isConnectedToThisRoom: true,
      isLoading: true,
      tiles: const [
        CommsTileItem(id: 'u1', userUUID: 'u1', isScreenShare: false),
      ],
    );

    expect(full.isConnectedToThisRoom, isTrue);
    expect(full.isLoading, isTrue);
    expect(full.tiles, hasLength(1));
    expect(full.copyWith(), full);
    expect(full.hashCode, full.copyWith().hashCode);
    expect(full == empty, isFalse);
  });

  test('a watched room polls the REST endpoint and builds its tiles', () async {
    seed();
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.always(<String, Object?>{
          'room': <String, Object?>{'name': 'Room'},
          'participants': <Object?>['u1', 'u2'],
          'activities': <Object?>[],
        }),
      ),
    );

    // Listen so the autoDispose provider outlives the read.
    final sub = container!.listen(
      commsDataProvider(_room),
      (_, _) {},
      fireImmediately: true,
    );
    expect(container!.read(commsDataProvider(_room)).isConnectedToThisRoom, isFalse);

    // The first fetch is fired without awaiting; let it land.
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final data = container!.read(commsDataProvider(_room));
    expect(data.isLoading, isFalse);
    expect(data.tiles.map((t) => t.userUUID), ['u1', 'u2']);
    expect(data.tiles.every((t) => !t.isScreenShare), isTrue);
    sub.close();
  });

  test('a failing poll keeps the empty loading state', () async {
    seed();
    setApiGatewayForTesting(FakeGateway.failure());

    final sub = container!.listen(
      commsDataProvider(_room),
      (_, _) {},
      fireImmediately: true,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final data = container!.read(commsDataProvider(_room));
    expect(data.tiles, isEmpty);
    expect(data.isLoading, isTrue);
    sub.close();
  });

  test('a poll that throws does not escape', () async {
    seed();
    setApiGatewayForTesting(FakeGateway.offline());

    final sub = container!.listen(
      commsDataProvider(_room),
      (_, _) {},
      fireImmediately: true,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(container!.read(commsDataProvider(_room)).tiles, isEmpty);
    sub.close();
  });

  test('the connected flag is per room', () {
    seed(
      state: const CommsState(
        connected: true,
        currentChatUUID: 'chat-1',
        currentSub: 0,
      ),
    );

    expect(container!.read(commsRoomConnectedProvider(_room)), isTrue);
    expect(
      container!.read(
        commsRoomConnectedProvider((chatUUID: 'chat-2', sub: 0)),
      ),
      isFalse,
    );
  });

  test('with no active chat the connected provider follows the room', () {
    seed(state: const CommsState(connected: true, currentChatUUID: 'chat-1'));

    expect(container!.read(activeCommsRoomConnectedProvider), isTrue);

    seed();
    expect(container!.read(activeCommsRoomConnectedProvider), isFalse);
  });
}
