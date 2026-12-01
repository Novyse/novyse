import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';

void main() {
  test('exposes a single bus through the factory and the provider', () {
    expect(EventBus(), same(EventBus.instance));

    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(eventBusProvider), same(EventBus.instance));
    expect(eventBus, same(EventBus.instance));
  });

  test('delivers an event to the listeners of its type', () async {
    final received = <MessageNewEvent>[];
    final sub = EventBus.instance.on<MessageNewEvent>().listen(received.add);
    addTearDown(sub.cancel);

    EventBus.instance.emit(const MessageNewEvent({'id': 1}));

    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(received.single.message['id'], 1);
  });

  test('filters out events of other types', () async {
    final received = <ChatUpdateEvent>[];
    final sub = EventBus.instance.on<ChatUpdateEvent>().listen(received.add);
    addTearDown(sub.cancel);

    EventBus.instance
      ..emit(const MessageNewEvent({'id': 1}))
      ..emit(const InvalidSessionEvent())
      ..emit(const ChatUpdateEvent(chatUUID: 'chat-1', action: 'rename', data: {}));

    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(received.single.chatUUID, 'chat-1');
  });

  test('reaches every listener of the same type', () async {
    var first = 0;
    var second = 0;
    final subA = EventBus.instance.on<SettingValueUpdateEvent>().listen(
      (_) => first++,
    );
    final subB = EventBus.instance.on<SettingValueUpdateEvent>().listen(
      (_) => second++,
    );
    addTearDown(subA.cancel);
    addTearDown(subB.cancel);

    EventBus.instance.emit(
      const SettingValueUpdateEvent(key: 'a.b', value: true),
    );

    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(first, 1);
    expect(second, 1);
  });

  test('carries the payload of file and presence events', () async {
    FileDownloadedEvent? file;
    UserPresenceUpdateEvent? presence;
    final subs = [
      EventBus.instance.on<FileDownloadedEvent>().listen((e) => file = e),
      EventBus.instance.on<UserPresenceUpdateEvent>().listen(
        (e) => presence = e,
      ),
    ];
    addTearDown(() async {
      for (final sub in subs) {
        await sub.cancel();
      }
    });

    EventBus.instance
      ..emit(
        const FileDownloadedEvent(
          fileUUID: 'f1',
          uri: '/tmp/f1',
          waveform: [0.1],
          duration: 3,
        ),
      )
      ..emit(
        const UserPresenceUpdateEvent(
          userUUID: 'u1',
          status: 'ONLINE',
          lastAccessAt: '2026-01-01T00:00:00Z',
        ),
      );

    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(file!.fileUUID, 'f1');
    expect(file!.waveform, [0.1]);
    expect(file!.duration, 3);
    expect(presence!.status, 'ONLINE');
    expect(presence!.lastAccessAt, '2026-01-01T00:00:00Z');
  });

  test('does not replay events emitted before a listener attaches', () async {
    final received = <MessageFailedEvent>[];
    EventBus.instance.emit(const MessageFailedEvent(tempId: 'early'));

    final sub = EventBus.instance.on<MessageFailedEvent>().listen(received.add);
    addTearDown(sub.cancel);

    EventBus.instance.emit(const MessageFailedEvent(tempId: 'late'));

    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(received.map((e) => e.tempId), ['late']);
  });
}
