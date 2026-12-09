import 'package:centrifuge/centrifuge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/realtime/connection.dart';

import '../../../helpers/fake_centrifuge_client.dart';

void main() {
  test('builds a disconnected client for the token', () async {
    final client = connectRealtime(accessToken: 'token-1');
    addTearDown(client.close);

    expect(client.state, State.disconnected);
  });

  group('bindClientEvents', () {
    test('routes every event to its handler while current', () async {
      final client = FakeCentrifugeClient();
      addTearDown(client.close);
      var connected = 0;
      DisconnectedEvent? disconnected;
      Object? error;
      final subscriptions = bindClientEvents(
        client,
        isCurrent: () => true,
        onConnected: () => connected++,
        onDisconnected: (event) => disconnected = event,
        onPublication: (_, _) {},
        onError: (event) => error = event,
      );
      addTearDown(() {
        for (final subscription in subscriptions) {
          subscription.cancel();
        }
      });

      client.connectedController.add(ConnectedEvent('client', '1.0', const []));
      client.disconnectedController.add(DisconnectedEvent(3000, 'bye'));
      client.errorController.add(ErrorEvent(Exception('boom')));
      client.subscribedController.add(
        ServerSubscribedEvent(
          'chat:1',
          false,
          false,
          const <int>[],
          null,
          false,
          false,
        ),
      );
      client.unsubscribedController.add(ServerUnsubscribedEvent('chat:1'));
      await Future<void>.delayed(Duration.zero);

      expect(connected, 1);
      expect(disconnected?.code, 3000);
      expect(disconnected?.reason, 'bye');
      expect(error, isA<Exception>());
    });

    test('drops the events of a client that is no longer current', () async {
      final client = FakeCentrifugeClient();
      addTearDown(client.close);
      var connected = 0;
      var errors = 0;
      final subscriptions = bindClientEvents(
        client,
        isCurrent: () => false,
        onConnected: () => connected++,
        onDisconnected: (_) {},
        onPublication: (_, _) {},
        onError: (_) => errors++,
      );
      addTearDown(() {
        for (final subscription in subscriptions) {
          subscription.cancel();
        }
      });

      client.connectedController.add(ConnectedEvent('client', '1.0', const []));
      client.errorController.add(ErrorEvent(Exception('ignored')));
      await Future<void>.delayed(Duration.zero);

      expect(connected, 0);
      expect(errors, 0);
    });
  });
}
