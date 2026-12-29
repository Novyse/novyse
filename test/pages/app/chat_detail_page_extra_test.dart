import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/share/incoming_share_store.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/pages/app/chat_detail_page.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/right_button_bottom_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_composer_panel.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_detail_search_app_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_selected_header.dart';
import 'package:novyse/ui/components/chat/message/message_reply.dart';
import 'package:novyse/ui/components/chat/message_list_jump_chip.dart';
import 'package:novyse/ui/components/chat/sub/sub_list.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';
import 'package:novyse/ui/components/huge_icon.dart';
import 'package:novyse/ui/components/layout/pane_resizer.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../helpers/fake_gateway.dart';

class _StubMessages extends MessageListNotifier {
  static MessageListState Function(({String chatUUID, int subID})) seed = (_) =>
      const MessageListState();
  static final List<String> jumps = [];

  @override
  MessageListState build(({String chatUUID, int subID}) arg) => seed(arg);

  @override
  Future<void> init({int? limit}) async {}

  @override
  Future<void> loadMore({int? limit}) async {}

  @override
  Future<bool> jumpTo(dynamic messageId) async {
    jumps.add(messageId.toString());
    return true;
  }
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
  List<MessageModel>? databaseMessages,
  UserStoreState users = const UserStoreState(localUserUUID: 'me'),
  Size size = const Size(900, 800),
  String location = '/chats/chat-1/0',
  void Function(ProviderContainer)? prepare,
}) async {
  _StubMessages.seed =
      messages ?? (_) => const MessageListState(historyLoaded: true);
  _StubMessages.jumps.clear();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final overrides = [
    for (final entry in chats.entries)
      chatProvider(entry.key).overrideWithValue(entry.value),
    chatMessagesProvider.overrideWith(_StubMessages.new),
    userStoreProvider.overrideWith(() => _Users(users)),
  ];
  if (databaseMessages != null) {
    final db = AppDatabase.instance;
    await tester.runAsync(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await db.initialize(inMemory: true);
      await db.user.add({'uuid': 'u2', 'name': 'Alice', 'handle': 'alice'});
      await db.chat.add({
        'uuid': 'chat-1',
        'name': 'Chat chat-1',
        'type': 'GROUP',
      });
      for (final message in databaseMessages) {
        await db.message.add(message.toMap());
      }
    });
    addTearDown(() async {
      if (db.isOpen) await db.close();
    });
    overrides.add(databaseProvider.overrideWithValue(db));
  }

  final container = ProviderContainer(overrides: overrides);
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
    final seeded = [
      _message(3, content: 'needle one'),
      _message(2, content: 'nothing'),
      _message(1, content: 'needle two'),
    ];
    await _pump(
      tester,
      chats: {'chat-1': _chat('chat-1')},
      messages: (_) => MessageListState(historyLoaded: true, messages: seeded),
      databaseMessages: seeded,
    );

    await tester.tap(find.byType(FloatingIconButton).at(1));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'needle');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    final bar = tester.widget<ChatDetailSearchAppBar>(
      find.byType(ChatDetailSearchAppBar),
    );
    expect(bar.totalResults, 2);
    expect(_StubMessages.jumps, ['3']);

    bar.onNext();
    await tester.pumpAndSettle();
    bar.onNext();
    await tester.pumpAndSettle();
    bar.onPrevious();
    await tester.pumpAndSettle();

    expect(_StubMessages.jumps, ['3', '1', '3', '1']);
    expect(find.byType(ChatDetailSearchAppBar), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('search finds a message outside the loaded window', (
    tester,
  ) async {
    final seeded = [
      _message(50, content: 'latest'),
      _message(40, content: 'loaded'),
      _message(5, content: 'needle deep in history'),
    ];
    await _pump(
      tester,
      chats: {'chat-1': _chat('chat-1')},
      messages: (_) => MessageListState(
        historyLoaded: true,
        messages: seeded.take(2).toList(),
      ),
      databaseMessages: seeded,
    );

    await tester.tap(find.byType(FloatingIconButton).at(1));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'needle');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    final bar = tester.widget<ChatDetailSearchAppBar>(
      find.byType(ChatDetailSearchAppBar),
    );
    expect(bar.totalResults, 1);
    expect(_StubMessages.jumps, ['5']);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('search arrows scroll to a loaded off-screen match', (
    tester,
  ) async {
    final seeded = [
      for (var i = 80; i >= 1; i--)
        _message(i, content: i % 10 == 0 ? 'needle $i' : 'message $i'),
    ];
    await _pump(
      tester,
      chats: {'chat-1': _chat('chat-1')},
      messages: (_) => MessageListState(historyLoaded: true, messages: seeded),
      databaseMessages: seeded,
    );

    await tester.tap(find.byType(FloatingIconButton).at(1));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'needle');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(_StubMessages.jumps, ['80']);

    final bar = tester.widget<ChatDetailSearchAppBar>(
      find.byType(ChatDetailSearchAppBar),
    );
    expect(bar.totalResults, 8);
    final listRect = tester.getRect(find.byType(ListView));
    expect(
      tester.getRect(find.text('needle 80')).bottom,
      lessThanOrEqualTo(listRect.bottom),
    );

    final downArrow = find.byWidgetPredicate(
      (w) =>
          w is FloatingIconButton &&
          w.icon is AppHugeIcon &&
          (w.icon as AppHugeIcon).icon == HugeIcons.strokeRoundedArrowDown01,
    );
    await tester.tap(downArrow);
    await tester.pumpAndSettle();
    expect(_StubMessages.jumps, ['80', '70']);
    final targetRect = tester.getRect(find.text('needle 70'));
    expect(targetRect.top, greaterThanOrEqualTo(listRect.top));
    expect(targetRect.bottom, lessThanOrEqualTo(listRect.bottom));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('search counter shows the exact total beyond 200 results', (
    tester,
  ) async {
    final seeded = [
      for (var i = 205; i >= 1; i--) _message(i, content: 'needle $i'),
    ];
    await _pump(
      tester,
      chats: {'chat-1': _chat('chat-1')},
      messages: (_) => MessageListState(historyLoaded: true, messages: seeded),
      databaseMessages: seeded,
    );

    await tester.tap(find.byType(FloatingIconButton).at(1));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'needle');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    final bar = tester.widget<ChatDetailSearchAppBar>(
      find.byType(ChatDetailSearchAppBar),
    );
    expect(bar.totalResults, 205);
    expect(find.text('1/205'), findsOneWidget);
    expect(_StubMessages.jumps, ['205']);

    final downArrow = find.byWidgetPredicate(
      (w) =>
          w is FloatingIconButton &&
          w.icon is AppHugeIcon &&
          (w.icon as AppHugeIcon).icon == HugeIcons.strokeRoundedArrowDown01,
    );
    await tester.tap(downArrow);
    await tester.pumpAndSettle();

    expect(find.text('2/205'), findsOneWidget);
    expect(_StubMessages.jumps, ['205', '204']);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('tapping a reply preview jumps inside the chat detail', (
    tester,
  ) async {
    final messages = [
      for (var i = 80; i >= 1; i--)
        _message(i, content: i % 10 == 0 ? 'needle $i' : 'message $i'),
    ];
    messages[0] = MessageModel(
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
      chats: {'chat-1': _chat('chat-1')},
      messages: (_) =>
          MessageListState(historyLoaded: true, messages: messages),
    );

    expect(find.byType(MessageReply), findsOneWidget);
    await tester.tap(find.byType(MessageReply));
    await tester.pumpAndSettle();
    expect(_StubMessages.jumps, ['70']);
    final listRect = tester.getRect(find.byType(ListView));
    final targetRect = tester.getRect(find.text('needle 70'));
    expect(targetRect.top, greaterThanOrEqualTo(listRect.top));
    expect(targetRect.bottom, lessThanOrEqualTo(listRect.bottom));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets(
    'the bottom arrow matches the composer mic button and sits just above the bar',
    (tester) async {
      await _pump(
        tester,
        chats: {'chat-1': _chat('chat-1', type: 'DM')},
        messages: (_) => MessageListState(
          historyLoaded: true,
          messages: [
            for (var i = 30; i >= 1; i--) _message(i, content: 'message $i'),
          ],
        ),
      );
      tester.widget<ListView>(find.byType(ListView)).controller!.jumpTo(300);
      await tester.pumpAndSettle();
      final button = find.byType(MessageListScrollToBottomButton);
      final mic = find.byType(RightButtonBottomBar);
      final composer = find.byType(ChatComposerPanel);
      expect(button, findsOneWidget);
      expect(mic, findsOneWidget);

      final buttonRect = tester.getRect(button);
      final micRect = tester.getRect(mic);
      final composerRect = tester.getRect(composer);
      // Same 48x48 circle and right edge as the composer's mic/send button.
      expect(buttonRect.size, micRect.size);
      expect(buttonRect.right, micRect.right);
      // Just above the composer pill (8 px gap).
      expect(buttonRect.bottom, closeTo(micRect.top - 8, 0.5));
      // The composer reports its real height, so the list bottom inset is tight.
      final padding = tester
          .widget<ListView>(find.byType(ListView))
          .padding!
          .resolve(TextDirection.ltr);
      expect(padding.bottom, closeTo(composerRect.height + 12, 0.5));
    },
  );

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
