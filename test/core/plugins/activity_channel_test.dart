import 'dart:convert';

import 'package:centrifuge/centrifuge.dart' as centrifuge;
// ignore: depend_on_referenced_packages
import 'package:fixnum/fixnum.dart' as fixnum;
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/activity_channel.dart';

import '../../helpers/fake_centrifuge_client.dart';

/// The room activity channel: the only path from a gateway publication to the
/// controller. A fake client/subscription delivers the events a live room would
/// without opening a websocket.
void main() {
  late FakeCentrifugeClient client;
  late List<({String event, Map<String, dynamic> payload})> events;
  late int resyncs;

  ActivityChannel channel() => ActivityChannel(
    chatUUID: 'chat-1',
    subID: 2,
    client: () => client,
    onEvent: (event, payload) => events.add((event: event, payload: payload)),
    onResynced: () async => resyncs++,
  );

  setUp(() {
    client = FakeCentrifugeClient();
    events = [];
    resyncs = 0;
  });

  test('names the channel after the chat and the subscription', () {
    expect(channel().name, 'chat:chat-1:2');
  });

  test('does nothing while the connection is down', () async {
    final subject = ActivityChannel(
      chatUUID: 'chat-1',
      subID: 2,
      client: () => null,
      onEvent: (_, _) => events.add((event: '', payload: const {})),
      onResynced: () async => resyncs++,
    );

    await subject.subscribe();
    await subject.dispose();

    expect(client.subscriptionMap, isEmpty);
    expect(resyncs, 0);
    expect(events, isEmpty);
  });

  test('subscribes once and forwards activity events', () async {
    final subject = channel();
    await subject.subscribe();

    final subscription = client.subscriptionMap[subject.name]!;
    expect(subscription.subscribeCalls, 1);
    expect(subscription.state, centrifuge.SubscriptionState.subscribed);

    subscription.publicationController.add(
      publication({
        'event': 'activity:state',
        'payload': {'seq': 1},
      }),
    );
    await pumpEventQueue();

    expect(events, hasLength(1));
    expect(events.single.event, 'activity:state');
    expect(events.single.payload, {'seq': 1});
  });

  test('turns a payload that is not a map into an empty one', () async {
    final subject = channel();
    await subject.subscribe();
    client.subscriptionMap[subject.name]!.publicationController
      ..add(publication({'event': 'activity:action', 'payload': 'boom'}))
      ..add(publication({'event': 'activity:action'}));
    await pumpEventQueue();

    expect(events.map((event) => event.payload), [<String, dynamic>{}, {}]);
  });

  test('drops malformed and unrelated publications', () async {
    final subject = channel();
    await subject.subscribe();
    client.subscriptionMap[subject.name]!.publicationController
      ..add(publicationRaw('not json'))
      ..add(publication({'event': 'chat:message'}))
      ..add(
        publication({
          'payload': {'seq': 1},
        }),
      );
    await pumpEventQueue();

    expect(events, isEmpty);
  });

  test('resyncs when already subscribed and asked to', () async {
    final subject = channel();
    await subject.subscribe();
    await subject.subscribe();
    expect(resyncs, 0);

    await subject.subscribe(resync: true);
    expect(resyncs, 1);
    expect(client.subscriptionMap[subject.name]!.subscribeCalls, 1);
  });

  test('a failed subscribe unbinds without surfacing the error', () async {
    final subject = channel();
    final created = FakeSubscription(subject.name)
      ..subscribeError = StateError('offline');
    client.subscriptionMap[subject.name] = created;

    await subject.subscribe();

    expect(events, isEmpty);
    expect(resyncs, 0);
    await subject.dispose();
  });

  test('resyncs after a reconnection', () async {
    final subject = channel();
    await subject.subscribe();
    final first = client.subscriptionMap[subject.name]!;

    // A new client means the old subscription is gone: the channel must bind
    // the new one and take a fresh snapshot.
    client = FakeCentrifugeClient();
    await subject.subscribe();

    expect(first.unsubscribeCalls, 1);
    expect(client.subscriptionMap[subject.name]!.subscribeCalls, 1);
    expect(resyncs, 1);
  });

  test(
    'falls back to removing the subscription when unsubscribe fails',
    () async {
      final subject = channel();
      await subject.subscribe();
      final subscription = client.subscriptionMap[subject.name]!
        ..unsubscribeError = StateError('gone');

      await subject.dispose();

      expect(subscription.unsubscribeCalls, 1);
      expect(client.removeSubscriptionCalls, 1);
    },
  );

  test('dispose stops forwarding publications', () async {
    final subject = channel();
    await subject.subscribe();
    final subscription = client.subscriptionMap[subject.name]!;

    await subject.dispose();
    subscription.publicationController.add(
      publication({
        'event': 'activity:state',
        'payload': {'seq': 1},
      }),
    );
    await pumpEventQueue();

    expect(subscription.unsubscribeCalls, 1);
    expect(events, isEmpty);
  });
}

centrifuge.PublicationEvent publication(Map<String, Object?> envelope) =>
    publicationRaw(jsonEncode(envelope));

centrifuge.PublicationEvent publicationRaw(String body) =>
    centrifuge.PublicationEvent(
      utf8.encode(body),
      fixnum.Int64.ZERO,
      null,
      const {},
    );
