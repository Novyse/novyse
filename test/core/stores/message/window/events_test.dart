import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/stores/message/message_list_state.dart';

import '../../../../helpers/message_window_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(setUpMessageWindowTestsAll);
  setUp(setUpMessageWindowTests);
  tearDown(tearDownMessageWindowTests);

  test(
    'new message prepends at latest and is ignored in an old window',
    () async {
      await seed(5);
      await db.message.read.add(
        'chat-1',
        0,
        5,
        'me',
        '2026-01-02T10:00:00.000Z',
      );
      final c = container();
      final n = notifier(c);
      await n.init();
      expect(state(c).unreadCount, 0);
      expect(ids(state(c)), [5, 4, 3]);

      n.onNewMessage(raw(6));
      expect(ids(state(c)), [6, 5, 4, 3]);

      await n.jumpTo(2);
      expect(ids(state(c)), [3, 2, 1]);
      expect(state(c).hasNewer, isTrue);

      n.onNewMessage(raw(7));
      expect(ids(state(c)), [3, 2, 1]);
      expect(state(c).hasNewer, isTrue);
      expect(state(c).unreadCount, 1);
      expect(state(c).firstUnreadId, 7);
    },
  );

  test('own message in an old window jumps back to latest', () async {
    await seed(6);
    final c = container();
    final n = notifier(c);
    await n.init();
    await n.jumpTo(2);
    expect(state(c).hasNewer, isTrue);
    expect(state(c).newMessageVersion, 0);

    await insert(7, user: 'me');
    n.onNewMessage(raw(7, user: 'me'));
    await flush();

    expect(state(c).hasNewer, isFalse);
    expect(state(c).messages.first.id, 7);
    expect(ids(state(c)), [7, 6, 5]);
    expect(state(c).newMessageVersion, 1);
  });

  test('rapid own messages in an old window jump once and notify', () async {
    await seed(6);
    final c = container();
    final n = notifier(c);
    await n.init();
    await n.jumpTo(2);
    expect(state(c).hasNewer, isTrue);

    await insert(7, user: 'me');
    await insert(8, user: 'me');
    n.onNewMessage(raw(7, user: 'me'));
    n.onNewMessage(raw(8, user: 'me'));
    await flush();

    expect(state(c).hasNewer, isFalse);
    expect(state(c).messages.first.id, 8);
    expect(state(c).newMessageVersion, 1);
  });

  test('newMessageVersion ignores page loads and jumps', () async {
    await seed(10);
    final c = container();
    final n = notifier(c);
    await n.init();
    expect(state(c).newMessageVersion, 0);

    await n.loadOlder();
    await n.jumpTo(5);
    await n.loadNewer();
    await n.jumpToLatest();
    expect(state(c).newMessageVersion, 0);

    n.onNewMessage(raw(11));
    expect(state(c).newMessageVersion, 1);
    n.onNewMessage(raw(11));
    expect(state(c).newMessageVersion, 1);
  });

  test(
    'deleting first unread or the anchor refreshes the window state',
    () async {
      await seed(5);
      await db.message.read.add(
        'chat-1',
        0,
        2,
        'me',
        '2026-01-02T10:00:00.000Z',
      );
      final c = container();
      final n = notifier(c);
      await n.init();
      expect(state(c).firstUnreadId, 3);
      expect(state(c).unreadCount, 3);

      await db.message.delete('chat-1', 0, 3);
      n.onMessageUpdate('3', 'delete', {});
      await flush();

      expect(ids(state(c)), [5, 4]);
      expect(state(c).firstUnreadId, 4);
      expect(state(c).unreadCount, 2);

      await n.jumpTo(2);
      expect(state(c).anchorId, 2);
      expect(ids(state(c)), [4, 2, 1]);

      await db.message.delete('chat-1', 0, 2);
      n.onMessageUpdate('2', 'delete', {});
      expect(state(c).anchorId, isNull);
      expect(ids(state(c)), [4, 1]);
    },
  );

  test(
    'deleting a non-first unread message updates the unread count',
    () async {
      await seed(5);
      await db.message.read.add(
        'chat-1',
        0,
        1,
        'me',
        '2026-01-02T10:00:00.000Z',
      );
      final c = container();
      final n = notifier(c);
      await n.init();
      expect(state(c).firstUnreadId, 2);
      expect(state(c).unreadCount, 4);
      expect(ids(state(c)), [5, 4, 3]);

      await db.message.delete('chat-1', 0, 4);
      n.onMessageUpdate('4', 'delete', {});
      await flush();

      expect(ids(state(c)), [5, 3]);
      expect(state(c).firstUnreadId, 2);
      expect(state(c).unreadCount, 3);
    },
  );

  test('deleting the only message sets the empty phase', () async {
    await seed(1);
    final c = container();
    final n = notifier(c);
    await n.init();
    expect(ids(state(c)), [1]);
    expect(state(c).initialPhase, MessageLoadPhase.ready);

    await db.message.delete('chat-1', 0, 1);
    n.onMessageUpdate('1', 'delete', {});
    await flush();

    expect(state(c).messages, isEmpty);
    expect(state(c).hasMore, isFalse);
    expect(state(c).initialPhase, MessageLoadPhase.empty);
  });

  test('deleting the last unread message clears the divider', () async {
    await seed(2);
    await db.message.read.add('chat-1', 0, 1, 'me', '2026-01-02T10:00:00.000Z');
    final c = container();
    final n = notifier(c);
    await n.init();
    expect(state(c).firstUnreadId, 2);
    expect(state(c).unreadCount, 1);

    await db.message.delete('chat-1', 0, 2);
    n.onMessageUpdate('2', 'delete', {});
    await flush();

    expect(state(c).firstUnreadId, isNull);
    expect(state(c).unreadCount, 0);
  });
}
