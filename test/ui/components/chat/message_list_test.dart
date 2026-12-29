import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_loading.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/chat/active_chat_store.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/message/action_menu/message_action_menu.dart';
import 'package:novyse/ui/components/chat/message/message_base.dart';
import 'package:novyse/ui/components/chat/message/message_reply.dart';
import 'package:novyse/ui/components/chat/message/message_system.dart';
import 'package:novyse/ui/components/chat/message_list.dart';
import 'package:novyse/ui/components/chat/message_list_item.dart';
import 'package:novyse/ui/components/chat/message_list_jump_chip.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../helpers/fake_gateway.dart';

class _StubMessages extends MessageListNotifier {
  static MessageListState seed = const MessageListState();
  static int initCalls = 0;
  static int olderCalls = 0;
  static int newerCalls = 0;
  static int latestCalls = 0;
  static final List<String> jumpTargets = [];
  static void Function(_StubMessages notifier)? onLoadNewer;
  static Future<bool> Function(_StubMessages notifier, dynamic id)? onJumpTo;

  @override
  MessageListState build(({String chatUUID, int subID}) arg) => seed;

  @override
  Future<void> init({int? limit}) async {
    initCalls++;
  }

  @override
  Future<void> loadMore({int? limit}) async {}

  @override
  Future<void> loadOlder({int? limit}) async {
    olderCalls++;
  }

  @override
  Future<void> loadNewer({int? limit}) async {
    newerCalls++;
    onLoadNewer?.call(this);
  }

  @override
  Future<bool> jumpTo(dynamic messageId) async {
    jumpTargets.add(messageId.toString());
    final handler = onJumpTo;
    if (handler != null) return handler(this, messageId);
    return true;
  }

  @override
  Future<bool> jumpToLatest({int? limit}) async {
    latestCalls++;
    return true;
  }

  void push(MessageListState next) {
    state = next;
  }
}

class _Users extends UserNotifier {
  _Users(this.state0);

  final UserStoreState state0;

  @override
  UserStoreState build() => state0;
}

ChatModel _chat() => const ChatModel(
  uuid: 'chat-1',
  name: 'Team',
  type: 'GROUP',
  members: [
    {'uuid': 'me'},
    {'uuid': 'u2'},
  ],
);

MessageModel _message({
  required int id,
  String userUUID = 'u2',
  String? content = 'hello',
  DateTime? createdAt,
}) => MessageModel(
  id: id,
  chatUUID: 'chat-1',
  userUUID: userUUID,
  content: content,
  createdAt: createdAt ?? DateTime(2026, 1, 2, 10),
);

Future<void> _pump(
  WidgetTester tester, {
  required MessageListState state,
  MessageList? list,
  UserStoreState users = const UserStoreState(localUserUUID: 'me'),
  void Function(ProviderContainer container)? beforeBuild,
}) async {
  _StubMessages.seed = state;
  _StubMessages.initCalls = 0;
  _StubMessages.olderCalls = 0;
  _StubMessages.newerCalls = 0;
  _StubMessages.latestCalls = 0;
  _StubMessages.jumpTargets.clear();
  _StubMessages.onLoadNewer = null;
  _StubMessages.onJumpTo = null;
  final overrides = [
    chatProvider('chat-1').overrideWithValue(_chat()),
    chatProvider('chat-2').overrideWithValue(
      const ChatModel(uuid: 'chat-2', name: 'Other', type: 'DM', members: []),
    ),
    chatMessagesProvider.overrideWith(_StubMessages.new),
    userStoreProvider.overrideWith(() => _Users(users)),
  ];
  final app = MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: Scaffold(
      body:
          list ??
          const MessageList(chatUUID: 'chat-1', highlightedMessageId: 999),
    ),
  );
  if (beforeBuild != null) {
    final container = ProviderContainer(overrides: overrides);
    addTearDown(container.dispose);
    beforeBuild(container);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: app),
    );
  } else {
    await tester.pumpWidget(ProviderScope(overrides: overrides, child: app));
  }
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    db = AppDatabase.instance;
  });

  setUp(() async {
    await db.initialize(inMemory: true);
  });

  tearDown(() async {
    setApiGatewayForTesting(null);
    if (db.isOpen) await db.close();
  });

  testWidgets('shows a loader while the first page is loading', (tester) async {
    await _pump(tester, state: const MessageListState(loading: true));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(ListView), findsNothing);
  });

  testWidgets('renders an empty list without separators', (tester) async {
    await _pump(tester, state: const MessageListState(historyLoaded: true));

    expect(find.byType(ListView), findsOneWidget);
    expect(find.byType(MessageBase), findsNothing);
    expect(find.byType(MessageSystem), findsNothing);
  });

  testWidgets('renders the loaded messages', (tester) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [
          _message(id: 3, content: 'newest'),
          _message(id: 2, content: 'middle'),
          _message(id: 1, content: 'oldest'),
        ],
      ),
    );

    expect(find.byType(MessageBase), findsNWidgets(3));
    expect(find.text('newest'), findsOneWidget);
    expect(find.text('oldest'), findsOneWidget);
  });

  testWidgets('adds a single date separator for one day', (tester) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [
          _message(id: 2, createdAt: DateTime(2026, 1, 2, 12)),
          _message(id: 1, createdAt: DateTime(2026, 1, 2, 9)),
        ],
      ),
    );

    // One date pill plus no system messages.
    expect(find.byType(MessageSystem), findsOneWidget);
  });

  testWidgets('adds a separator for every day boundary', (tester) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [
          _message(id: 3, createdAt: DateTime(2026, 1, 3, 12)),
          _message(id: 2, createdAt: DateTime(2026, 1, 2, 12)),
          _message(id: 1, createdAt: DateTime(2026, 1, 1, 12)),
        ],
      ),
    );

    expect(find.byType(MessageSystem), findsNWidgets(3));
  });

  testWidgets('shows the sender name for group messages', (tester) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [_message(id: 1, content: 'from alice')],
      ),
      users: const UserStoreState(
        localUserUUID: 'me',
        users: {'u2': UserModel(uuid: 'u2', name: 'Alice')},
      ),
    );

    expect(find.text('from alice'), findsOneWidget);
    expect(find.text('Alice'), findsOneWidget);
  });

  testWidgets('renders the local user bubble as sent', (tester) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [_message(id: 1, userUUID: 'me', content: 'mine')],
      ),
    );

    expect(find.text('mine'), findsOneWidget);
    expect(find.text('Alice'), findsNothing);
  });

  testWidgets('passes the search query to the rows', (tester) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [_message(id: 1, content: 'searchable words')],
      ),
      list: const MessageList(
        chatUUID: 'chat-1',
        searchQuery: 'words',
        highlightedMessageId: 1,
      ),
    );

    expect(find.text('searchable words'), findsOneWidget);
  });

  testWidgets('applies the bottom inset to the list padding', (tester) async {
    await _pump(
      tester,
      state: MessageListState(historyLoaded: true, messages: [_message(id: 1)]),
      list: const MessageList(
        chatUUID: 'chat-1',
        bottomInset: 42,
        highlightedMessageId: 999,
      ),
    );

    final list = tester.widget<ListView>(find.byType(ListView));
    final padding = list.padding! as EdgeInsets;
    expect(padding.bottom, 42);
  });

  testWidgets('reloads when the chat changes', (tester) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [_message(id: 1, content: 'first chat')],
      ),
      list: const MessageList(chatUUID: 'chat-1', highlightedMessageId: 999),
    );

    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [_message(id: 1, content: 'second chat')],
      ),
      list: const MessageList(chatUUID: 'chat-2', highlightedMessageId: 999),
    );

    expect(find.byType(MessageList), findsOneWidget);
    expect(find.text('second chat'), findsOneWidget);
  });

  testWidgets('scrolling marks the visible messages as read', (tester) async {
    final gateway = FakeGateway.always({
      'id': 1,
      'userUUID': 'me',
      'readAt': '2026-01-02T10:00:00.000Z',
      'chatEventID': 5,
    });
    setApiGatewayForTesting(gateway);
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [_message(id: 1, content: 'read me')],
      ),
      list: const MessageList(
        chatUUID: 'chat-1',
        bottomInset: 600,
        highlightedMessageId: 999,
      ),
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MessageList)),
    );
    container
        .read(activeChatProvider.notifier)
        .setSelectedChatUUID('chat-1', subOverride: 0);
    await tester.pump();

    await tester.drag(find.byType(ListView), const Offset(0, 20));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(gateway.requests.any((r) => r.path.contains('read')), isTrue);
  });

  testWidgets('does not mark reads for a chat that is not active', (
    tester,
  ) async {
    final gateway = FakeGateway.always({});
    setApiGatewayForTesting(gateway);
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [_message(id: 1, content: 'not active')],
      ),
      list: const MessageList(chatUUID: 'chat-1', highlightedMessageId: 999),
    );

    await tester.drag(find.byType(ListView), const Offset(0, 20));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(gateway.requests, isEmpty);
  });

  testWidgets('falls back when the chat metadata is unknown', (tester) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [_message(id: 1, content: 'solo')],
      ),
      list: const MessageList(
        chatUUID: 'chat-without-metadata',
        highlightedMessageId: 999,
      ),
    );

    expect(find.text('solo'), findsOneWidget);
  });

  testWidgets('changing the highlighted message scrolls without reloading', (
    tester,
  ) async {
    final state = MessageListState(
      historyLoaded: true,
      messages: [_message(id: 1, content: 'hello')],
    );
    await _pump(
      tester,
      state: state,
      list: const MessageList(chatUUID: 'chat-1', highlightedMessageId: 1),
    );
    await _pump(
      tester,
      state: state,
      list: const MessageList(chatUUID: 'chat-1', highlightedMessageId: 2),
    );

    expect(find.text('hello'), findsOneWidget);
  });

  testWidgets('a new message from the local user updates the list', (
    tester,
  ) async {
    setApiGatewayForTesting(FakeGateway.always({}));
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [_message(id: 1, content: 'old')],
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MessageList)),
    );
    final notifier = container.read(
      chatMessagesProvider((chatUUID: 'chat-1', subID: 0)).notifier,
    ) as _StubMessages;
    notifier.push(
      MessageListState(
        historyLoaded: true,
        messages: [
          _message(id: 2, userUUID: 'me', content: 'fresh'),
          _message(id: 1, content: 'old'),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('fresh'), findsOneWidget);
  });

  testWidgets('a jump target highlights the message and its range', (
    tester,
  ) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [_message(id: 1, content: 'hello world')],
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MessageList)),
    );
    container
        .read(activeChatProvider.notifier)
        .jumpToMessage('1', rangeStart: 0, rangeEnd: 5);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('hello world'), findsOneWidget);
  });

  testWidgets('message row callbacks reach the stores and the context menu', (
    tester,
  ) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [_message(id: 7, content: 'actions')],
      ),
      users: const UserStoreState(
        localUserUUID: 'me',
        users: {'u2': UserModel(uuid: 'u2', name: 'Alice')},
      ),
    );
    final item = tester.widget<MessageListItem>(
      find.byType(MessageListItem).first,
    );

    expect(item.getMessage!('chat-1', 0, 7)?.id, 7);
    expect(item.getMessage!('chat-1', 0, 999), isNull);
    expect(item.getUser!('u2')?.name, 'Alice');
    expect(item.getUser!('nobody'), isNull);

    item.onSelectionToggle!();
    item.onReply();
    await tester.pump();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MessageList)),
    );
    final draft = container.read(chatDraftProvider('chat-1'));
    expect(draft.selectedMessages, isNotEmpty);
    expect(draft.replyingTo, isNotEmpty);

    item.onReplyTap!(
      chatUUID: 'chat-1',
      subID: 0,
      messageID: 2,
      rangeStart: 0,
      rangeEnd: 4,
    );
    final active = container.read(activeChatProvider);
    expect(active.scrollToMessageID, '2');
    expect(active.scrollToRangeStart, 0);
    expect(active.scrollToRangeEnd, 4);
    await tester.pump();

    item.onOpenContextMenu!(const Offset(10, 10), null);
    await tester.pumpAndSettle();
    expect(find.byType(MessageActionMenu), findsOneWidget);
  });

  testWidgets('shows the unread divider anchored to the first unread', (
    tester,
  ) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [
          _message(id: 2, content: 'second unread'),
          _message(id: 1, content: 'first unread'),
        ],
        firstUnreadId: 1,
        unreadCount: 2,
      ),
      list: const MessageList(chatUUID: 'chat-1'),
    );
    await tester.pump();

    expect(
      find.text(lookupAppL10n(const Locale('en')).unreadMessages),
      findsOneWidget,
    );
  });

  testWidgets('shows the unread pill outside the window and jumps on tap', (
    tester,
  ) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [
          _message(id: 3, content: 'third'),
          _message(id: 2, content: 'second'),
        ],
        firstUnreadId: 1,
        unreadCount: 3,
      ),
      list: const MessageList(chatUUID: 'chat-1', highlightedMessageId: 999),
    );

    expect(find.text('3 unread messages'), findsOneWidget);
    await tester.tap(find.text('3 unread messages'));
    await tester.pump();
    await tester.pump();

    expect(_StubMessages.jumpTargets, ['1']);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets(
    'shows the down arrow when newer messages exist and jumps to latest',
    (tester) async {
      await _pump(
        tester,
        state: MessageListState(
          historyLoaded: true,
          hasNewer: true,
          messages: [_message(id: 2, content: 'old')],
        ),
      );

      expect(find.byType(MessageListScrollToBottomButton), findsOneWidget);
      expect(find.text('New messages'), findsNothing);
      await tester.tap(find.byType(MessageListScrollToBottomButton));
      await tester.pump();
      await tester.pump();

      expect(_StubMessages.latestCalls, 1);
    },
  );

  testWidgets('down arrow appears when scrolled up and returns to the bottom', (
    tester,
  ) async {
    final initial = [
      for (var i = 30; i >= 1; i--) _message(id: i, content: 'message $i'),
    ];
    await _pump(
      tester,
      state: MessageListState(historyLoaded: true, messages: initial),
      list: const MessageList(chatUUID: 'chat-1'),
    );
    final controller = tester
        .widget<ListView>(find.byType(ListView))
        .controller!;
    expect(find.byType(MessageListScrollToBottomButton), findsNothing);

    controller.jumpTo(300);
    await tester.pumpAndSettle();
    expect(find.byType(MessageListScrollToBottomButton), findsOneWidget);

    await tester.tap(find.byType(MessageListScrollToBottomButton));
    await tester.pumpAndSettle();
    expect(controller.position.pixels, 0);
    expect(find.byType(MessageListScrollToBottomButton), findsNothing);
  });

  testWidgets('shows retry for an older load error and retries on tap', (
    tester,
  ) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        hasMore: true,
        olderStatus: MessageEdgeStatus.error,
        messages: [
          _message(id: 2, content: 'second'),
          _message(id: 1, content: 'first'),
        ],
      ),
    );

    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(_StubMessages.olderCalls, 1);
  });

  testWidgets('a short page requests older messages automatically', (
    tester,
  ) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        hasMore: true,
        messages: [_message(id: 2), _message(id: 1)],
      ),
    );
    await tester.pump();

    expect(_StubMessages.olderCalls, 1);
    await tester.pump();
    expect(_StubMessages.olderCalls, 1);
  });

  testWidgets('scrolling near the old edge loads older messages', (
    tester,
  ) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        hasMore: true,
        messages: [
          for (var i = 30; i >= 1; i--) _message(id: i, content: 'message $i'),
        ],
      ),
    );

    final listView = tester.widget<ListView>(find.byType(ListView));
    final controller = listView.controller!;
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    await tester.pump();

    expect(_StubMessages.olderCalls, greaterThan(0));
  });

  testWidgets('dragging near the old edge loads older before release', (
    tester,
  ) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        hasMore: true,
        messages: [
          for (var i in [
            30,
            29,
            28,
            27,
            26,
            25,
            24,
            23,
            22,
            21,
            20,
            19,
            18,
            17,
            16,
            15,
            14,
            13,
            12,
            11,
            10,
            9,
            8,
            7,
            6,
            5,
            4,
            3,
            2,
            1,
          ])
            _message(id: i, content: 'message $i'),
        ],
      ),
    );

    final controller = tester
        .widget<ListView>(find.byType(ListView))
        .controller!;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 300));
      await tester.pump();
    }
    await tester.pump();
    expect(controller.position.pixels, greaterThan(0));
    final callsWhileDragging = _StubMessages.olderCalls;
    await gesture.up();
    await tester.pump();

    expect(callsWhileDragging, greaterThan(0));
  });

  testWidgets('an incoming message while scrolled up keeps the down arrow', (
    tester,
  ) async {
    final initial = [
      for (var i = 30; i >= 1; i--) _message(id: i, content: 'message $i'),
    ];
    await _pump(
      tester,
      state: MessageListState(historyLoaded: true, messages: initial),
    );

    final listView = tester.widget<ListView>(find.byType(ListView));
    final controller = listView.controller!;
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MessageList)),
    );
    final notifier = container.read(
      chatMessagesProvider((chatUUID: 'chat-1', subID: 0)).notifier,
    ) as _StubMessages;
    notifier.push(
      MessageListState(
        historyLoaded: true,
        messages: [
          _message(id: 31, content: 'fresh incoming'),
          ...initial,
        ],
        newMessageVersion: 1,
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(MessageListScrollToBottomButton), findsOneWidget);
    expect(find.text('New messages'), findsNothing);
  });

  testWidgets('an incoming message near the bottom follows the bottom', (
    tester,
  ) async {
    final initial = [
      for (var i = 30; i >= 1; i--) _message(id: i, content: 'message $i'),
    ];
    await _pump(
      tester,
      state: MessageListState(historyLoaded: true, messages: initial),
    );

    final listView = tester.widget<ListView>(find.byType(ListView));
    final controller = listView.controller!;
    controller.jumpTo(40);
    await tester.pump();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MessageList)),
    );
    final notifier = container.read(
      chatMessagesProvider((chatUUID: 'chat-1', subID: 0)).notifier,
    ) as _StubMessages;
    notifier.push(
      MessageListState(
        historyLoaded: true,
        messages: [
          _message(id: 31, content: 'fresh incoming'),
          ...initial,
        ],
        newMessageVersion: 1,
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(controller.position.pixels, 0);
    expect(find.byType(MessageListScrollToBottomButton), findsNothing);
    expect(find.text('New messages'), findsNothing);
  });

  testWidgets('replacing the window via jump hides the down arrow', (
    tester,
  ) async {
    final initial = [
      for (var i = 30; i >= 1; i--) _message(id: i, content: 'message $i'),
    ];
    await _pump(
      tester,
      state: MessageListState(historyLoaded: true, messages: initial),
    );

    final listView = tester.widget<ListView>(find.byType(ListView));
    final controller = listView.controller!;
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MessageList)),
    );
    final notifier = container.read(
      chatMessagesProvider((chatUUID: 'chat-1', subID: 0)).notifier,
    ) as _StubMessages;
    notifier.push(
      MessageListState(
        historyLoaded: true,
        messages: [
          _message(id: 5, content: 'jumped'),
          _message(id: 4, content: 'old'),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(MessageListScrollToBottomButton), findsNothing);
    expect(find.text('New messages'), findsNothing);
  });

  testWidgets('initial error shows retry and reloads on tap', (tester) async {
    await _pump(
      tester,
      state: const MessageListState(initialPhase: MessageLoadPhase.error),
    );

    expect(find.text('Retry'), findsOneWidget);
    _StubMessages.initCalls = 0;
    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(_StubMessages.initCalls, 1);
  });

  testWidgets('a newer load error keeps the down arrow that jumps to latest', (
    tester,
  ) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        hasNewer: true,
        newerStatus: MessageEdgeStatus.error,
        messages: [_message(id: 2), _message(id: 1)],
      ),
      list: const MessageList(chatUUID: 'chat-1', highlightedMessageId: 999),
    );

    expect(find.byType(MessageListScrollToBottomButton), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.byType(MessageListScrollToBottomButton));
    await tester.pump();
    await tester.pump();

    expect(_StubMessages.latestCalls, 1);
  });

  testWidgets('the newer error chip retries loading newer', (tester) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        hasNewer: true,
        newerStatus: MessageEdgeStatus.error,
        messages: [_message(id: 2), _message(id: 1)],
      ),
      list: const MessageList(chatUUID: 'chat-1', highlightedMessageId: 999),
    );

    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(_StubMessages.newerCalls, 1);
  });

  testWidgets('scrolling near the new edge loads newer messages', (
    tester,
  ) async {
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        hasNewer: true,
        messages: [
          for (var i = 30; i >= 1; i--) _message(id: i, content: 'message $i'),
        ],
      ),
      list: const MessageList(chatUUID: 'chat-1', highlightedMessageId: 999),
    );

    await tester.drag(find.byType(ListView), const Offset(0, 40));
    await tester.pump();
    await tester.pump();

    expect(_StubMessages.newerCalls, greaterThan(0));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a new own message dismisses the unread divider', (tester) async {
    setApiGatewayForTesting(FakeGateway.always({}));
    final initial = [
      _message(id: 2, content: 'second'),
      _message(id: 1, content: 'first'),
    ];
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: initial,
        firstUnreadId: 1,
        unreadCount: 1,
      ),
      list: const MessageList(chatUUID: 'chat-1', highlightedMessageId: 999),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MessageList)),
    );
    final notifier = container.read(
      chatMessagesProvider((chatUUID: 'chat-1', subID: 0)).notifier,
    ) as _StubMessages;
    notifier.push(
      MessageListState(
        historyLoaded: true,
        messages: [
          _message(id: 3, userUUID: 'me', content: 'mine'),
          ...initial,
        ],
        firstUnreadId: 1,
        unreadCount: 1,
        newMessageVersion: 1,
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      container
          .read(chatMessagesProvider((chatUUID: 'chat-1', subID: 0)))
          .firstUnreadId,
      isNull,
    );
  });

  testWidgets(
    'a jump target set before mount is consumed when the list opens',
    (tester) async {
      await _pump(
        tester,
        state: MessageListState(
          historyLoaded: true,
          messages: [_message(id: 1, content: 'loaded')],
        ),
        beforeBuild: (container) {
          container
              .read(activeChatProvider.notifier)
              .setSelectedChatUUID('chat-1', subOverride: 0);
          container
              .read(activeChatProvider.notifier)
              .jumpToMessage('5', subID: 0);
        },
      );
      await tester.pump();
      await tester.pump();

      expect(_StubMessages.jumpTargets, ['5']);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MessageList)),
      );
      expect(container.read(activeChatProvider).scrollToMessageID, isNull);
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'jumping to a message outside the window resets the list before scrolling',
    (tester) async {
      final initial = [
        for (var i = 80; i >= 45; i--) _message(id: i, content: 'message $i'),
      ];
      await _pump(
        tester,
        state: MessageListState(
          historyLoaded: true,
          hasMore: true,
          messages: initial,
        ),
      );
      _StubMessages.onJumpTo = (notifier, messageId) async {
        if (messageId.toString() != '40') return false;
        notifier.push(
          MessageListState(
            historyLoaded: true,
            anchorId: 40,
            hasMore: true,
            hasNewer: true,
            messages: [
              for (var i = 44; i >= 20; i--)
                _message(id: i, content: 'message $i'),
            ],
          ),
        );
        return true;
      };
      final listView = tester.widget<ListView>(find.byType(ListView));
      final controller = listView.controller!;
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pump();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MessageList)),
      );
      container
          .read(activeChatProvider.notifier)
          .setSelectedChatUUID('chat-1', subOverride: 0);
      container.read(activeChatProvider.notifier).jumpToMessage('40', subID: 0);
      await tester.pumpAndSettle();

      expect(_StubMessages.jumpTargets, ['40']);
      final listRect = tester.getRect(find.byType(ListView));
      final targetRect = tester.getRect(find.text('message 40'));
      expect(targetRect.top, greaterThanOrEqualTo(listRect.top));
      expect(targetRect.bottom, lessThanOrEqualTo(listRect.bottom));
      expect(
        controller.position.pixels,
        lessThan(controller.position.maxScrollExtent),
      );
      expect(container.read(activeChatProvider).scrollToMessageID, isNull);
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets('tapping a reply jumps to a loaded off-screen message', (
    tester,
  ) async {
    final initial = [
      for (var i = 80; i >= 1; i--) _message(id: i, content: 'message $i'),
    ];
    initial[0] = MessageModel(
      id: 80,
      chatUUID: 'chat-1',
      userUUID: 'u2',
      content: 'answer',
      createdAt: DateTime(2026, 1, 2, 10),
      replyTos: const [
        {'chatUUID': 'chat-1', 'subID': 0, 'messageID': 70},
      ],
    );
    await _pump(
      tester,
      state: MessageListState(historyLoaded: true, messages: initial),
      list: const MessageList(chatUUID: 'chat-1'),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MessageList)),
    );
    container
        .read(activeChatProvider.notifier)
        .setSelectedChatUUID('chat-1', subOverride: 0);
    await tester.pump();

    expect(find.byType(MessageReply), findsOneWidget);
    await tester.tap(find.byType(MessageReply));
    await tester.pumpAndSettle();

    final listRect = tester.getRect(find.byType(ListView));
    final targetRect = tester.getRect(find.text('message 70'));
    expect(targetRect.top, greaterThanOrEqualTo(listRect.top));
    expect(targetRect.bottom, lessThanOrEqualTo(listRect.bottom));
    final dynamic listState = tester.state(find.byType(MessageList));
    expect(listState.jumpHighlightedMessageId, '70');
    expect(find.byType(MessageListScrollToBottomButton), findsOneWidget);

    await tester.tap(find.byType(MessageListScrollToBottomButton));
    await tester.pumpAndSettle();
    final controller = tester
        .widget<ListView>(find.byType(ListView))
        .controller!;
    expect(controller.position.pixels, 0);
    expect(find.byType(MessageListScrollToBottomButton), findsNothing);

    await tester.pump(const Duration(seconds: 3));
    expect(listState.jumpHighlightedMessageId, isNull);
  });

  testWidgets('a reply to a message outside the window loads around it', (
    tester,
  ) async {
    setApiGatewayForTesting(FakeGateway.always({}));
    await tester.runAsync(() async {
      await db.initialize(inMemory: true);
      await db.user.add({'uuid': 'u2', 'name': 'Alice', 'handle': 'alice'});
      await db.chat.add({'uuid': 'chat-1', 'name': 'Team', 'type': 'GROUP'});
      for (var i = 1; i <= 60; i++) {
        await db.message.add({
          'id': i,
          'chatUUID': 'chat-1',
          'subID': 0,
          'senderUUID': 'u2',
          'content': i == 60 ? 'answer' : 'message $i',
          'created_at': DateTime.utc(2026, 1, 1, 10, i).toIso8601String(),
          if (i == 60)
            'replyTos': [
              {'chatUUID': 'chat-1', 'subID': 0, 'messageID': 10},
            ],
        });
      }
    });
    addTearDown(() async {
      if (db.isOpen) await db.close();
    });
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        messageLoadingConfigProvider.overrideWithValue(
          const MessageLoadingConfig(
            pageSize: 10,
            aroundBefore: 3,
            aroundAfter: 2,
          ),
        ),
        chatProvider('chat-1').overrideWithValue(_chat()),
        userStoreProvider.overrideWith(
          () => _Users(
            const UserStoreState(
              localUserUUID: 'me',
              users: {'u2': UserModel(uuid: 'u2', name: 'Alice')},
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    const key = (chatUUID: 'chat-1', subID: 0);
    await tester.runAsync(() async {
      await container.read(chatMessagesProvider(key).notifier).init();
    });
    expect(container.read(chatMessagesProvider(key)).messages.first.id, 60);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('en'),
          home: Scaffold(body: MessageList(chatUUID: 'chat-1')),
        ),
      ),
    );
    await tester.pump();
    container
        .read(activeChatProvider.notifier)
        .setSelectedChatUUID('chat-1', subOverride: 0);
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    expect(find.byType(MessageReply), findsOneWidget);

    await tester.tap(find.byType(MessageReply));
    await tester.pump();
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();

    final state = container.read(chatMessagesProvider(key));
    expect(state.anchorId.toString(), '10');
    expect(state.messages.any((m) => m.id == 10), isTrue);
    final target = find.text('message 10');
    expect(target, findsOneWidget);
    final listRect = tester.getRect(find.byType(ListView));
    final targetRect = tester.getRect(target);
    expect(targetRect.top, greaterThanOrEqualTo(listRect.top));
    expect(targetRect.bottom, lessThanOrEqualTo(listRect.bottom));

    expect(find.byType(MessageListScrollToBottomButton), findsOneWidget);
    await tester.tap(find.byType(MessageListScrollToBottomButton));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    final latestState = container.read(chatMessagesProvider(key));
    expect(latestState.messages.first.id, 60);
    expect(latestState.hasNewer, isFalse);
    final controller = tester
        .widget<ListView>(find.byType(ListView))
        .controller!;
    expect(controller.position.pixels, 0);
    expect(find.byType(MessageListScrollToBottomButton), findsNothing);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(container.read(activeChatProvider).scrollToMessageID, isNull);
  });

  testWidgets('jumping to a far loaded message reaches it with many rows', (
    tester,
  ) async {
    final longText = List.filled(18, 'parola').join(' ');
    final initial = [
      for (var i = 500; i >= 1; i--)
        _message(
          id: i,
          content: i == 480 ? 'far target message' : '$longText $i',
        ),
    ];
    await _pump(
      tester,
      state: MessageListState(historyLoaded: true, messages: initial),
      list: const MessageList(chatUUID: 'chat-1'),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MessageList)),
    );
    container
        .read(activeChatProvider.notifier)
        .setSelectedChatUUID('chat-1', subOverride: 0);
    container.read(activeChatProvider.notifier).jumpToMessage('480', subID: 0);
    await tester.pumpAndSettle();

    final listRect = tester.getRect(find.byType(ListView));
    final targetRect = tester.getRect(find.text('far target message'));
    expect(targetRect.top, greaterThanOrEqualTo(listRect.top));
    expect(targetRect.bottom, lessThanOrEqualTo(listRect.bottom));
    final dynamic listState = tester.state(find.byType(MessageList));
    expect(listState.jumpHighlightedMessageId, '480');
    await tester.pump(const Duration(seconds: 3));
    expect(listState.jumpHighlightedMessageId, isNull);
  });

  testWidgets('loading newer messages keeps the visible position stable', (
    tester,
  ) async {
    final initial = [
      for (var i = 30; i >= 1; i--) _message(id: i, content: 'message $i'),
    ];
    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        hasNewer: true,
        messages: initial,
      ),
    );
    final listView = tester.widget<ListView>(find.byType(ListView));
    final controller = listView.controller!;
    final oldMax = controller.position.maxScrollExtent;
    var pixelsBeforeLoad = 0.0;
    _StubMessages.onLoadNewer = (notifier) {
      pixelsBeforeLoad = controller.position.pixels;
      notifier.push(
        MessageListState(
          historyLoaded: true,
          hasNewer: true,
          messages: [
            for (var i = 60; i >= 31; i--)
              _message(id: i, content: 'message $i'),
            ...initial,
          ],
        ),
      );
    };

    await tester.drag(find.byType(ListView), const Offset(0, 40));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(_StubMessages.newerCalls, 1);
    final delta = controller.position.maxScrollExtent - oldMax;
    expect(delta, greaterThan(0));
    expect(controller.position.pixels, closeTo(pixelsBeforeLoad + delta, 1.0));
    expect(controller.position.pixels, greaterThan(0));
    await tester.pump(const Duration(seconds: 3));
  });
}
