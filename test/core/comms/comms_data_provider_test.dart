import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_data_provider.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/stores/active_chat_store.dart';

import '../../helpers/fake_gateway.dart';

class _Comms extends CommsNotifier {
  @override
  CommsState build() => const CommsState();
}

ProviderContainer _container() => ProviderContainer(
  overrides: [
    commsProvider.overrideWith(() => _Comms()),
  ],
);

void main() {
  tearDown(() => setApiGatewayForTesting(null));

  test('the share tile rule follows muting and hiding', () {
    expect(
      sharePublicationHasTile(videoHidden: false, muted: false),
      isTrue,
    );
    expect(sharePublicationHasTile(videoHidden: true, muted: true), isTrue);
    expect(sharePublicationHasTile(videoHidden: false, muted: true), isFalse);
  });

  test('a remote room is polled and turned into tiles', () async {
    setApiGatewayForTesting(
      FakeGateway.always({
        'success': true,
        'room': {'name': 'chat-1_0'},
        'participants': [
          {'identity': 'u1_session1', 'tracks': []},
          {
            'identity': 'u2_session1',
            'tracks': [
              {'sid': 'share-1', 'source': 'SCREEN_SHARE'},
            ],
          },
        ],
        'activities': [],
      }),
    );
    final container = _container();
    addTearDown(container.dispose);

    final sub = container.listen(
      commsDataProvider((chatUUID: 'chat-1', sub: 0)),
      (_, _) {},
      fireImmediately: true,
    );
    addTearDown(sub.close);

    expect(sub.read().isLoading, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final data = sub.read();
    expect(data.isConnectedToThisRoom, isFalse);
    expect(data.isLoading, isFalse);
    expect(data.tiles.any((t) => t.userUUID == 'u1'), isTrue);
    expect(
      data.tiles.any((t) => t.trackSid == 'share-1' && t.isScreenShare),
      isTrue,
    );
  });

  test('a failed poll keeps the previous empty state', () async {
    setApiGatewayForTesting(FakeGateway.failure());
    final container = _container();
    addTearDown(container.dispose);

    final sub = container.listen(
      commsDataProvider((chatUUID: 'chat-2', sub: 0)),
      (_, _) {},
      fireImmediately: true,
    );
    addTearDown(sub.close);
    await Future<void>.delayed(Duration.zero);

    expect(sub.read().tiles, isEmpty);
  });

  test('the connected provider follows the active chat', () {
    final container = _container();
    addTearDown(container.dispose);

    expect(container.read(activeCommsRoomConnectedProvider), isFalse);

    container.read(activeChatProvider.notifier).setSelectedChatUUID(
      'chat-1',
      subOverride: 0,
    );

    expect(container.read(activeCommsRoomConnectedProvider), isFalse);
    expect(
      container.read(
        commsRoomConnectedProvider((chatUUID: 'chat-1', sub: 0)),
      ),
      isFalse,
    );
  });
}
