import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/realtime/event_sender.dart';

void main() {
  tearDown(eventSender.reset);

  test('activity before initialize is a no-op', () {
    eventSender.reset();

    eventSender.activity('chat-1', 'typing');

    // Nothing to assert beyond not throwing: the sender has no publisher yet.
    expect(eventSender, isNotNull);
  });

  test('activity publishes the payload on the chat channel', () async {
    final calls = <({String chatUUID, Map<String, dynamic> data})>[];
    eventSender.initialize((chatUUID, data) async {
      calls.add((chatUUID: chatUUID, data: data));
    });

    eventSender.activity('chat-7', 'typing');
    await Future<void>.delayed(Duration.zero);

    expect(calls, hasLength(1));
    expect(calls.single.chatUUID, 'chat-7');
    expect(calls.single.data, {'chatUUID': 'chat-7', 'action': 'typing'});
  });

  test('a failed publication does not surface', () async {
    eventSender.initialize((chatUUID, data) async {
      throw StateError('not subscribed');
    });

    eventSender.activity('chat-1', 'typing');
    await Future<void>.delayed(Duration.zero);
  });

  test('reset drops the publisher', () async {
    var calls = 0;
    eventSender.initialize((chatUUID, data) async => calls++);

    eventSender.reset();
    eventSender.activity('chat-1', 'typing');
    await Future<void>.delayed(Duration.zero);

    expect(calls, 0);
  });
}
