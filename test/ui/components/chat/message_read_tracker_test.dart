import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/active_chat_store.dart';
import 'package:novyse/core/stores/chat_list_store.dart';
import 'package:novyse/core/stores/message_store.dart';
import 'package:novyse/core/stores/user_store.dart';
import 'package:novyse/ui/components/chat/message_read_tracker.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../helpers/fake_gateway.dart';

class _StubMessages extends MessageListNotifier {
  static MessageListState seed = const MessageListState();
  static int loadMoreCalls = 0;

  @override
  MessageListState build(({String chatUUID, int subID}) arg) => seed;

  @override
  Future<void> loadMore({int limit = 50}) async {
    loadMoreCalls++;
  }
}

class _Chats extends ChatListNotifier {
  static final reads = <String>[];

  @override
  ChatListState build() => const ChatListState();

  @override
  Future<void> init() async {}

  @override
  void applyRead(String chatUUID, int subID, int messageID, int count) {
    reads.add('$chatUUID:$subID:$messageID:$count');
  }
}

class _Users extends UserNotifier {
  _Users(this.state0);

  final UserStoreState state0;

  @override
  UserStoreState build() => state0;
}

class _Tracker extends ConsumerStatefulWidget {
  const _Tracker({this.highlight});

  final dynamic highlight;

  @override
  ConsumerState<_Tracker> createState() => _TrackerState();
}

class _TrackerState extends ConsumerState<_Tracker> with MessageReadTracker {
  final _contexts = <String, BuildContext>{};
  final _controller = ScrollController();

  @override
  String get chatUUID => 'chat-1';

  @override
  int get subID => 0;

  @override
  dynamic get highlightedMessageId => widget.highlight;

  @override
  Map<String, BuildContext> get itemContexts => _contexts;

  @override
  ScrollController get effectiveController => _controller;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(
      chatMessagesProvider((chatUUID: chatUUID, subID: subID)),
    );
    return Scaffold(
      body: NotificationListener<ScrollNotification>(
        onNotification: onScrollNotification,
        child: ListView(
          key: listKey,
          controller: _controller,
          children: [
            for (final message in state.messages)
              Builder(
                key: ValueKey('row-${message.id}'),
                builder: (ctx) {
                  _contexts[message.id.toString()] = ctx;
                  return SizedBox(
                    height: 50,
                    child: Text('msg-${message.id}'),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

MessageModel _message(int id, {String user = 'u2'}) => MessageModel(
  id: id,
  chatUUID: 'chat-1',
  userUUID: user,
  createdAt: DateTime(2026, 1, 1, 9).add(Duration(minutes: id)),
);

Future<_TrackerState> _pump(
  WidgetTester tester, {
  required MessageListState state,
  UserStoreState users = const UserStoreState(localUserUUID: 'me'),
  dynamic highlight,
}) async {
  _StubMessages.seed = state;
  _StubMessages.loadMoreCalls = 0;
  _Chats.reads.clear();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        chatMessagesProvider.overrideWith(_StubMessages.new),
        chatListProvider.overrideWith(_Chats.new),
        userStoreProvider.overrideWith(() => _Users(users)),
      ],
      child: MaterialApp(home: _Tracker(highlight: highlight)),
    ),
  );
  await tester.pump();
  return tester.state<_TrackerState>(find.byType(_Tracker));
}

/// Drains the retry chain of the anchor jump and its scroll-settle timers.
/// The anchor runs inside `runAsync`, so its timers are real: wait in real
/// time, then pump a frame.
Future<void> _drain(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pump();
  }
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(_Tracker)));

void _activate(WidgetTester tester) {
  _container(tester)
      .read(activeChatProvider.notifier)
      .setSelectedChatUUID('chat-1', subOverride: 0);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    db = AppDatabase.instance;
  });

  setUp(() async {
    await db.initialize(inMemory: true);
    await db.message.add({
      'id': 1,
      'chatUUID': 'chat-1',
      'subID': 0,
      'senderUUID': 'u2',
      'content': 'one',
      'created_at': '2026-01-01T09:00:00Z',
    });
    await db.message.add({
      'id': 2,
      'chatUUID': 'chat-1',
      'subID': 0,
      'senderUUID': 'u2',
      'content': 'two',
      'created_at': '2026-01-01T09:01:00Z',
    });
    await db.message.add({
      'id': 3,
      'chatUUID': 'chat-1',
      'subID': 0,
      'senderUUID': 'me',
      'content': 'mine',
      'created_at': '2026-01-01T09:02:00Z',
    });
  });

  tearDown(() async {
    setApiGatewayForTesting(null);
    if (db.isOpen) await db.close();
  });

  MessageListState seeded() => MessageListState(
    historyLoaded: true,
    messages: [
      _message(3, user: 'me'),
      _message(2),
      _message(1),
    ],
  );

  testWidgets('anchorToFirstUnread places the divider on the first unread', (
    tester,
  ) async {
    setApiGatewayForTesting(FakeGateway.always({}));
    final state = await _pump(tester, state: seeded());
    _activate(tester);
    await tester.pump();

    await tester.runAsync(() => state.anchorToFirstUnread('chat-1', 0));
    await tester.pump();
    await _drain(tester);

    expect(state.firstUnreadId, 1);
    expect(state.listKey.currentContext, isNotNull);
  });

  testWidgets('resetUnreadAnchor forgets the divider', (tester) async {
    setApiGatewayForTesting(FakeGateway.always({}));
    final state = await _pump(tester, state: seeded());
    _activate(tester);
    await tester.pump();
    await tester.runAsync(() => state.anchorToFirstUnread('chat-1', 0));
    await tester.pump();
    await _drain(tester);

    expect(state.firstUnreadId, 1);

    state.resetUnreadAnchor();

    expect(state.firstUnreadId, isNull);
  });

  testWidgets('anchorToFirstUnread skips another chat', (tester) async {
    final state = await _pump(tester, state: seeded());

    await tester.runAsync(() => state.anchorToFirstUnread('chat-2', 0));

    expect(state.firstUnreadId, isNull);
  });

  testWidgets('anchorToFirstUnread skips an explicit highlight', (
    tester,
  ) async {
    final state = await _pump(tester, state: seeded(), highlight: 2);
    _activate(tester);
    await tester.pump();

    await tester.runAsync(() => state.anchorToFirstUnread('chat-1', 0));

    expect(state.firstUnreadId, isNull);
  });

  testWidgets('anchorToFirstUnread skips a missing local user', (tester) async {
    final state = await _pump(
      tester,
      state: seeded(),
      users: const UserStoreState(),
    );
    _activate(tester);
    await tester.pump();

    await tester.runAsync(() => state.anchorToFirstUnread('chat-1', 0));

    expect(state.firstUnreadId, isNull);
  });

  testWidgets('anchorToFirstUnread loads more history until the anchor', (
    tester,
  ) async {
    setApiGatewayForTesting(FakeGateway.always({}));
    final state = await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [
          _message(3, user: 'me'),
          _message(2),
        ],
      ),
    );
    _activate(tester);
    await tester.pump();

    await tester.runAsync(() => state.anchorToFirstUnread('chat-1', 0));
    await tester.pump();
    await _drain(tester);

    expect(_StubMessages.loadMoreCalls, greaterThan(0));
    expect(state.firstUnreadId, 1);
  });

  testWidgets('markVisibleAsRead sends a receipt for visible messages', (
    tester,
  ) async {
    final gateway = FakeGateway.always({
      'id': 2,
      'userUUID': 'me',
      'readAt': '2026-01-02T10:00:00.000Z',
      'chatEventID': 9,
    });
    setApiGatewayForTesting(gateway);
    final state = await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [
          _message(3, user: 'me'),
          _message(2),
        ],
      ),
    );
    _activate(tester);
    await tester.pump();

    await tester.runAsync(() => state.markVisibleAsRead('chat-1', 0));

    expect(gateway.requests.any((r) => r.path.contains('read')), isTrue);
    expect(_Chats.reads, hasLength(1));
    expect(_Chats.reads.single, startsWith('chat-1:0:2:'));
  });

  testWidgets('markVisibleAsRead ignores a chat that is not active', (
    tester,
  ) async {
    final gateway = FakeGateway.always({});
    setApiGatewayForTesting(gateway);
    final state = await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [
          _message(3, user: 'me'),
          _message(2),
        ],
      ),
    );

    await tester.runAsync(() => state.markVisibleAsRead('chat-1', 0));

    expect(gateway.requests, isEmpty);
    expect(_Chats.reads, isEmpty);
  });

  testWidgets('markVisibleAsRead ignores own messages only', (tester) async {
    final gateway = FakeGateway.always({});
    setApiGatewayForTesting(gateway);
    final state = await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [
          _message(3, user: 'me'),
          _message(1, user: 'me'),
        ],
      ),
    );
    _activate(tester);
    await tester.pump();

    await tester.runAsync(() => state.markVisibleAsRead('chat-1', 0));

    expect(gateway.requests, isEmpty);
  });

  testWidgets('markVisibleAsRead skips a chat with no local user', (
    tester,
  ) async {
    final gateway = FakeGateway.always({});
    setApiGatewayForTesting(gateway);
    final state = await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [
          _message(3, user: 'me'),
          _message(2),
        ],
      ),
      users: const UserStoreState(),
    );
    _activate(tester);
    await tester.pump();

    await tester.runAsync(() => state.markVisibleAsRead('chat-1', 0));

    expect(gateway.requests, isEmpty);
  });

  testWidgets('scrolling to the end schedules a read pass', (tester) async {
    final gateway = FakeGateway.always({
      'id': 20,
      'userUUID': 'me',
      'readAt': '2026-01-02T10:00:00.000Z',
      'chatEventID': 12,
    });
    setApiGatewayForTesting(gateway);
    final state = await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [
          for (var i = 20; i >= 1; i--)
            _message(i, user: i == 20 ? 'me' : 'u2'),
        ],
      ),
    );
    _activate(tester);
    await tester.pump();

    await tester.drag(find.byType(ListView), const Offset(0, -30));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(state.listKey.currentContext, isNotNull);
    expect(gateway.requests.any((r) => r.path.contains('read')), isTrue);
  });

  testWidgets('dismissUnreadDivider hides the divider', (tester) async {
    setApiGatewayForTesting(FakeGateway.always({}));
    final state = await _pump(tester, state: seeded());
    _activate(tester);
    await tester.pump();
    await tester.runAsync(() => state.anchorToFirstUnread('chat-1', 0));
    await tester.pump();
    await _drain(tester);
    expect(state.firstUnreadId, 1);

    state.dismissUnreadDivider();
    await tester.pump();

    expect(state.firstUnreadId, isNull);
  });

  testWidgets('dismissUnreadDivider is a no-op without an anchor', (
    tester,
  ) async {
    final state = await _pump(tester, state: seeded());

    state.dismissUnreadDivider();

    expect(state.firstUnreadId, isNull);
  });

  testWidgets('dispose cancels a pending visibility timer', (tester) async {
    setApiGatewayForTesting(FakeGateway.always({}));
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [for (var i = 20; i >= 1; i--) _message(i)],
      ),
    );
    _activate(tester);
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -30));
    await tester.pump();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 600));

    expect(tester.takeException(), isNull);
  });
}
