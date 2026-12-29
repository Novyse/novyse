import 'package:centrifuge/centrifuge.dart' as centrifuge;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/services/realtime/connection_events.dart';
import 'package:novyse/core/services/realtime/reconnect.dart';
import 'package:novyse/core/stores/app/network_store.dart';
import 'package:novyse/core/stores/status/status_message_type.dart';
import 'package:novyse/core/stores/status/status_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';

/// Network state without the connectivity plugin: the reactions only read it.
class _FixedNetwork extends NetworkNotifier {
  _FixedNetwork(this.connected);

  final bool connected;

  @override
  NetworkState build() => NetworkState(isConnected: connected);
}

/// User store without the event subscriptions: only the local identity is
/// read by the connection reactions.
class _FixedUsers extends UserNotifier {
  @override
  UserStoreState build() => const UserStoreState(localUserUUID: 'me');
}

final _eventsProvider = Provider<ConnectionEvents>((ref) {
  return ConnectionEvents(
    ref: ref,
    reconnects: _scheduler,
    publisher: (chatUUID, data) async {},
    discardClient: () => _discards++,
  );
});

late ReconnectScheduler _scheduler;
late List<bool> _opens;
late int _discards;

void main() {
  late ProviderContainer container;
  late ConnectionEvents events;
  late List<InvalidSessionEvent> invalidSessions;

  void build({bool online = true}) {
    _opens = <bool>[];
    _discards = 0;
    _scheduler = ReconnectScheduler(
      onOpen: ({bool forceRefreshToken = false}) async {
        _opens.add(forceRefreshToken);
      },
      onSessionInvalid: () {},
    );

    container = ProviderContainer(
      overrides: [
        networkProvider.overrideWith(() => _FixedNetwork(online)),
        userStoreProvider.overrideWith(_FixedUsers.new),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(_scheduler.reset);

    events = container.read(_eventsProvider);
    invalidSessions = <InvalidSessionEvent>[];
    final sub = eventBus.on<InvalidSessionEvent>().listen(invalidSessions.add);
    addTearDown(sub.cancel);
  }

  group('connected', () {
    test('drops a pending reconnect and clears the socket status', () async {
      build();
      container
          .read(statusProvider.notifier)
          .setSocketStatus(isConnected: false);
      _scheduler.afterServerShutdown();

      events.connected();
      await Future<void>.delayed(const Duration(milliseconds: 700));

      expect(_opens, isEmpty);
      expect(
        container
            .read(statusProvider)
            .activeStatuses
            .containsKey('socket_status'),
        isFalse,
      );
    });

    test('is idempotent for the receiver and the sender', () {
      build();

      events.connected();
      events.connected();

      expect(container.read(statusProvider).activeStatuses, isEmpty);
    });
  });

  group('disconnected', () {
    testWidgets('an invalidated session routes back to sign in', (
      tester,
    ) async {
      build();
      container
          .read(statusProvider.notifier)
          .setSocketStatus(isConnected: false);
      _scheduler.afterServerShutdown();

      events.disconnected(centrifuge.DisconnectedEvent(3510, 'revoked'));
      await tester.pump();

      expect(invalidSessions, hasLength(1));
      expect(_discards, 0);
      expect(
        container.read(statusProvider).activeStatuses['socket_status'],
        isNotNull,
      );

      await tester.pump(const Duration(seconds: 1));
      expect(_opens, isEmpty);
    });

    testWidgets('an invalid token discards the client and opens again with a '
        'fresh token', (tester) async {
      build();

      events.disconnected(centrifuge.DisconnectedEvent(3500, 'bad token'));
      expect(_discards, 1);

      await tester.pump(const Duration(seconds: 1));
      expect(_opens, [true]);
    });

    testWidgets('a draining node reconnects on its own', (tester) async {
      build();

      events.disconnected(centrifuge.DisconnectedEvent(3501, 'shutdown'));

      await tester.pump(const Duration(milliseconds: 500));
      expect(_opens, [false]);
      expect(_discards, 0);
    });

    testWidgets('a temporary disconnect is left to the SDK', (tester) async {
      build();

      events.disconnected(centrifuge.DisconnectedEvent(3000, 'transport'));
      await tester.pump(const Duration(seconds: 30));

      expect(_opens, isEmpty);
      expect(_discards, 0);
      expect(invalidSessions, isEmpty);
      expect(
        container.read(statusProvider).activeStatuses['socket_status'],
        isNotNull,
      );
    });

    testWidgets('offline keeps the status the network set on its own', (
      tester,
    ) async {
      build(online: false);
      container
          .read(statusProvider.notifier)
          .showStatus(
            StatusItem(
              id: 'socket_status',
              source: StatusSource.socket,
              type: StatusMessageType.warning,
              content: const ['network owns this'],
            ),
          );

      events.disconnected(centrifuge.DisconnectedEvent(3000, 'transport'));
      await tester.pump();

      final status = container
          .read(statusProvider)
          .activeStatuses['socket_status'];
      expect(status?.content, ['network owns this']);
    });

    testWidgets('online replaces the socket status', (tester) async {
      build();
      container
          .read(statusProvider.notifier)
          .showStatus(
            StatusItem(
              id: 'socket_status',
              source: StatusSource.socket,
              type: StatusMessageType.warning,
              content: const ['stale'],
            ),
          );

      events.disconnected(centrifuge.DisconnectedEvent(3000, 'transport'));
      await tester.pump();

      final status = container
          .read(statusProvider)
          .activeStatuses['socket_status'];
      expect(status, isNotNull);
      expect(status?.content, isEmpty);
    });
  });
}
