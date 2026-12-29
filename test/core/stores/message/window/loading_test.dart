import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';

import '../../../../helpers/message_window_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(setUpMessageWindowTestsAll);
  setUp(setUpMessageWindowTests);
  tearDown(tearDownMessageWindowTests);

  test('opens on the latest page and read position in parallel', () async {
    await seed(5);
    await db.message.read.add('chat-1', 0, 2, 'me', '2026-01-02T10:00:00.000Z');
    final c = container();
    await notifier(c).init();
    // A second init must be ignored once the history is loaded.
    await notifier(c).init();

    final s = state(c);
    expect(ids(s), [5, 4, 3]);
    expect(s.hasMore, isTrue);
    expect(s.hasNewer, isFalse);
    expect(s.historyLoaded, isTrue);
    expect(s.loading, isFalse);
    expect(s.initialPhase, MessageLoadPhase.ready);
    expect(s.firstUnreadId, 3);
    expect(s.unreadCount, 3);
    expect(s.hasUnreadOutsideWindow, isFalse);
  });

  test('works without a local user and reports no unread state', () async {
    await seed(2);
    final c = container(users: const UserStoreState());
    await notifier(c).init();

    final s = state(c);
    expect(ids(s), [2, 1]);
    expect(s.firstUnreadId, isNull);
    expect(s.unreadCount, 0);
    expect(s.initialPhase, MessageLoadPhase.ready);
  });

  test('empty conversation sets the empty phase', () async {
    final c = container();
    await notifier(c).init();

    final s = state(c);
    expect(s.messages, isEmpty);
    expect(s.historyLoaded, isTrue);
    expect(s.initialPhase, MessageLoadPhase.empty);
    expect(s.hasMore, isFalse);
    expect(s.firstUnreadId, isNull);
    expect(s.unreadCount, 0);
  });

  test(
    'keeps first unread outside the latest window as a pill state',
    () async {
      await seed(5);
      final c = container();
      await notifier(c).init();

      final s = state(c);
      expect(ids(s), [5, 4, 3]);
      expect(s.hasUnreadOutsideWindow, isTrue);
      expect(s.firstUnreadId, 1);
      expect(s.unreadCount, 5);
      // Opening on latest did not page backwards to find the divider.
      expect(s.messages, hasLength(3));
    },
  );

  test('jump centers the window and loadOlder/loadNewer extend it', () async {
    await seed(10);
    final c = container();
    final n = notifier(c);
    await n.init();
    expect(ids(state(c)), [10, 9, 8]);

    final jumped = await n.jumpTo(5);
    expect(jumped, isTrue);
    expect(ids(state(c)), [6, 5, 4, 3]);
    expect(state(c).anchorId, 5);
    expect(state(c).hasMore, isTrue);
    expect(state(c).hasNewer, isTrue);

    await n.loadOlder(limit: 2);
    expect(ids(state(c)), [6, 5, 4, 3, 2, 1]);
    expect(state(c).hasMore, isFalse);

    await n.loadNewer(limit: 2);
    expect(ids(state(c)), [8, 7, 6, 5, 4, 3, 2, 1]);
    expect(state(c).hasNewer, isTrue);

    await n.loadNewer(limit: 2);
    expect(ids(state(c)), [10, 9, 8, 7, 6, 5, 4, 3, 2, 1]);
    expect(state(c).hasNewer, isFalse);
  });

  test('jumpTo a message already in the window is a no-op', () async {
    await seed(5);
    final c = container();
    final n = notifier(c);
    await n.init();

    final jumped = await n.jumpTo(4);

    expect(jumped, isTrue);
    expect(ids(state(c)), [5, 4, 3]);
    expect(state(c).anchorId, isNull);
    expect(state(c).loading, isFalse);
    expect(state(c).hasMore, isTrue);
  });

  test('jumpTo a missing message returns false and keeps the window', () async {
    await seed(5);
    final c = container();
    final n = notifier(c);
    await n.init();

    final jumped = await n.jumpTo(99);

    expect(jumped, isFalse);
    expect(ids(state(c)), [5, 4, 3]);
    expect(state(c).loading, isFalse);
    expect(state(c).anchorId, isNull);
  });

  test('jumpToLatest replaces an old window with the latest page', () async {
    await seed(10);
    final c = container();
    final n = notifier(c);
    await n.init();
    await n.jumpTo(2);
    expect(ids(state(c)), [3, 2, 1]);
    expect(state(c).hasNewer, isTrue);

    await n.jumpToLatest();

    expect(ids(state(c)), [10, 9, 8]);
    expect(state(c).anchorId, isNull);
    expect(state(c).hasNewer, isFalse);
    expect(state(c).hasMore, isTrue);
  });

  test('paging requests started during a jump are ignored', () async {
    await seed(10);
    final c = container();
    final n = notifier(c);
    await n.init();
    expect(ids(state(c)), [10, 9, 8]);

    final jumping = n.jumpTo(5);
    await n.loadOlder();
    await n.loadNewer();
    await jumping;

    expect(ids(state(c)), [6, 5, 4, 3]);
    expect(state(c).anchorId, 5);
    expect(state(c).olderStatus, MessageEdgeStatus.idle);
    expect(state(c).newerStatus, MessageEdgeStatus.idle);
    expect(state(c).loading, isFalse);
  });

  test('jump failures keep the current window', () async {
    await seed(5);
    final c = container();
    final n = notifier(c);
    await n.init();
    await n.jumpTo(2);
    expect(ids(state(c)), [3, 2, 1]);

    await db.close();
    final jumped = await n.jumpTo(99);
    expect(jumped, isFalse);
    expect(ids(state(c)), [3, 2, 1]);
    expect(state(c).loading, isFalse);

    await n.jumpToLatest();
    expect(ids(state(c)), [3, 2, 1]);
    expect(state(c).loading, isFalse);
  });

  test('loadOlder ignores calls while a page is in flight', () async {
    await seed(5);
    final c = container();
    final n = notifier(c);
    await n.init();

    final first = n.loadOlder(limit: 3);
    final second = n.loadOlder(limit: 1);
    expect(state(c).olderStatus, MessageEdgeStatus.loading);
    await Future.wait([first, second]);

    // If the second call had run, hasMore would come from its 1-row page.
    expect(ids(state(c)), [5, 4, 3, 2, 1]);
    expect(state(c).hasMore, isFalse);
    expect(state(c).olderStatus, MessageEdgeStatus.idle);
    expect(state(c).loading, isFalse);

    await n.loadOlder();
    expect(ids(state(c)), [5, 4, 3, 2, 1]);
  });

  test('loadNewer ignores calls while a page is in flight', () async {
    await seed(10);
    final c = container();
    final n = notifier(c);
    await n.init();
    await n.jumpTo(5);
    expect(ids(state(c)), [6, 5, 4, 3]);

    final first = n.loadNewer(limit: 2);
    final second = n.loadNewer(limit: 3);
    expect(state(c).newerStatus, MessageEdgeStatus.loading);
    await Future.wait([first, second]);

    // If the second call had run, message 9 would also be loaded.
    expect(ids(state(c)), [8, 7, 6, 5, 4, 3]);
    expect(state(c).newerStatus, MessageEdgeStatus.idle);
    expect(state(c).hasNewer, isTrue);
  });

  test('loadOlder and loadNewer are no-ops before init', () async {
    final c = container();
    final n = notifier(c);

    await n.loadOlder();
    await n.loadNewer();

    expect(state(c).messages, isEmpty);
    expect(state(c).loading, isFalse);
    expect(state(c).olderStatus, MessageEdgeStatus.idle);
    expect(state(c).newerStatus, MessageEdgeStatus.idle);
  });

  test('loadOlder error keeps messages and retries cleanly', () async {
    await seed(5);
    final c = container();
    final n = notifier(c);
    await n.init();
    expect(ids(state(c)), [5, 4, 3]);

    await db.close();
    await n.loadOlder();
    expect(ids(state(c)), [5, 4, 3]);
    expect(state(c).olderStatus, MessageEdgeStatus.error);
    expect(state(c).loading, isFalse);
    expect(state(c).hasMore, isTrue);

    await reopen();
    await seed(5);
    await n.loadOlder();
    expect(ids(state(c)), [5, 4, 3, 2, 1]);
    expect(state(c).olderStatus, MessageEdgeStatus.idle);
    expect(state(c).hasMore, isFalse);
  });

  test('loadNewer error keeps messages and retries cleanly', () async {
    await seed(10);
    final c = container();
    final n = notifier(c);
    await n.init();
    await n.jumpTo(5);
    expect(ids(state(c)), [6, 5, 4, 3]);

    await db.close();
    await n.loadNewer();
    expect(ids(state(c)), [6, 5, 4, 3]);
    expect(state(c).newerStatus, MessageEdgeStatus.error);
    expect(state(c).loading, isFalse);
    expect(state(c).hasNewer, isTrue);

    await reopen();
    await seed(10);
    await n.loadNewer();
    expect(ids(state(c)), [9, 8, 7, 6, 5, 4, 3]);
    expect(state(c).newerStatus, MessageEdgeStatus.idle);
    expect(state(c).hasNewer, isTrue);
  });

  test('stale older response is ignored after a jump', () async {
    await seed(5);
    final c = container();
    final n = notifier(c);
    await n.init();
    expect(ids(state(c)), [5, 4, 3]);

    final stale = n.loadOlder();
    await n.jumpTo(1);
    expect(ids(state(c)), [2, 1]);
    expect(state(c).anchorId, 1);
    expect(state(c).hasNewer, isTrue);

    await stale;
    expect(ids(state(c)), [2, 1]);
    expect(state(c).anchorId, 1);
    expect(state(c).olderStatus, MessageEdgeStatus.idle);
    expect(state(c).loading, isFalse);
  });

  test('init error keeps the error phase and retry loads the page', () async {
    await db.close();
    final c = container();
    final n = notifier(c);
    await n.init();
    expect(state(c).initialPhase, MessageLoadPhase.error);
    expect(state(c).loading, isFalse);
    expect(state(c).messages, isEmpty);
    expect(state(c).historyLoaded, isFalse);

    await reopen();
    await seed(2);
    await n.init();
    expect(ids(state(c)), [2, 1]);
    expect(state(c).initialPhase, MessageLoadPhase.ready);
    expect(state(c).historyLoaded, isTrue);
  });

  test('failed jump releases edge statuses of discarded requests', () async {
    await seed(5);
    final c = container();
    final n = notifier(c);
    await n.init();
    expect(ids(state(c)), [5, 4, 3]);

    await db.close();
    final older = n.loadOlder();
    expect(state(c).olderStatus, MessageEdgeStatus.loading);
    final jumped = await n.jumpTo(1);
    await older;

    expect(jumped, isFalse);
    expect(ids(state(c)), [5, 4, 3]);
    expect(state(c).loading, isFalse);
    expect(state(c).olderStatus, MessageEdgeStatus.idle);
    expect(state(c).newerStatus, MessageEdgeStatus.idle);
  });

  test('clear resets the window so it can be opened again', () async {
    await seed(3);
    final c = container();
    final n = notifier(c);
    await n.init();
    expect(ids(state(c)), [3, 2, 1]);

    n.clear();
    expect(state(c).messages, isEmpty);
    expect(state(c).historyLoaded, isFalse);
    expect(state(c).initialPhase, MessageLoadPhase.idle);

    await n.init();
    expect(ids(state(c)), [3, 2, 1]);
    expect(state(c).hasMore, isFalse);
  });
}
