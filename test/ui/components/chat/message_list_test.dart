import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/active_chat_store.dart';
import 'package:novyse/core/stores/chat_draft_store.dart';
import 'package:novyse/core/stores/chat_list_store.dart';
import 'package:novyse/core/stores/message_store.dart';
import 'package:novyse/core/stores/user_store.dart';
import 'package:novyse/ui/components/chat/message/action_menu/message_action_menu.dart';
import 'package:novyse/ui/components/chat/message/message_base.dart';
import 'package:novyse/ui/components/chat/message/message_system.dart';
import 'package:novyse/ui/components/chat/message_list.dart';
import 'package:novyse/ui/components/chat/message_list_item.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../helpers/fake_gateway.dart';

class _StubMessages extends MessageListNotifier {
  static MessageListState seed = const MessageListState();

  @override
  MessageListState build(({String chatUUID, int subID}) arg) => seed;

  @override
  Future<void> init({int limit = 50}) async {}

  @override
  Future<void> loadMore({int limit = 50}) async {}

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
}) async {
  _StubMessages.seed = state;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        chatProvider('chat-1').overrideWithValue(_chat()),
        chatProvider('chat-2').overrideWithValue(
          const ChatModel(uuid: 'chat-2', name: 'Other', type: 'DM', members: []),
        ),
        chatMessagesProvider.overrideWith(_StubMessages.new),
        userStoreProvider.overrideWith(() => _Users(users)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body:
              list ??
              const MessageList(chatUUID: 'chat-1', highlightedMessageId: 999),
        ),
      ),
    ),
  );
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
    await _pump(
      tester,
      state: const MessageListState(loading: true),
    );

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
      state: MessageListState(
        historyLoaded: true,
        messages: [_message(id: 1)],
      ),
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
    final notifier =
        container.read(
              chatMessagesProvider((chatUUID: 'chat-1', subID: 0)).notifier,
            )
            as _StubMessages;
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
    await tester.pump();
    final active = container.read(activeChatProvider);
    expect(active.scrollToMessageID, '2');
    expect(active.scrollToRangeStart, 0);
    expect(active.scrollToRangeEnd, 4);

    item.onOpenContextMenu!(const Offset(10, 10), null);
    await tester.pumpAndSettle();
    expect(find.byType(MessageActionMenu), findsOneWidget);
  });

  testWidgets('shows the unread divider anchored to the first unread', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await db.message.add({
        'id': 1,
        'chatUUID': 'chat-1',
        'subID': 0,
        'senderUUID': 'u2',
        'content': 'first unread',
        'created_at': '2026-01-02T09:00:00Z',
      });
      await db.message.add({
        'id': 2,
        'chatUUID': 'chat-1',
        'subID': 0,
        'senderUUID': 'u2',
        'content': 'second unread',
        'created_at': '2026-01-02T09:01:00Z',
      });
    });

    await _pump(
      tester,
      state: MessageListState(
        historyLoaded: true,
        messages: [
          _message(id: 2, content: 'second unread'),
          _message(id: 1, content: 'first unread'),
        ],
      ),
      list: const MessageList(chatUUID: 'chat-1'),
    );
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump();
    }

    expect(
      find.text(lookupAppL10n(const Locale('en')).unreadMessages),
      findsOneWidget,
    );
  });
}
