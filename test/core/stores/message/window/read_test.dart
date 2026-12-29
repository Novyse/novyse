import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/api_gateway.dart';

import '../../../../helpers/fake_gateway.dart';
import '../../../../helpers/fake_http.dart';
import '../../../../helpers/message_window_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(setUpMessageWindowTestsAll);
  setUp(setUpMessageWindowTests);
  tearDown(tearDownMessageWindowTests);

  test('read watermark only moves forward', () async {
    await seed(5);
    await db.message.read.add('chat-1', 0, 4, 'me', '2026-01-02T10:00:00.000Z');
    final gateway = FakeGateway.always({});
    setApiGatewayForTesting(gateway);
    final c = container();
    final n = notifier(c);
    await n.init();
    expect(state(c).firstUnreadId, 5);
    expect(state(c).unreadCount, 1);

    await n.markVisibleUpTo(maxVisibleId: 4, localUserUUID: 'me');
    await n.markVisibleUpTo(maxVisibleId: 3, localUserUUID: 'me');

    expect(gateway.requests, isEmpty);
    expect(TestChats.reads, isEmpty);
    expect(state(c).firstUnreadId, 5);
    expect(state(c).unreadCount, 1);
  });

  test('read requests coalesce to the latest visible watermark', () async {
    await seed(5);
    final http = FakeHttp.always({
      'id': 5,
      'userUUID': 'me',
      'readAt': '2026-01-02T10:00:00.000Z',
      'chatEventID': 9,
    });
    final adapter = GatedAdapter(http.dio.httpClientAdapter);
    http.dio.httpClientAdapter = adapter;
    adapter.gate = Completer<void>();
    final gateway = FakeGateway(http);
    setApiGatewayForTesting(gateway);
    final c = container();
    final n = notifier(c);
    await n.init();
    expect(state(c).firstUnreadId, 1);
    expect(state(c).unreadCount, 5);

    final first = n.markVisibleUpTo(maxVisibleId: 2, localUserUUID: 'me');
    await flush();
    expect(adapter.gate!.isCompleted, isFalse);

    // Simulate a newer read position already stored while the first call runs.
    await db.message.read.add('chat-1', 0, 4, 'me', '2026-01-02T10:00:00.000Z');
    await n.markVisibleUpTo(maxVisibleId: 4, localUserUUID: 'me');
    await n.markVisibleUpTo(maxVisibleId: 3, localUserUUID: 'me');

    adapter.gate!.complete();
    await first;
    await flush();

    expect(gateway.requests, hasLength(2));
    expect(state(c).firstUnreadId, 5);
    expect(state(c).unreadCount, 1);
    expect(TestChats.reads, ['chat-1:0:2:4', 'chat-1:0:4:0']);
  });

  test('a jump does not discard an in-flight read update', () async {
    await seed(5);
    final http = FakeHttp.always({
      'id': 2,
      'userUUID': 'me',
      'readAt': '2026-01-02T10:00:00.000Z',
      'chatEventID': 9,
    });
    final adapter = GatedAdapter(http.dio.httpClientAdapter);
    http.dio.httpClientAdapter = adapter;
    adapter.gate = Completer<void>();
    setApiGatewayForTesting(FakeGateway(http));
    final c = container();
    final n = notifier(c);
    await n.init();

    final reading = n.markVisibleUpTo(maxVisibleId: 2, localUserUUID: 'me');
    await flush();
    await n.jumpTo(2);
    expect(state(c).anchorId, 2);

    adapter.gate!.complete();
    await reading;
    await flush();

    expect(state(c).firstUnreadId, 3);
    expect(state(c).unreadCount, 3);
    expect(TestChats.reads, ['chat-1:0:2:2']);
  });

  test(
    'read mark falls back to loaded window if position refresh fails',
    () async {
      await seed(5);
      final http = FakeHttp.always({
        'id': 3,
        'userUUID': 'me',
        'readAt': '2026-01-02T10:00:00.000Z',
      });
      setApiGatewayForTesting(FakeGateway(http));
      final c = container();
      final n = notifier(c);
      await n.init();
      await n.jumpTo(2);
      expect(ids(state(c)), [3, 2, 1]);
      expect(state(c).unreadCount, 5);

      await db.close();
      await n.markVisibleUpTo(maxVisibleId: 3, localUserUUID: 'me');

      expect(state(c).firstUnreadId, 1);
      expect(state(c).unreadCount, 2);
      expect(TestChats.reads, ['chat-1:0:3:3']);
    },
  );

  test('a failed read sends the queued newer watermark', () async {
    await seed(5);
    var calls = 0;
    final http = FakeHttp.replying((_) {
      calls++;
      if (calls == 1) return envelope(success: false);
      return envelope(
        data: {
          'id': 4,
          'userUUID': 'me',
          'readAt': '2026-01-02T10:00:00.000Z',
          'chatEventID': 9,
        },
      );
    });
    final adapter = GatedAdapter(http.dio.httpClientAdapter);
    http.dio.httpClientAdapter = adapter;
    adapter.gate = Completer<void>();
    setApiGatewayForTesting(FakeGateway(http));
    final c = container();
    final n = notifier(c);
    await n.init();

    final first = n.markVisibleUpTo(maxVisibleId: 2, localUserUUID: 'me');
    await flush();
    await n.markVisibleUpTo(maxVisibleId: 4, localUserUUID: 'me');

    adapter.gate!.complete();
    await first;
    await flush();

    expect(calls, 2);
    expect(state(c).firstUnreadId, 5);
    expect(state(c).unreadCount, 1);
    expect(TestChats.reads, ['chat-1:0:4:4']);
  });

  test('pending read is dropped when the chat is no longer active', () async {
    await seed(5);
    final http = FakeHttp.always({
      'id': 5,
      'userUUID': 'me',
      'readAt': '2026-01-02T10:00:00.000Z',
      'chatEventID': 9,
    });
    final adapter = GatedAdapter(http.dio.httpClientAdapter);
    http.dio.httpClientAdapter = adapter;
    adapter.gate = Completer<void>();
    final gateway = FakeGateway(http);
    setApiGatewayForTesting(gateway);
    final c = container();
    final n = notifier(c);
    await n.init();

    var activeChecks = 0;
    final first = n.markVisibleUpTo(
      maxVisibleId: 2,
      localUserUUID: 'me',
      isStillActive: () => ++activeChecks == 1,
    );
    await flush();
    await db.message.read.add('chat-1', 0, 4, 'me', '2026-01-02T10:00:00.000Z');
    await n.markVisibleUpTo(maxVisibleId: 4, localUserUUID: 'me');

    adapter.gate!.complete();
    await first;
    await flush();

    expect(activeChecks, 2);
    expect(gateway.requests, hasLength(1));
    expect(state(c).firstUnreadId, 5);
    expect(state(c).unreadCount, 1);
    expect(TestChats.reads, ['chat-1:0:2:4']);
  });
}
