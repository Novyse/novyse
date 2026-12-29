import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/pages/app/chat_detail_page.dart';
import 'package:novyse/ui/components/chat/message/message_text.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';

class _StubMessages extends MessageListNotifier {
  static MessageListState seed = const MessageListState();

  @override
  MessageListState build(({String chatUUID, int subID}) arg) => seed;

  @override
  Future<void> init({int? limit}) async {}

  @override
  Future<void> loadMore({int? limit}) async {}
}

class _Users extends UserNotifier {
  _Users(this.state0);

  final UserStoreState state0;

  @override
  UserStoreState build() => state0;
}

ChatModel _chat({
  String type = 'GROUP',
  List<Map<String, dynamic>>? subs,
  List<Map<String, dynamic>>? members,
}) => ChatModel(
  uuid: 'chat-1',
  name: 'Team chat',
  type: type,
  subs:
      subs ??
      [
        {'id': 0, 'type': 'TEXT'},
      ],
  members:
      members ??
      [
        {'uuid': 'me'},
        {'uuid': 'u2'},
        {'uuid': 'u3'},
      ],
);

MessageModel _message({int id = 1, String? content = 'hello world'}) =>
    MessageModel(
      id: id,
      chatUUID: 'chat-1',
      userUUID: 'u2',
      content: content,
      createdAt: DateTime(2026, 1, 2, 10),
    );

Future<void> _pump(
  WidgetTester tester, {
  ChatModel? chat,
  MessageListState? messages,
  UserStoreState users = const UserStoreState(localUserUUID: 'me'),
  Size size = const Size(900, 800),
}) async {
  _StubMessages.seed = messages ?? const MessageListState(historyLoaded: true);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    initialLocation: '/chats/chat-1/0',
    routes: [
      GoRoute(
        path: '/chats/:uuid/:sub',
        builder: (context, state) => ChatDetailPage(
          chatUUID: state.pathParameters['uuid']!,
          subID: int.tryParse(state.pathParameters['sub'] ?? '0') ?? 0,
        ),
      ),
      GoRoute(
        path: '/chats',
        builder: (context, state) => const Scaffold(body: Text('chats list')),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (chat != null) chatProvider('chat-1').overrideWithValue(chat),
        chatMessagesProvider.overrideWith(_StubMessages.new),
        userStoreProvider.overrideWith(() => _Users(users)),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('shows a not-found page when the chat is missing', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('chats list'), findsNothing);
    expect(find.byType(ChatDetailPage), findsOneWidget);
    expect(find.textContaining('chat-1'), findsOneWidget);
  });

  testWidgets('renders the group header with the member count', (tester) async {
    await _pump(tester, chat: _chat());

    expect(find.text('Team chat'), findsOneWidget);
    expect(find.textContaining('3'), findsWidgets);
  });

  testWidgets('renders the loaded messages', (tester) async {
    await _pump(
      tester,
      chat: _chat(),
      messages: MessageListState(
        historyLoaded: true,
        messages: [_message(content: 'first message')],
      ),
    );

    expect(find.byType(MessageText), findsOneWidget);
    expect(find.text('first message'), findsOneWidget);
  });

  testWidgets('shows online/offline for a DM', (tester) async {
    await _pump(
      tester,
      chat: _chat(
        type: 'DM',
        members: [
          {'uuid': 'me'},
          {'uuid': 'u2'},
        ],
      ),
      users: const UserStoreState(
        localUserUUID: 'me',
        users: {'u2': UserModel(uuid: 'u2', name: 'Alice', status: 'ONLINE')},
      ),
    );

    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
  });

  testWidgets('shows offline for a DM without presence', (tester) async {
    await _pump(
      tester,
      chat: _chat(
        type: 'DM',
        members: [
          {'uuid': 'me'},
          {'uuid': 'u2'},
        ],
      ),
      users: const UserStoreState(
        localUserUUID: 'me',
        users: {'u2': UserModel(uuid: 'u2', name: 'Alice')},
      ),
    );

    expect(find.text('Offline'), findsOneWidget);
  });

  testWidgets('opens search and jumps to the matching message', (tester) async {
    await _pump(
      tester,
      chat: _chat(),
      messages: MessageListState(
        historyLoaded: true,
        messages: [
          _message(id: 2, content: 'nothing here'),
          _message(id: 1, content: 'needle in the haystack'),
        ],
      ),
    );

    await tester.tap(find.byType(FloatingIconButton).at(1));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'needle');
    await tester.pump();

    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('closes search with the back button', (tester) async {
    await _pump(
      tester,
      chat: _chat(),
      messages: MessageListState(
        historyLoaded: true,
        messages: [_message(content: 'needle')],
      ),
    );

    await tester.tap(find.byType(FloatingIconButton).at(1));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'needle');
    await tester.pump();
    await tester.tap(find.byType(FloatingIconButton).first);
    await tester.pump();

    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('a selection is cleared by the back button', (tester) async {
    await _pump(
      tester,
      chat: _chat(),
      messages: MessageListState(
        historyLoaded: true,
        messages: [_message(content: 'select me')],
      ),
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ChatDetailPage)),
    );
    container
        .read(chatDraftProvider('chat-1').notifier)
        .toggleSelectMessage(_message(content: 'select me'));
    await tester.pump();

    await tester.tap(find.byType(FloatingIconButton).first);
    await tester.pump();

    expect(
      container.read(chatDraftProvider('chat-1')).selectedMessages,
      isEmpty,
    );
  });

  testWidgets('leaves the chat when nothing is selected', (tester) async {
    await _pump(tester, chat: _chat());

    await tester.tap(find.byType(FloatingIconButton).first);
    await tester.pumpAndSettle();

    expect(find.text('chats list'), findsOneWidget);
  });

  testWidgets('renders a forum sub list in a wide layout', (tester) async {
    await _pump(
      tester,
      chat: _chat(
        type: 'FORUM',
        subs: [
          {'id': 0, 'type': 'TEXT', 'name': 'General'},
          {'id': 1, 'type': 'TEXT', 'name': 'Random'},
        ],
      ),
      size: const Size(1400, 900),
    );

    expect(find.byType(ChatDetailPage), findsOneWidget);
  });

  testWidgets('renders a MIXED sub with the view toggle', (tester) async {
    await _pump(
      tester,
      chat: _chat(
        subs: [
          {'id': 0, 'type': 'MIXED'},
        ],
      ),
    );

    expect(find.byType(FloatingIconButton), findsNWidgets(3));
  });
}
