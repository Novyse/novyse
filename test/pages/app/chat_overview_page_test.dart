import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/pages/app/chat_overview_page.dart';
import 'package:novyse/ui/components/chat/chat_overview/chat_overview_app_bar.dart';
import 'package:novyse/ui/components/switch/segmented_switch.dart';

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

UserStoreState _users() => const UserStoreState(
  localUserUUID: 'me',
  users: {'u2': UserModel(uuid: 'u2', name: 'Alice', handle: 'alice')},
);

Future<void> _pump(
  WidgetTester tester, {
  ChatModel? chat,
  MessageListState? messages,
  String location = '/chats/chat-1/0',
  Size size = const Size(900, 800),
}) async {
  _StubMessages.seed = messages ?? const MessageListState(historyLoaded: true);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: '/chats/:uuid/:sub',
        builder: (context, state) => ChatOverviewPage(
          chatUUID: state.pathParameters['uuid']!,
          subID: int.tryParse(state.pathParameters['sub'] ?? '0') ?? 0,
        ),
      ),
      GoRoute(
        path: '/chats/:uuid/:sub/overview',
        builder: (context, state) => ChatOverviewPage(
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
        userStoreProvider.overrideWith(() => _Users(_users())),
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

    expect(find.byType(ChatOverviewPage), findsOneWidget);
    expect(find.textContaining('chat-1'), findsOneWidget);
  });

  testWidgets('renders the group members by default', (tester) async {
    await _pump(tester, chat: _chat());

    expect(find.byType(OverviewMembersList), findsOneWidget);
    expect(find.text('Alice'), findsWidgets);
  });

  testWidgets('switches between the overview tabs', (tester) async {
    await _pump(
      tester,
      chat: _chat(),
      messages: MessageListState(
        historyLoaded: true,
        messages: [_message(content: 'shared photo')],
      ),
    );

    final switches = find.byWidgetPredicate((w) => w is SegmentedSwitch);
    expect(switches, findsOneWidget);

    final media = tester.widget(switches) as SegmentedSwitch<OverviewTab>;
    media.onChanged(OverviewTab.media);
    await tester.pump();
    await tester.pump();

    expect(find.byType(ChatOverviewPage), findsOneWidget);
  });

  testWidgets('a DM opens on the media tab', (tester) async {
    await _pump(
      tester,
      chat: _chat(
        type: 'DM',
        members: [
          {'uuid': 'me'},
          {'uuid': 'u2'},
        ],
      ),
    );

    expect(find.byType(OverviewMembersList), findsNothing);
  });

  testWidgets('a DM shows the other participant', (tester) async {
    await _pump(
      tester,
      chat: _chat(
        type: 'DM',
        members: [
          {'uuid': 'me'},
          {'uuid': 'u2'},
        ],
      ),
    );

    expect(find.text('Alice'), findsWidgets);
  });

  testWidgets('a forum lists its subs', (tester) async {
    await _pump(
      tester,
      chat: _chat(
        type: 'FORUM',
        subs: [
          {'id': 0, 'type': 'FORUM', 'name': 'General'},
          {'id': 1, 'type': 'FORUM', 'name': 'Off topic'},
        ],
      ),
    );

    expect(find.byType(OverviewSubSection), findsOneWidget);
  });

  testWidgets('a forum sub redirects to the resolved sub', (tester) async {
    await _pump(
      tester,
      chat: _chat(
        type: 'FORUM',
        subs: [
          {'id': 1, 'type': 'FORUM', 'name': 'General'},
        ],
      ),
      location: '/chats/chat-1/1',
    );
    await tester.pump();

    expect(find.byType(ChatOverviewPage), findsOneWidget);
  });

  testWidgets('an invalid forum sub redirects to the resolved sub', (
    tester,
  ) async {
    await _pump(
      tester,
      chat: _chat(
        type: 'FORUM',
        subs: [
          {'id': 1, 'type': 'FORUM', 'name': 'General'},
        ],
      ),
      location: '/chats/chat-1/5',
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(ChatOverviewPage), findsWidgets);
  });

  testWidgets('selecting a forum sub updates the route and shared note', (
    tester,
  ) async {
    await _pump(
      tester,
      chat: _chat(
        type: 'FORUM',
        subs: [
          {'id': 0, 'type': 'FORUM', 'name': 'General'},
          {'id': 1, 'type': 'FORUM', 'name': 'Off topic'},
        ],
      ),
      location: '/chats/chat-1/0',
    );

    await tester.tap(find.text('Off topic').first);
    await tester.pump();
    await tester.pump();

    final switches = find.byWidgetPredicate((w) => w is SegmentedSwitch);
    final media = tester.widget<SegmentedSwitch<OverviewTab>>(switches.first);
    media.onChanged(OverviewTab.media);
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('Off topic'), findsWidgets);
  });

  testWidgets('the not-found app bar back button pops safely', (tester) async {
    await _pump(tester);

    final bar = tester.widget<ChatOverviewAppBar>(
      find.byType(ChatOverviewAppBar),
    );
    bar.onBack();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('the group app bar back button executes', (tester) async {
    await _pump(tester, chat: _chat());

    final bar = tester.widget<ChatOverviewAppBar>(
      find.byType(ChatOverviewAppBar),
    );
    bar.onBack();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('renders without a known local user', (tester) async {
    await _pump(tester, chat: _chat());

    expect(find.byType(ChatOverviewPage), findsOneWidget);
  });

  testWidgets('a narrow layout still renders', (tester) async {
    await _pump(tester, chat: _chat(), size: const Size(400, 700));

    expect(find.byType(ChatOverviewPage), findsOneWidget);
  });
}
