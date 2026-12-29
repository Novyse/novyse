import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/avatar/avatar.dart';
import 'package:novyse/ui/components/chat/chat_list_item.dart';
import 'package:novyse/ui/components/huge_icon.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
  });
  testWidgets(
    'ChatListItem renders Saved Messages for DM with only local user',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final userNotifier = container.read(userStoreProvider.notifier);
      userNotifier.state = const UserStoreState(
        localUserUUID: 'user-local',
        users: {
          'user-local': UserModel(
            uuid: 'user-local',
            name: 'Mario',
            surname: 'Rossi',
            status: 'ONLINE',
          ),
        },
      );

      const chat = ChatModel(
        uuid: 'chat-saved',
        name: '',
        type: 'DM',
        members: [
          {'uuid': 'user-local', 'role': 'OWNER'},
        ],
        lastMessage: {
          'content': 'Note personali',
          'createdAt': '2026-08-31T12:00:00.000Z',
        },
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('it'),
            home: Scaffold(body: ChatListItem(chat: chat)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Messaggi salvati'), findsOneWidget);
      expect(find.textContaining('Note personali'), findsOneWidget);
    },
  );

  testWidgets('ChatListItem resolves other user name in DM', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final userNotifier = container.read(userStoreProvider.notifier);
    userNotifier.state = const UserStoreState(
      localUserUUID: 'user-local',
      users: {
        'user-local': UserModel(uuid: 'user-local', name: 'Mario'),
        'user-alice': UserModel(
          uuid: 'user-alice',
          name: 'Alice',
          handle: 'alice_w',
          status: 'ONLINE',
        ),
      },
    );

    const chat = ChatModel(
      uuid: 'chat-dm-alice',
      name: '',
      type: 'DM',
      members: [
        {'uuid': 'user-local'},
        {'uuid': 'user-alice'},
      ],
      lastMessage: {
        'content': 'Ci vediamo dopo!',
        'senderUUID': 'user-alice',
        'createdAt': '2026-08-31T12:00:00.000Z',
      },
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: localizationsDelegates,
          supportedLocales: supportedLocales,
          locale: Locale('en'),
          home: Scaffold(body: ChatListItem(chat: chat)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Alice'), findsOneWidget);
    expect(find.textContaining('Ci vediamo dopo!'), findsOneWidget);
    expect(tester.widget<Avatar>(find.byType(Avatar)).seedKey, 'user-alice');
  });

  testWidgets(
    'ChatListItem formats attachment via messageFormat and displays group name',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final userNotifier = container.read(userStoreProvider.notifier);
      userNotifier.state = const UserStoreState(
        localUserUUID: 'user-local',
        users: {'user-bob': UserModel(uuid: 'user-bob', name: 'Bob')},
      );

      const chat = ChatModel(
        uuid: 'chat-group',
        name: 'Flutter Developers',
        type: 'GROUP',
        members: [
          {'uuid': 'user-local'},
          {'uuid': 'user-bob'},
        ],
        lastMessage: {
          'type': 'message',
          'content': '',
          'senderUUID': 'user-bob',
          'files': [
            {'name': 'screenshot.png', 'mimeType': 'image/png'},
          ],
          'createdAt': '2026-08-31T12:00:00.000Z',
        },
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('it'),
            home: Scaffold(body: ChatListItem(chat: chat)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Flutter Developers'), findsOneWidget);
      expect(find.textContaining('Bob:'), findsOneWidget);
      expect(find.textContaining('📷 Foto'), findsOneWidget);
    },
  );

  testWidgets(
    'ChatListItem does not show online indicator badge for GROUP even if members are online',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final userNotifier = container.read(userStoreProvider.notifier);
      userNotifier.state = const UserStoreState(
        localUserUUID: 'user-local',
        users: {
          'user-local': UserModel(uuid: 'user-local', name: 'Mario'),
          'user-bob': UserModel(
            uuid: 'user-bob',
            name: 'Bob',
            status: 'ONLINE',
          ),
        },
      );

      const chat = ChatModel(
        uuid: 'chat-group-online-member',
        name: 'Novyse Team',
        type: 'GROUP',
        members: [
          {'uuid': 'user-local'},
          {'uuid': 'user-bob'},
        ],
        lastMessage: {
          'content': 'Hello team',
          'createdAt': '2026-08-31T12:00:00.000Z',
        },
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('it'),
            home: Scaffold(body: ChatListItem(chat: chat)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final indicatorFinder = find.byWidgetPredicate((widget) {
        if (widget is Container && widget.decoration is BoxDecoration) {
          final decoration = widget.decoration as BoxDecoration;
          return decoration.shape == BoxShape.circle &&
              decoration.color == const Color(0xFF10B981); // AppColors.success
        }
        return false;
      });

      expect(indicatorFinder, findsNothing);
    },
  );

  testWidgets('ChatListItem displays draft with red prefix when present', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final userNotifier = container.read(userStoreProvider.notifier);
    userNotifier.state = const UserStoreState(
      localUserUUID: 'user-local',
      users: {},
    );

    final draftNotifier = container.read(
      chatDraftProvider('chat-with-draft').notifier,
    );
    draftNotifier.setText('Bozza di messaggio non inviato');

    const chat = ChatModel(
      uuid: 'chat-with-draft',
      name: 'General Discussion',
      type: 'GROUP',
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: localizationsDelegates,
          supportedLocales: supportedLocales,
          locale: Locale('it'),
          home: Scaffold(body: ChatListItem(chat: chat)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Bozza:'), findsOneWidget);
    expect(
      find.textContaining('Bozza di messaggio non inviato'),
      findsOneWidget,
    );
  });

  testWidgets('ChatListItem renders Markdown in last message preview', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final userNotifier = container.read(userStoreProvider.notifier);
    userNotifier.state = const UserStoreState(
      localUserUUID: 'user-local',
      users: {},
    );

    const chat = ChatModel(
      uuid: 'chat-md-test',
      name: 'Markdown Group',
      type: 'GROUP',
      lastMessage: {
        'content': '**Importante**: guarda questo `codice`!',
        'createdAt': '2026-08-31T12:00:00.000Z',
      },
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: localizationsDelegates,
          supportedLocales: supportedLocales,
          locale: Locale('it'),
          home: Scaffold(body: ChatListItem(chat: chat)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Markdown Group'), findsOneWidget);
    expect(find.textContaining('Importante'), findsOneWidget);
  });

  testWidgets('ChatListItem renders clock icon when lastMessage isPending', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final userNotifier = container.read(userStoreProvider.notifier);
    userNotifier.state = const UserStoreState(
      localUserUUID: 'user-local',
      users: {},
    );

    const chat = ChatModel(
      uuid: 'chat-pending-test',
      name: 'Pending Group',
      type: 'GROUP',
      lastMessage: {
        'content': 'Messaggio in invio...',
        'createdAt': '2026-08-31T12:00:00.000Z',
        'status': 'PENDING_SEND',
      },
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: localizationsDelegates,
          supportedLocales: supportedLocales,
          locale: Locale('it'),
          home: Scaffold(body: ChatListItem(chat: chat)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pending Group'), findsOneWidget);
    expect(find.textContaining('Messaggio in invio...'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is AppHugeIcon && w.icon == HugeIcons.strokeRoundedClock01,
      ),
      findsOneWidget,
    );
  });

  testWidgets('ChatListItem falls back to Forum label for empty FORUM name', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final userNotifier = container.read(userStoreProvider.notifier);
    userNotifier.state = const UserStoreState(
      localUserUUID: 'user-local',
      users: {},
    );

    const chat = ChatModel(
      uuid: 'chat-forum-empty',
      name: '',
      type: 'FORUM',
      members: [
        {'uuid': 'user-local'},
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: localizationsDelegates,
          supportedLocales: supportedLocales,
          locale: Locale('en'),
          home: Scaffold(body: ChatListItem(chat: chat)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Forum'), findsOneWidget);
    expect(find.text('Group'), findsNothing);
  });

  testWidgets('ChatListItem falls back to the handle for a nameless DM user', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(userStoreProvider.notifier).state = const UserStoreState(
      localUserUUID: 'user-local',
      users: {
        'user-local': UserModel(uuid: 'user-local', name: 'Local'),
        'user-handle': UserModel(
          uuid: 'user-handle',
          name: '',
          handle: 'alice_w',
        ),
      },
    );

    const chat = ChatModel(
      uuid: 'chat-dm-handle',
      name: '',
      type: 'DM',
      members: [
        {'uuid': 'user-local'},
        {'uuid': 'user-handle'},
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: localizationsDelegates,
          supportedLocales: supportedLocales,
          locale: Locale('en'),
          home: Scaffold(body: ChatListItem(chat: chat)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('@alice_w'), findsOneWidget);
  });

  testWidgets('ChatListItem uses the group handle and group type fallbacks', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(userStoreProvider.notifier).state =
        const UserStoreState(localUserUUID: 'user-local', users: {});

    Future<void> show(ChatModel chat) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(body: ChatListItem(chat: chat)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(
      const ChatModel(uuid: 'c-handle', name: '', type: 'GROUP', handle: 'team'),
    );
    expect(find.text('@team'), findsOneWidget);

    await show(const ChatModel(uuid: 'c-group', name: '', type: 'GROUP'));
    expect(find.text('Group'), findsOneWidget);

    await show(const ChatModel(uuid: 'c-channel', name: '', type: 'CHANNEL'));
    expect(find.text('Channel'), findsOneWidget);
  });

  testWidgets('ChatListItem formats today, yesterday and older timestamps', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(userStoreProvider.notifier).state =
        const UserStoreState(localUserUUID: 'user-local', users: {});

    Future<void> show(DateTime at) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(
              body: ChatListItem(
                chat: ChatModel(
                  uuid: 'c-time',
                  name: 'Time Team',
                  type: 'GROUP',
                  lastMessage: {
                    'content': 'hello',
                    'createdAt': at.toUtc().toIso8601String(),
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final now = DateTime.now();
    await show(now);
    expect(
      find.text(
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
      ),
      findsOneWidget,
    );

    final yesterday = DateTime(now.year, now.month, now.day, 12)
        .subtract(const Duration(days: 1));
    await show(yesterday);
    expect(find.text('Yesterday'), findsOneWidget);

    final threeDaysAgo = DateTime(now.year, now.month, now.day, 12)
        .subtract(const Duration(days: 3));
    await show(threeDaysAgo);
    expect(find.text(DateFormat.E('en').format(threeDaysAgo)), findsOneWidget);
  });

  testWidgets('ChatListItem shows the unread badge and own/handle prefixes', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(userStoreProvider.notifier).state = const UserStoreState(
      localUserUUID: 'user-local',
      users: {
        'user-bob': UserModel(uuid: 'user-bob', name: '', handle: 'bob_h'),
      },
    );

    Future<void> show(ChatModel chat) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(body: ChatListItem(chat: chat)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(
      const ChatModel(
        uuid: 'c-unread',
        name: 'Unread Team',
        type: 'GROUP',
        unreadCount: 42,
      ),
    );
    expect(find.text('42'), findsOneWidget);

    await show(
      const ChatModel(
        uuid: 'c-you',
        name: 'You Team',
        type: 'GROUP',
        lastMessage: {
          'content': 'sent by me',
          'senderUUID': 'user-local',
          'createdAt': '2026-08-31T12:00:00.000Z',
        },
      ),
    );
    expect(find.textContaining('You: '), findsOneWidget);

    await show(
      const ChatModel(
        uuid: 'c-bob',
        name: 'Bob Team',
        type: 'GROUP',
        lastMessage: {
          'content': 'sent by bob',
          'senderUUID': 'user-bob',
          'createdAt': '2026-08-31T12:00:00.000Z',
        },
      ),
    );
    expect(find.textContaining('@bob_h: '), findsOneWidget);
  });
}
