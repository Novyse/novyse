import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/pages/app/chat_list_page.dart';
import 'package:novyse/ui/components/chat/chat_list/chat_list_empty_view.dart';
import 'package:novyse/ui/components/chat/chat_list/chat_search_results.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';

class _Chats extends ChatListNotifier {
  static ChatListState seed = const ChatListState();
  static final calls = <String>[];

  @override
  ChatListState build() => seed;

  @override
  Future<void> init() async {}

  @override
  Future<void> pinChats(Iterable<String> chatUUIDs) async {
    calls.add('pin:${chatUUIDs.join(',')}');
  }

  @override
  Future<void> unpinChats(Iterable<String> chatUUIDs) async {
    calls.add('unpin:${chatUUIDs.join(',')}');
  }

  @override
  Future<void> movePinnedChat(String chatUUID, int position) async {
    calls.add('move:$chatUUID:$position');
  }

  @override
  void applyRead(String chatUUID, int subID, int messageID, int count) {}
}

class _Users extends UserNotifier {
  _Users(this.state0);

  final UserStoreState state0;

  @override
  UserStoreState build() => state0;
}

ChatModel _chat(
  String uuid,
  String name, {
  String type = 'GROUP',
  int? pinPosition,
  int unread = 0,
  List<Map<String, dynamic>>? members,
}) => ChatModel(
  uuid: uuid,
  name: name,
  type: type,
  pinPosition: pinPosition,
  unreadCount: unread,
  members: members ?? const [],
  subs: const [
    {'id': 0, 'type': 'TEXT'},
  ],
);

Future<void> _pump(
  WidgetTester tester, {
  required ChatListState state,
}) async {
  _Chats.seed = state;
  _Chats.calls.clear();
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, s) => const ChatListPage()),
      GoRoute(
        path: '/chats/:uuid/:sub',
        builder: (context, s) => Scaffold(
          body: Text('chat ${s.pathParameters['uuid']}'),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        chatListProvider.overrideWith(_Chats.new),
        userStoreProvider.overrideWith(
          () => _Users(const UserStoreState(localUserUUID: 'me')),
        ),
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
  testWidgets('shows the empty view without chats', (tester) async {
    await _pump(tester, state: const ChatListState());

    expect(find.byType(ChatListEmptyView), findsOneWidget);
  });

  testWidgets('shows a loader for the first load', (tester) async {
    await _pump(tester, state: const ChatListState(loading: true));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('lists the local chats', (tester) async {
    await _pump(
      tester,
      state: ChatListState(
        chats: [
          _chat('c1', 'Alpha'),
          _chat('c2', 'Beta'),
        ],
      ),
    );

    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsOneWidget);
  });

  testWidgets('opens a chat on tap', (tester) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha')]),
    );

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();

    expect(find.text('chat c1'), findsOneWidget);
  });

  testWidgets('opens the search field from the app bar', (tester) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha')]),
    );

    await tester.tap(find.byType(FloatingIconButton).first);
    await tester.pump();

    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('filters the local chats while searching', (tester) async {
    await _pump(
      tester,
      state: ChatListState(
        chats: [
          _chat('c1', 'Alpha team'),
          _chat('c2', 'Beta crew'),
        ],
      ),
    );

    await tester.tap(find.byType(FloatingIconButton).first);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    expect(find.byType(ChatSearchResults), findsOneWidget);
    expect(find.text('Alpha team'), findsWidgets);
    expect(find.text('Beta crew'), findsNothing);
  });

  testWidgets('a short query skips the remote search', (tester) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha')]),
    );

    await tester.tap(find.byType(FloatingIconButton).first);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'al');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    expect(find.byType(ChatSearchResults), findsOneWidget);
  });

  testWidgets('closes the search with the cancel button', (tester) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha')]),
    );

    await tester.tap(find.byType(FloatingIconButton).first);
    await tester.pump();
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pump();

    expect(find.byType(TextField), findsNothing);
    expect(find.text('Alpha'), findsOneWidget);
  });

  testWidgets('long press enters the selection mode', (tester) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha')]),
    );

    await tester.longPress(find.text('Alpha'));
    await tester.pump();

    expect(find.byTooltip('Pin'), findsOneWidget);
  });

  testWidgets('selecting and pinning calls the notifier', (tester) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha')]),
    );

    await tester.longPress(find.text('Alpha'));
    await tester.pump();
    await tester.tap(find.byTooltip('Pin'));
    await tester.pump();

    expect(_Chats.calls, contains('pin:c1'));
  });

  testWidgets('an all-pinned selection unpins', (tester) async {
    await _pump(
      tester,
      state: ChatListState(
        chats: [_chat('c1', 'Alpha', pinPosition: 0)],
      ),
    );

    await tester.longPress(find.text('Alpha'));
    await tester.pump();
    await tester.tap(find.byTooltip('Unpin'));
    await tester.pump();

    expect(_Chats.calls, contains('unpin:c1'));
  });

  testWidgets('the selection can be closed', (tester) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha')]),
    );

    await tester.longPress(find.text('Alpha'));
    await tester.pump();
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pump();

    expect(find.byTooltip('Pin'), findsNothing);
    expect(find.text('Alpha'), findsOneWidget);
  });

  testWidgets('a tap while selecting joins the selection instead of opening', (
    tester,
  ) async {
    await _pump(
      tester,
      state: ChatListState(
        chats: [
          _chat('c1', 'Alpha'),
          _chat('c2', 'Beta'),
        ],
      ),
    );

    await tester.longPress(find.text('Alpha'));
    await tester.pump();
    await tester.tap(find.text('Beta'));
    await tester.pump();

    expect(find.text('chat c2'), findsNothing);

    await tester.tap(find.byTooltip('Pin'));
    await tester.pump();

    expect(_Chats.calls, contains('pin:c1,c2'));
  });

  testWidgets('tapping a selected chat removes it from the selection', (
    tester,
  ) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha')]),
    );

    await tester.longPress(find.text('Alpha'));
    await tester.pump();
    await tester.tap(find.text('Alpha'));
    await tester.pump();

    expect(find.byTooltip('Pin'), findsNothing);
  });

  testWidgets('a second long press adds another chat to the selection', (
    tester,
  ) async {
    await _pump(
      tester,
      state: ChatListState(
        chats: [
          _chat('c1', 'Alpha'),
          _chat('c2', 'Beta'),
        ],
      ),
    );

    await tester.longPress(find.text('Alpha'));
    await tester.pump();
    await tester.longPress(find.text('Beta'));
    await tester.pump();

    await tester.tap(find.byTooltip('Pin'));
    await tester.pump();

    expect(_Chats.calls, contains('pin:c1,c2'));
  });

  testWidgets('a wide layout opens the chat in the detail panel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha')]),
    );

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();

    expect(find.text('chat c1'), findsOneWidget);
  });
}
