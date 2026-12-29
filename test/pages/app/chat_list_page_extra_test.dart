import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/chat_search_service.dart';
import 'package:novyse/core/chat/chat_service.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/chat/active_chat_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/pages/app/chat_list_page.dart';
import 'package:novyse/ui/components/chat/chat_list/chat_list_view.dart';
import 'package:novyse/ui/components/chat/chat_list/chat_search_results.dart';
import 'package:novyse/ui/components/chat/create_chat_modal.dart';
import 'package:novyse/ui/components/chat/join_or_create_chat_modal.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../helpers/fake_gateway.dart';
import '../../helpers/fake_http.dart';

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

class _SearchService extends ChatSearchService {
  _SearchService(this.result) : super(FakeGateway.always(null));

  final Future<List<ChatModel>> Function() result;

  @override
  Future<List<ChatModel>> searchAll(String query, AppLocalizations l10n) =>
      result();
}

ChatModel _chat(
  String uuid,
  String name, {
  String type = 'GROUP',
  int? pinPosition,
}) => ChatModel(
  uuid: uuid,
  name: name,
  type: type,
  pinPosition: pinPosition,
  members: const [],
  subs: const [
    {'id': 0, 'type': 'TEXT'},
  ],
);

Future<(ProviderContainer, GoRouter)> _pump(
  WidgetTester tester, {
  required ChatListState state,
  List<Override> overrides = const [],
}) async {
  _Chats.seed = state;
  _Chats.calls.clear();

  final container = ProviderContainer(
    overrides: [
      chatListProvider.overrideWith(_Chats.new),
      userStoreProvider.overrideWith(
        () => _Users(const UserStoreState(localUserUUID: 'me')),
      ),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);

  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, s) => const ChatListPage()),
      GoRoute(
        path: '/chats/:uuid/:sub',
        builder: (context, s) =>
            Scaffold(body: Text('chat ${s.pathParameters['uuid']}')),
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

Future<void> _secondaryTap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder, buttons: kSecondaryButton);
  await tester.pumpAndSettle();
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

Future<void> _openSearch(WidgetTester tester) async {
  await tester.tap(find.byType(FloatingIconButton).first);
  await tester.pump();
}

void main() {
  testWidgets('the context menu pins an unpinned chat', (tester) async {
    await _pump(tester, state: ChatListState(chats: [_chat('c1', 'Alpha')]));

    await _secondaryTap(tester, find.text('Alpha'));
    await tester.tap(find.text('Pin').last);
    await tester.pump();

    expect(_Chats.calls, contains('pin:c1'));
  });

  testWidgets('the context menu unpins a pinned chat', (tester) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha', pinPosition: 0)]),
    );

    await _secondaryTap(tester, find.text('Alpha'));
    await tester.tap(find.text('Unpin').last);
    await tester.pump();

    expect(_Chats.calls, contains('unpin:c1'));
  });

  testWidgets('clearing the query drops the search results', (tester) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha team')]),
    );

    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byType(ChatSearchResults), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    expect(find.byType(ChatSearchResults), findsNothing);
    expect(find.text('Alpha team'), findsWidgets);
  });

  testWidgets('system back closes the search', (tester) async {
    await _pump(tester, state: ChatListState(chats: [_chat('c1', 'Alpha')]));
    await _openSearch(tester);
    expect(find.byType(TextField), findsOneWidget);

    await _systemBack(tester);

    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('system back leaves the selection', (tester) async {
    await _pump(tester, state: ChatListState(chats: [_chat('c1', 'Alpha')]));
    await tester.longPress(find.text('Alpha'));
    await tester.pump();
    expect(find.byTooltip('Pin'), findsOneWidget);

    await _systemBack(tester);

    expect(find.byTooltip('Pin'), findsNothing);
  });

  testWidgets('reordering a pinned chat clamps the destination', (
    tester,
  ) async {
    await _pump(
      tester,
      state: ChatListState(
        chats: [
          _chat('c1', 'Alpha', pinPosition: 0),
          _chat('c2', 'Beta', pinPosition: 1),
          _chat('c3', 'Gamma'),
        ],
      ),
    );

    final view = tester.widget<ChatListView>(find.byType(ChatListView));

    view.onReorderPinned!(0, 5);
    await tester.pump();
    expect(_Chats.calls, contains('move:c1:1'));

    _Chats.calls.clear();
    view.onReorderPinned!(1, 0);
    await tester.pump();
    expect(_Chats.calls, contains('move:c2:0'));

    _Chats.calls.clear();
    view.onReorderPinned!(2, 0);
    view.onReorderPinned!(9, 0);
    view.onReorderPinned!(0, 0);
    await tester.pump();
    expect(_Chats.calls, isEmpty);
  });

  testWidgets('a message result opens the chat and jumps to it', (
    tester,
  ) async {
    final (container, _) = await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha team')]),
    );

    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    final results = tester.widget<ChatSearchResults>(
      find.byType(ChatSearchResults),
    );
    results.onOpenMessage({'chatUUID': 'c2', 'subID': '2', 'id': 77});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('chat c2'), findsOneWidget);
    final active = container.read(activeChatProvider);
    expect(active.selectedChatUUID, 'c2');
    expect(active.selectedSub, 2);
    expect(active.scrollToMessageID, '77');
  });

  testWidgets('a message result without a chat is ignored', (tester) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha team')]),
    );

    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    final results = tester.widget<ChatSearchResults>(
      find.byType(ChatSearchResults),
    );
    results.onOpenMessage({'id': 1});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(ChatListPage), findsOneWidget);
  });

  testWidgets('joining a remote chat refreshes the search and opens it', (
    tester,
  ) async {
    final gateway = FakeGateway(
      FakeHttp.replying(
        (options) => envelope(
          success: true,
          data: {
            'chat': {
              'uuid': 'remote-1',
              'name': 'Remote',
              'type': 'GROUP',
              'handle': 'remote',
            },
            'users': <dynamic>[],
          },
        ),
      ),
    );
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha team')]),
      overrides: [chatServiceProvider.overrideWithValue(ChatService(gateway))],
    );

    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    final results = tester.widget<ChatSearchResults>(
      find.byType(ChatSearchResults),
    );
    results.onOpenChat(
      const ChatModel(
        uuid: 'remote-1',
        name: 'Remote',
        type: 'GROUP',
        handle: 'remote',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final l10n = lookupAppL10n(const Locale('en'));
    final action = find.text(l10n.joinCreateJoinGroup).last;
    await tester.ensureVisible(action);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(action);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('chat remote-1'), findsOneWidget);
    expect(gateway.http.requests.single.path, '/chat/join');
  });

  testWidgets('a narrow layout pushes the chat route', (tester) async {
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(tester, state: ChatListState(chats: [_chat('c1', 'Alpha')]));

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();

    expect(find.text('chat c1'), findsOneWidget);
  });

  testWidgets('opening the active chat reuses its selected sub', (tester) async {
    final (container, _) = await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha')]),
    );
    container
        .read(activeChatProvider.notifier)
        .setSelectedChatUUID('c1', subOverride: 0);
    await tester.pump();

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();

    expect(find.text('chat c1'), findsOneWidget);
  });

  testWidgets('a local search result opens the local chat', (tester) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha team')]),
    );

    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.tap(find.text('Alpha team').last);
    await tester.pumpAndSettle();

    expect(find.text('chat c1'), findsOneWidget);
  });

  testWidgets('the new chat menu entry opens the create modal', (tester) async {
    await _pump(tester, state: ChatListState(chats: [_chat('c1', 'Alpha')]));
    final l10n = lookupAppL10n(const Locale('en'));

    await tester.tap(find.byTooltip(l10n.more));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.newChat));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(CreateChatModal), findsOneWidget);
  });

  testWidgets('remote search results are shown after the query settles', (
    tester,
  ) async {
    await tester.runAsync(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await AppDatabase.instance.initialize(inMemory: true);
      await AppDatabase.instance.message.add({
        'id': 1,
        'chatUUID': 'c1',
        'subID': 0,
        'senderUUID': 'u2',
        'content': 'alpha message',
        'created_at': '2026-01-02T09:00:00Z',
      });
    });
    addTearDown(() async {
      if (AppDatabase.instance.isOpen) await AppDatabase.instance.close();
    });

    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha team')]),
      overrides: [
        chatSearchServiceProvider.overrideWithValue(
          _SearchService(
            () async => const [
              ChatModel(uuid: 'r1', name: 'Remote team', type: 'GROUP'),
            ],
          ),
        ),
      ],
    );
    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Remote team'), findsOneWidget);
  });

  testWidgets('a failing remote search keeps the local results', (
    tester,
  ) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha team')]),
      overrides: [
        chatSearchServiceProvider.overrideWithValue(
          _SearchService(() async => throw Exception('offline')),
        ),
      ],
    );
    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();

    expect(find.byType(ChatSearchResults), findsOneWidget);
    expect(find.text('Alpha team'), findsWidgets);
  });

  testWidgets('a remote chat asks to join or create', (tester) async {
    await _pump(
      tester,
      state: ChatListState(chats: [_chat('c1', 'Alpha team')]),
    );

    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    final results = tester.widget<ChatSearchResults>(
      find.byType(ChatSearchResults),
    );
    results.onOpenChat(
      const ChatModel(uuid: 'remote-1', name: 'Remote', type: 'GROUP'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(JoinOrCreateChatModal), findsOneWidget);
  });
}
