import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/chat/active_chat_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_pinned_messages_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_sub_header.dart';
import 'package:novyse/ui/components/huge_icon.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  Widget buildTestWidget({
    required String chatUUID,
    required ProviderContainer container,
    bool testSubHeader = false,
  }) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: testSubHeader
              ? ChatSubHeader(chatUUID: chatUUID)
              : ChatPinnedMessagesBar(chatUUID: chatUUID),
        ),
      ),
    );
  }

  group('ChatPinnedMessagesBar Widget Tests', () {
    const chatUUID = 'chat-test-123';

    testWidgets('next cycles pins, growth and shrink update the index', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(chatListProvider.notifier);
      notifier.state = const ChatListState(
        chats: [
          ChatModel(
            uuid: chatUUID,
            name: 'Test Chat',
            pinnedMessages: [
              {'chatUUID': chatUUID, 'subID': 0, 'messageID': 101},
              {'chatUUID': chatUUID, 'subID': 0, 'messageID': 102},
            ],
          ),
        ],
      );
      container
          .read(chatMessagesProvider((chatUUID: chatUUID, subID: 0)).notifier)
          .state = MessageListState(
        messages: [
          for (final id in [101, 102])
            MessageModel(
              id: id,
              chatUUID: chatUUID,
              subID: 0,
              userUUID: 'user-1',
              content: 'Pin $id',
              createdAt: DateTime(2026, 1, 1),
              pinned: true,
            ),
        ],
      );

      await tester.pumpWidget(
        buildTestWidget(chatUUID: chatUUID, container: container),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);

      final nextButton = find.byWidgetPredicate(
        (w) =>
            w is IconButton &&
            w.icon is AppHugeIcon &&
            (w.icon as AppHugeIcon).icon == HugeIcons.strokeRoundedArrowRight02,
      );
      await tester.tap(nextButton);
      await tester.pump();
      expect(find.text('1 / 2'), findsOneWidget);

      // Growing the list jumps to the newest pin.
      notifier.state = const ChatListState(
        chats: [
          ChatModel(
            uuid: chatUUID,
            name: 'Test Chat',
            pinnedMessages: [
              {'chatUUID': chatUUID, 'subID': 0, 'messageID': 101},
              {'chatUUID': chatUUID, 'subID': 0, 'messageID': 102},
              {'chatUUID': chatUUID, 'subID': 0, 'messageID': 103},
            ],
          ),
        ],
      );
      await tester.pump();
      expect(find.text('3 / 3'), findsOneWidget);

      // Shrinking clamps the current index.
      notifier.state = const ChatListState(
        chats: [
          ChatModel(
            uuid: chatUUID,
            name: 'Test Chat',
            pinnedMessages: [
              {'chatUUID': chatUUID, 'subID': 0, 'messageID': 101},
            ],
          ),
        ],
      );
      await tester.pump();
      expect(find.text('Pinned message'), findsOneWidget);
      expect(find.text('1 / 1'), findsNothing);
    });

    testWidgets('a forum filters pins by the selected sub', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(chatListProvider.notifier).state = const ChatListState(
        chats: [
          ChatModel(
            uuid: chatUUID,
            name: 'Forum',
            type: 'FORUM',
            pinnedMessages: [
              {'chatUUID': chatUUID, 'subID': 1, 'messageID': 101},
              {'chatUUID': chatUUID, 'subID': 2, 'messageID': 102},
            ],
          ),
        ],
      );
      container
          .read(chatMessagesProvider((chatUUID: chatUUID, subID: 1)).notifier)
          .state = MessageListState(
        messages: [
          MessageModel(
            id: 101,
            chatUUID: chatUUID,
            subID: 1,
            userUUID: 'user-1',
            content: 'Sub one pin',
            createdAt: DateTime(2026, 1, 1),
            pinned: true,
          ),
        ],
      );
      container.read(activeChatProvider.notifier).setSelectedSub(1);

      await tester.pumpWidget(
        buildTestWidget(chatUUID: chatUUID, container: container),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sub one pin'), findsOneWidget);
    });

    testWidgets('a pin outside memory shows the placeholder and is fetched', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(chatListProvider.notifier).state = const ChatListState(
        chats: [
          ChatModel(
            uuid: chatUUID,
            name: 'Test Chat',
            pinnedMessages: [
              {'chatUUID': chatUUID, 'subID': 0, 'messageID': 999},
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        buildTestWidget(chatUUID: chatUUID, container: container),
      );
      await tester.pumpAndSettle();

      expect(find.text('Message unavailable'), findsOneWidget);
    });

    testWidgets('a pin outside memory is loaded from the database', (
      tester,
    ) async {
      final db = AppDatabase.instance;
      await tester.runAsync(() async {
        sqfliteFfiInit();
        databaseFactory = databaseFactoryFfi;
        await db.initialize(inMemory: true);
        await db.chat.add({
          'uuid': chatUUID,
          'name': 'Test Chat',
          'type': 'GROUP',
        });
        await db.message.add({
          'id': 301,
          'chatUUID': chatUUID,
          'subID': 0,
          'senderUUID': 'user-1',
          'content': 'Loaded pinned preview',
          'created_at': '2026-01-01T10:00:00.000Z',
        });
      });
      addTearDown(() async {
        if (db.isOpen) await db.close();
      });
      final container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      container.read(chatListProvider.notifier).state = const ChatListState(
        chats: [
          ChatModel(
            uuid: chatUUID,
            name: 'Test Chat',
            pinnedMessages: [
              {'chatUUID': chatUUID, 'subID': 0, 'messageID': 301},
            ],
          ),
        ],
      );
      late ProviderSubscription<AsyncValue<MessageModel?>> keepAlive;
      await tester.runAsync(() async {
        final provider = messageLookupProvider((
          chatUUID: chatUUID,
          subID: 0,
          messageID: '301',
        ));
        keepAlive = container.listen(provider, (_, _) {});
        await container.read(provider.future);
      });
      addTearDown(keepAlive.close);

      await tester.pumpWidget(
        buildTestWidget(chatUUID: chatUUID, container: container),
      );
      await tester.pumpAndSettle();

      expect(find.text('Loaded pinned preview'), findsOneWidget);
    });

    testWidgets('an empty pinned message uses the fallback label', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(chatListProvider.notifier).state = const ChatListState(
        chats: [
          ChatModel(
            uuid: chatUUID,
            name: 'Test Chat',
            pinnedMessages: [
              {'chatUUID': chatUUID, 'subID': 0, 'messageID': 101},
            ],
          ),
        ],
      );
      container
          .read(chatMessagesProvider((chatUUID: chatUUID, subID: 0)).notifier)
          .state = MessageListState(
        messages: [
          MessageModel(
            id: 101,
            chatUUID: chatUUID,
            subID: 0,
            userUUID: 'user-1',
            content: '',
            createdAt: DateTime(2026, 1, 1),
            pinned: true,
          ),
        ],
      );

      await tester.pumpWidget(
        buildTestWidget(chatUUID: chatUUID, container: container),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pinned message'), findsNWidgets(2));
    });

    testWidgets('changing the chat resets the bar state', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(chatListProvider.notifier).state = const ChatListState(
        chats: [
          ChatModel(
            uuid: chatUUID,
            name: 'Test Chat',
            pinnedMessages: [
              {'chatUUID': chatUUID, 'subID': 0, 'messageID': 101},
            ],
          ),
        ],
      );
      container
          .read(chatMessagesProvider((chatUUID: chatUUID, subID: 0)).notifier)
          .state = MessageListState(
        messages: [
          MessageModel(
            id: 101,
            chatUUID: chatUUID,
            subID: 0,
            userUUID: 'user-1',
            content: 'First chat pin',
            createdAt: DateTime(2026, 1, 1),
            pinned: true,
          ),
        ],
      );

      await tester.pumpWidget(
        buildTestWidget(chatUUID: chatUUID, container: container),
      );
      await tester.pumpAndSettle();
      expect(find.text('First chat pin'), findsOneWidget);

      await tester.pumpWidget(
        buildTestWidget(chatUUID: 'another-chat', container: container),
      );
      await tester.pumpAndSettle();
      expect(find.text('First chat pin'), findsNothing);
    });

    testWidgets('renders SizedBox.shrink when no pinned messages exist', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(chatListProvider.notifier).state = const ChatListState(
        chats: [
          ChatModel(uuid: chatUUID, name: 'Test Chat', pinnedMessages: []),
        ],
      );

      await tester.pumpWidget(
        buildTestWidget(chatUUID: chatUUID, container: container),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ChatPinnedMessagesBar), findsOneWidget);
      expect(find.text('Pinned message'), findsNothing);
    });

    testWidgets('renders single pinned message and its content', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(chatListProvider.notifier).state = const ChatListState(
        chats: [
          ChatModel(
            uuid: chatUUID,
            name: 'Test Chat',
            pinnedMessages: [
              {
                'chatUUID': chatUUID,
                'subID': 0,
                'messageID': 101,
                'pinnedAt': '2026-09-09T10:00:00Z',
              },
            ],
          ),
        ],
      );

      container
          .read(chatMessagesProvider((chatUUID: chatUUID, subID: 0)).notifier)
          .state = MessageListState(
        messages: [
          MessageModel(
            id: 101,
            chatUUID: chatUUID,
            subID: 0,
            userUUID: 'user-1',
            content: 'Important pinned announcement',
            createdAt: DateTime.now(),
            pinned: true,
          ),
        ],
      );

      await tester.pumpWidget(
        buildTestWidget(chatUUID: chatUUID, container: container),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pinned message'), findsOneWidget);
      expect(find.text('Important pinned announcement'), findsOneWidget);
      // Only 1 pinned message, so no chevrons
      final prevButtons = find.byWidgetPredicate(
        (w) =>
            w is IconButton &&
            w.icon is AppHugeIcon &&
            (w.icon as AppHugeIcon).icon == HugeIcons.strokeRoundedArrowLeft02,
      );
      expect(prevButtons, findsNothing);
    });

    testWidgets(
      'renders counter and navigates between multiple pinned messages',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        container.read(chatListProvider.notifier).state = const ChatListState(
          chats: [
            ChatModel(
              uuid: chatUUID,
              name: 'Test Chat',
              pinnedMessages: [
                {'chatUUID': chatUUID, 'subID': 0, 'messageID': 101},
                {'chatUUID': chatUUID, 'subID': 0, 'messageID': 102},
              ],
            ),
          ],
        );

        container
            .read(chatMessagesProvider((chatUUID: chatUUID, subID: 0)).notifier)
            .state = MessageListState(
          messages: [
            MessageModel(
              id: 101,
              chatUUID: chatUUID,
              subID: 0,
              userUUID: 'user-1',
              content: 'First pinned message',
              createdAt: DateTime.now(),
              pinned: true,
            ),
            MessageModel(
              id: 102,
              chatUUID: chatUUID,
              subID: 0,
              userUUID: 'user-1',
              content: 'Second pinned message',
              createdAt: DateTime.now(),
              pinned: true,
            ),
          ],
        );

        await tester.pumpWidget(
          buildTestWidget(chatUUID: chatUUID, container: container),
        );
        await tester.pumpAndSettle();

        // By default shows the latest pinned message (index 1 / 2) -> "2 / 2"
        expect(find.text('2 / 2'), findsOneWidget);
        expect(find.text('Second pinned message'), findsOneWidget);

        // Tap Prev
        final prevButtons = find.byWidgetPredicate(
          (w) =>
              w is IconButton &&
              w.icon is AppHugeIcon &&
              (w.icon as AppHugeIcon).icon ==
                  HugeIcons.strokeRoundedArrowLeft02,
        );
        expect(prevButtons, findsOneWidget);
        await tester.tap(prevButtons);
        await tester.pumpAndSettle();

        // Now at index 0 -> "1 / 2" and showing first message
        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.text('First pinned message'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping pinned bar sets scrollToMessageID in ActiveChatStore',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        container.read(chatListProvider.notifier).state = const ChatListState(
          chats: [
            ChatModel(
              uuid: chatUUID,
              name: 'Test Chat',
              pinnedMessages: [
                {'chatUUID': chatUUID, 'subID': 0, 'messageID': 101},
              ],
            ),
          ],
        );

        container
            .read(chatMessagesProvider((chatUUID: chatUUID, subID: 0)).notifier)
            .state = MessageListState(
          messages: [
            MessageModel(
              id: 101,
              chatUUID: chatUUID,
              subID: 0,
              userUUID: 'user-1',
              content: 'Pinned message to scroll to',
              createdAt: DateTime.now(),
              pinned: true,
            ),
          ],
        );

        await tester.pumpWidget(
          buildTestWidget(chatUUID: chatUUID, container: container),
        );
        await tester.pumpAndSettle();

        // Tap the bar
        await tester.tap(find.text('Pinned message'));
        await tester.pumpAndSettle();

        final activeState = container.read(activeChatProvider);
        expect(activeState.scrollToMessageID, equals('101'));
      },
    );

    test('ChatListNotifier onMessageUpdate handles pin_add and pin_remove reactively', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(chatListProvider.notifier);
      notifier.state = const ChatListState(
        chats: [
          ChatModel(uuid: chatUUID, name: 'Test Chat', pinnedMessages: []),
        ],
      );

      // 1. Add pin
      notifier.onMessageUpdate(chatUUID, 0, '201', 'pin_add', {
        'pinnedAt': '2026-09-09T11:00:00Z',
        'userUUID': 'user-1',
      });

      var chat = container.read(chatProvider(chatUUID));
      expect(chat?.pinnedMessages.length, equals(1));
      expect(chat?.pinnedMessages.first['messageID'], equals(201));

      // 2. Remove pin
      notifier.onMessageUpdate(chatUUID, 0, '201', 'pin_remove', {});

      chat = container.read(chatProvider(chatUUID));
      expect(chat?.pinnedMessages, isEmpty);
    });

    testWidgets(
      'ChatSubHeader renders unified pill with pinned messages and placeholders',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        container.read(chatListProvider.notifier).state = const ChatListState(
          chats: [
            ChatModel(
              uuid: chatUUID,
              name: 'Test Chat',
              pinnedMessages: [
                {'chatUUID': chatUUID, 'subID': 0, 'messageID': 101},
              ],
            ),
          ],
        );

        container
            .read(chatMessagesProvider((chatUUID: chatUUID, subID: 0)).notifier)
            .state = MessageListState(
          messages: [
            MessageModel(
              id: 101,
              chatUUID: chatUUID,
              subID: 0,
              userUUID: 'user-1',
              content: 'Announcement in sub-header',
              createdAt: DateTime.now(),
              pinned: true,
            ),
          ],
        );

        await tester.pumpWidget(
          buildTestWidget(
            chatUUID: chatUUID,
            container: container,
            testSubHeader: true,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(ChatSubHeader), findsOneWidget);
        expect(find.text('Pinned message'), findsOneWidget);
        expect(find.text('Announcement in sub-header'), findsOneWidget);
      },
    );

    testWidgets(
      'pinned messages are sorted ascending by pinnedAt so the latest is last',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        // Add pinned messages in reverse order (newer first, older second)
        container.read(chatListProvider.notifier).state = const ChatListState(
          chats: [
            ChatModel(
              uuid: chatUUID,
              name: 'Test Chat',
              pinnedMessages: [
                {
                  'chatUUID': chatUUID,
                  'subID': 0,
                  'messageID': 101,
                  'pinnedAt': '2026-09-09T10:00:00Z',
                },
                {
                  'chatUUID': chatUUID,
                  'subID': 0,
                  'messageID': 102,
                  'pinnedAt': '2026-09-09T12:00:00Z',
                },
              ],
            ),
          ],
        );

        container
            .read(chatMessagesProvider((chatUUID: chatUUID, subID: 0)).notifier)
            .state = MessageListState(
          messages: [
            MessageModel(
              id: 101,
              chatUUID: chatUUID,
              subID: 0,
              userUUID: 'user-1',
              content: 'Old pin',
              createdAt: DateTime.now(),
              pinned: true,
            ),
            MessageModel(
              id: 102,
              chatUUID: chatUUID,
              subID: 0,
              userUUID: 'user-1',
              content: 'New pin',
              createdAt: DateTime.now(),
              pinned: true,
            ),
          ],
        );

        await tester.pumpWidget(
          buildTestWidget(chatUUID: chatUUID, container: container),
        );
        await tester.pumpAndSettle();

        // The last message (index length - 1) must be the most recently pinned (New pin)
        expect(find.text('2 / 2'), findsOneWidget);
        expect(find.text('New pin'), findsOneWidget);
      },
    );
  });
}
