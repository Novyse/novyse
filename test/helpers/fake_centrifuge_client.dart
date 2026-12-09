import 'dart:async';

import 'package:centrifuge/centrifuge.dart' as centrifuge;

/// A [centrifuge.Client] with no transport.
///
/// The real client opens a websocket on `connect()`; this one only exposes the
/// event streams so a test can deliver exactly the events a server would, and
/// records the publications handed to `publish`.
class FakeCentrifugeClient implements centrifuge.Client {
  final connectedController =
      StreamController<centrifuge.ConnectedEvent>.broadcast();
  final disconnectedController =
      StreamController<centrifuge.DisconnectedEvent>.broadcast();
  final connectingController =
      StreamController<centrifuge.ConnectingEvent>.broadcast();
  final errorController = StreamController<centrifuge.ErrorEvent>.broadcast();
  final messageController =
      StreamController<centrifuge.MessageEvent>.broadcast();
  final subscribedController =
      StreamController<centrifuge.ServerSubscribedEvent>.broadcast();
  final subscribingController =
      StreamController<centrifuge.ServerSubscribingEvent>.broadcast();
  final unsubscribedController =
      StreamController<centrifuge.ServerUnsubscribedEvent>.broadcast();
  final publicationController =
      StreamController<centrifuge.ServerPublicationEvent>.broadcast();
  final joinController =
      StreamController<centrifuge.ServerJoinEvent>.broadcast();
  final leaveController =
      StreamController<centrifuge.ServerLeaveEvent>.broadcast();

  /// Channels and payloads passed to [publish], in order.
  final List<({String channel, List<int> data})> publishCalls = [];

  /// When set, [publish] throws it instead of succeeding.
  Object? publishError;

  /// Subscriptions created through this client, per channel.
  final Map<String, FakeSubscription> subscriptionMap = {};

  /// How many times a subscription was removed through the client.
  int removeSubscriptionCalls = 0;

  @override
  centrifuge.State state = centrifuge.State.disconnected;

  @override
  Stream<centrifuge.ConnectedEvent> get connected => connectedController.stream;

  @override
  Stream<centrifuge.DisconnectedEvent> get disconnected =>
      disconnectedController.stream;

  @override
  Stream<centrifuge.ConnectingEvent> get connecting =>
      connectingController.stream;

  @override
  Stream<centrifuge.ErrorEvent> get error => errorController.stream;

  @override
  Stream<centrifuge.MessageEvent> get message => messageController.stream;

  @override
  Stream<centrifuge.ServerSubscribedEvent> get subscribed =>
      subscribedController.stream;

  @override
  Stream<centrifuge.ServerSubscribingEvent> get subscribing =>
      subscribingController.stream;

  @override
  Stream<centrifuge.ServerUnsubscribedEvent> get unsubscribed =>
      unsubscribedController.stream;

  @override
  Stream<centrifuge.ServerPublicationEvent> get publication =>
      publicationController.stream;

  @override
  Stream<centrifuge.ServerJoinEvent> get join => joinController.stream;

  @override
  Stream<centrifuge.ServerLeaveEvent> get leave => leaveController.stream;

  @override
  Future<centrifuge.PublishResult> publish(
    String channel,
    List<int> data,
  ) async {
    publishCalls.add((channel: channel, data: data));
    final error = publishError;
    if (error != null) throw error;
    return centrifuge.PublishResult();
  }

  @override
  Future<void> connect() async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> close() async {
    await connectedController.close();
    await disconnectedController.close();
    await connectingController.close();
    await errorController.close();
    await messageController.close();
    await subscribedController.close();
    await subscribingController.close();
    await unsubscribedController.close();
    await publicationController.close();
    await joinController.close();
    await leaveController.close();
  }

  @override
  void setToken(String token) {}

  @override
  void setHeaders(Map<String, String> headers) {}

  @override
  Future<void> ready() async {}

  @override
  Future<void> send(List<int> data) async {}

  @override
  Future<centrifuge.RPCResult> rpc(String method, List<int> data) async =>
      throw UnimplementedError();

  @override
  Future<centrifuge.HistoryResult> history(
    String channel, {
    int limit = 0,
    centrifuge.StreamPosition? since,
    bool reverse = false,
  }) async => throw UnimplementedError();

  @override
  Future<centrifuge.PresenceResult> presence(String channel) async =>
      throw UnimplementedError();

  @override
  Future<centrifuge.PresenceStatsResult> presenceStats(String channel) async =>
      throw UnimplementedError();

  @override
  centrifuge.Subscription? getSubscription(String channel) =>
      subscriptionMap[channel];

  @override
  centrifuge.Subscription newSubscription(
    String channel, [
    centrifuge.SubscriptionConfig? config,
  ]) => subscriptionMap.putIfAbsent(channel, () => FakeSubscription(channel));

  @override
  Future<void> removeSubscription(centrifuge.Subscription subscription) async {
    removeSubscriptionCalls++;
  }

  @override
  Map<String, centrifuge.Subscription> subscriptions() => subscriptionMap;
}

/// A [centrifuge.Subscription] with no transport: the test drives its streams.
class FakeSubscription implements centrifuge.Subscription {
  FakeSubscription(this.channel);

  @override
  final String channel;

  final subscribingController =
      StreamController<centrifuge.SubscribingEvent>.broadcast();
  final subscribedController =
      StreamController<centrifuge.SubscribedEvent>.broadcast();
  final unsubscribedController =
      StreamController<centrifuge.UnsubscribedEvent>.broadcast();
  final errorController =
      StreamController<centrifuge.SubscriptionErrorEvent>.broadcast();
  final publicationController =
      StreamController<centrifuge.PublicationEvent>.broadcast();
  final joinController = StreamController<centrifuge.JoinEvent>.broadcast();
  final leaveController = StreamController<centrifuge.LeaveEvent>.broadcast();

  int subscribeCalls = 0;
  int unsubscribeCalls = 0;

  /// When set, [subscribe] throws it.
  Object? subscribeError;

  /// When set, [unsubscribe] throws it.
  Object? unsubscribeError;

  @override
  centrifuge.SubscriptionState state =
      centrifuge.SubscriptionState.unsubscribed;

  @override
  Stream<centrifuge.SubscribingEvent> get subscribing =>
      subscribingController.stream;

  @override
  Stream<centrifuge.SubscribedEvent> get subscribed =>
      subscribedController.stream;

  @override
  Stream<centrifuge.UnsubscribedEvent> get unsubscribed =>
      unsubscribedController.stream;

  @override
  Stream<centrifuge.SubscriptionErrorEvent> get error => errorController.stream;

  @override
  Stream<centrifuge.PublicationEvent> get publication =>
      publicationController.stream;

  @override
  Stream<centrifuge.JoinEvent> get join => joinController.stream;

  @override
  Stream<centrifuge.LeaveEvent> get leave => leaveController.stream;

  @override
  Future<void> subscribe() async {
    subscribeCalls++;
    final failure = subscribeError;
    if (failure != null) throw failure;
    state = centrifuge.SubscriptionState.subscribed;
  }

  @override
  Future<void> unsubscribe() async {
    unsubscribeCalls++;
    final failure = unsubscribeError;
    if (failure != null) throw failure;
    state = centrifuge.SubscriptionState.unsubscribed;
  }

  @override
  void setTagsFilter(centrifuge.FilterNode? tagsFilter) {}

  @override
  Future<centrifuge.PublishResult> publish(List<int> data) async =>
      centrifuge.PublishResult();

  @override
  Future<centrifuge.PresenceResult> presence() async =>
      throw UnimplementedError();

  @override
  Future<centrifuge.PresenceStatsResult> presenceStats() async =>
      throw UnimplementedError();

  @override
  Future<centrifuge.HistoryResult> history({
    int limit = 0,
    centrifuge.StreamPosition? since,
    bool reverse = false,
  }) async => throw UnimplementedError();

  @override
  Future<void> ready() async {}
}
