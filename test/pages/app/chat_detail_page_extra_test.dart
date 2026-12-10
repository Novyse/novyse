import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/share/incoming_share_store.dart';
import 'package:novyse/core/stores/chat_draft_store.dart';
import 'package:novyse/core/stores/chat_list_store.dart';
import 'package:novyse/core/stores/message_store.dart';
import 'package:novyse/core/stores/user_store.dart';
import 'package:novyse/pages/app/chat_detail_page.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_detail_search_app_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_selected_header.dart';
import 'package:novyse/ui/components/chat/sub/sub_list.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';
import 'package:novyse/ui/components/layout/pane_resizer.dart';

import '../../helpers/fake_gateway.dart';

class _StubMessages extends MessageListNotifier {
  static MessageListState Function(({String chatUUID, int subID})) seed = (_) =>
      const MessageListState();

  @override
  MessageListState build(({String chatUUID, int subID}) arg) => seed(arg);

  @override
  Future<void> init({int limit = 50}) async {}

  @override
  Future<void> loadMore({int limit = 50}) async {}
}

class _Users extends UserNotifier {
  _Users(this.state0);

  final UserStoreState state0;

  @override
  UserStoreState build() => state0;
}

ChatModel _chat(
  String uuid, {
  String type = 'GROUP',
  List<Map<String, dynamic>>? subs,
  List<Map<String, dynamic>>? members,
}) => ChatModel(
  uuid: uuid,
  name: 'Chat $uuid',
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
      ],
);

MessageModel _message(int id, {String content = 'hello world'}) => MessageModel(
  id: id,
  chatUUID: 'chat-1',
  userUUID: 'u2',
  content: content,
  createdAt: DateTime(2026, 1, 2, 10),
);

Future<(ProviderContainer, GoRouter)> _pump(
  WidgetTester tester, {
  Map<String, ChatModel> chats = const {},
  MessageListState Function(({String chatUUID, int subID}))? messages,
  UserStoreState users = const UserStoreState(localUserUUID: 'me'),
  Size size = const Size(900, 800),
  String location = '/chats/chat-1/0',
  void Function(ProviderContainer)? prepare,
}) async {
  _StubMessages.seed =
      messages ?? (_) => const MessageListState(historyLoaded: true);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      for (final entry in chats.entries)
        chatProvider(entry.key).overrideWithValue(entry.value),
      chatMessagesProvider.overrideWith(_StubMessages.new),
      userStoreProvider.overrideWith(() => _Users(users)),
    ],
  );
  addTearDown(container.dispose);
  prepare?.call(container);

  final router = GoRouter(
    initialLocation: location,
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
    UncontrolledProviderScope(
      container: container,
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
  return (container, router);
}

Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    SystemChannels.navigation.codec.encodeMethodCall(
      const MethodCall('popRoute'),
    ),
    (_) {},
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  tearDown(() => setApiGatewayForTesting(null));

  testWidgets('a pending incoming share fills the draft', (tester) async {
    final (container, _) = await _pump(
      tester,
      chats: {'chat-1': _chat('chat-1')},
      prepare: (container) => container
          .read(incomingShareProvider.notifier)
          .setPending(text: '  shared text  '),
    );

    expect(
      container.read(chatDraftProvider('chat-1')).newMessageText,
      'shared text',
    );
    expect(container.read(incomingShareProvider).isNotEmpty, isFalse);
  });

  testWidgets('search walks through the matches', (tester) async {
    await _pump(
      tester,
      chats: {'chat-1': _chat('chat-1')},
      messages: (_) => MessageListState(
        historyLoaded: true,
        messages: [
          _message(3, content: 'needle one'),
          _message(2, content: 'nothing'),
          _message(1, content: 'needle two'),
        ],
      ),
    );

    await tester.tap(find.byType(FloatingIconButton).at(1));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'needle');
    await tester.pump();

    final bar = tester.widget<ChatDetailSearchAppBar>(
      find.byType(ChatDetailSearchAppBar),
    );
    expect(bar.totalResults, 2);

    bar.onNext();
    await tester.pump();
    bar.onNext();
    await tester.pump();
    bar.onPrevious();
    await tester.pump();

    expect(find.byType(ChatDetailSearchAppBar), findsOneWidget);
  });

  testWidgets('a blank query does not jump anywhere', (tester) async {
    await _pump(
      tester,
      chats: {'chat-1': _chat('chat-1')},
      messages: (_) => MessageListState(
        historyLoaded: true,
        messages: [_message(1, content: 'needle')],
      ),
    );

    await tester.tap(find.byType(FloatingIconButton).at(1));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, '   ');
    await tester.pump();

    final bar = tester.widget<ChatDetailSearchAppBar>(
      find.byType(ChatDetailSearchAppBar),
    );
    expect(bar.totalResults, 0);

    bar.onNext();
    bar.onPrevious();
    await tester.pump();

    expect(find.byType(ChatDetailSearchAppBar), findsOneWidget);
  });

  testWidgets('system back closes the search', (tester) async {
    await _pump(tester, chats: {'chat-1': _chat('chat-1')});

    await tester.tap(find.byType(FloatingIconButton).at(1));
    await tester.pump();
    expect(find.byType(ChatDetailSearchAppBar), findsOneWidget);

    await _systemBack(tester);

    expect(find.byType(ChatDetailSearchAppBar), findsNothing);
  });

  testWidgets('the selection header replies and clears the selection', (
    tester,
  ) async {
    setApiGatewayForTesting(
      FakeGateway.always({'id': 1, 'chatEventID': 3, 'userUUID': 'me'}),
    );
    final (container, _) = await _pump(
      tester,
      chats: {'chat-1': _chat('chat-1')},
      messages: (_) => MessageListState(
        historyLoaded: true,
        messages: [_message(1, content: 'select me')],
      ),
    );

    final draft = container.read(chatDraftProvider('chat-1').notifier);
    draft.toggleSelectMessage(_message(1, content: 'select me'));
    await tester.pump();

    var header = tester.widget<ChatSelectedHeader>(
      find.byType(ChatSelectedHeader),
    );
    header.onReply!();
    await tester.pump();
    expect(container.read(chatDraftProvider('chat-1')).replyingTo, isNotEmpty);
    expect(
      container.read(chatDraftProvider('chat-1')).selectedMessages,
      isEmpty,
    );

    draft.toggleSelectMessage(_message(1, content: 'select me'));
    await tester.pump();
    header = tester.widget<ChatSelectedHeader>(find.byType(ChatSelectedHeader));
    header.onClose();
    await tester.pump();
    expect(
      container.read(chatDraftProvider('chat-1')).selectedMessages,
      isEmpty,
    );
  });

  testWidgets('switching chat resets the page state', (tester) async {
    final (_, router) = await _pump(
      tester,
      chats: {'chat-1': _chat('chat-1'), 'chat-2': _chat('chat-2')},
      messages: (arg) => MessageListState(
        historyLoaded: true,
        messages: [_message(1, content: 'in ${arg.chatUUID}')],
      ),
    );
    expect(find.text('Chat chat-1'), findsOneWidget);

    router.go('/chats/chat-2/0');
    await tester.pump();
    await tester.pump();

    expect(find.text('Chat chat-2'), findsOneWidget);
    expect(find.text('Chat chat-1'), findsNothing);
  });

  testWidgets('an unknown sub is replaced with zero', (tester) async {
    final (_, router) = await _pump(
      tester,
      chats: {'chat-1': _chat('chat-1')},
      location: '/chats/chat-1/7',
    );
    await tester.pump();

    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      '/chats/chat-1/0',
    );
  });

  testWidgets('a wide forum resizes the sub list', (tester) async {
    await _pump(
      tester,
      chats: {
        'chat-1': _chat(
          'chat-1',
          type: 'FORUM',
          subs: [
            {'id': 0, 'type': 'TEXT', 'name': 'General'},
            {'id': 1, 'type': 'TEXT', 'name': 'Random'},
          ],
        ),
      },
      size: const Size(1400, 900),
    );

    final before = tester.getSize(find.byType(SubList)).width;
    await tester.drag(find.byType(PaneResizer), const Offset(-40, 0));
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byType(SubList)).width, lessThan(before));
  });
}
