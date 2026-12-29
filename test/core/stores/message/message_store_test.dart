import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;
  late ProviderContainer container;

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
    container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  group('MessageStore Tests', () {
    test('messageStore loads and handles realtime updates (new, edit, reaction, delete)', () async {
      await db.chat.add({'uuid': 'chat-1', 'name': 'Test', 'type': 'GROUP'});
      await db.message.add({
        'id': 1,
        'chatUUID': 'chat-1',
        'subID': 0,
        'senderUUID': 'user-1',
        'content': 'Initial message',
      });

      const key = (chatUUID: 'chat-1', subID: 0);
      final notifier = container.read(chatMessagesProvider(key).notifier);
      await notifier.init();

      final state = container.read(chatMessagesProvider(key));
      expect(state.messages.length, equals(1));
      expect(state.messages.first.content, equals('Initial message'));

      final bus = container.read(eventBusProvider);

      // 1. New message
      bus.emit(
        const MessageNewEvent({
          'id': 2,
          'chatUUID': 'chat-1',
          'subID': 0,
          'userUUID': 'user-2',
          'content': 'Second message',
          'createdAt': '2026-08-31T12:01:00.000Z',
        }),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(
        container.read(chatMessagesProvider(key)).messages.length,
        equals(2),
      );

      // 2. Edit message
      bus.emit(
        const MessageUpdateEvent(
          chatUUID: 'chat-1',
          subID: 0,
          messageID: '2',
          action: 'edit',
          data: {'content': 'Edited second message'},
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(
        container.read(chatMessagesProvider(key)).messages.first.content,
        equals('Edited second message'),
      );
      expect(
        container.read(chatMessagesProvider(key)).messages.first.edited,
        isTrue,
      );

      // 3. Reaction add
      bus.emit(
        const MessageUpdateEvent(
          chatUUID: 'chat-1',
          subID: 0,
          messageID: '2',
          action: 'reaction_add',
          data: {'reaction': '🔥', 'userUUID': 'user-3'},
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final reactions = container
          .read(chatMessagesProvider(key))
          .messages
          .first
          .reactions;
      expect(reactions.length, equals(1));
      expect(reactions.first['emoji'], equals('🔥'));
      expect(reactions.first['userUUIDs'], contains('user-3'));

      // 4. Delete message
      bus.emit(
        const MessageUpdateEvent(
          chatUUID: 'chat-1',
          subID: 0,
          messageID: '2',
          action: 'delete',
          data: {},
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(
        container.read(chatMessagesProvider(key)).messages.length,
        equals(1),
      );
    });

    test(
      'handles pending message and transitions to sent on MessageSentEvent',
      () async {
        const key = (chatUUID: 'chat-1', subID: 0);
        final notifier = container.read(chatMessagesProvider(key).notifier);
        await notifier.init();

        final bus = container.read(eventBusProvider);

        // Emit pending message
        bus.emit(
          const MessageNewEvent({
            'id': 99999,
            'chatUUID': 'chat-1',
            'subID': 0,
            'userUUID': 'user-1',
            'content': 'Optimistic message',
            'createdAt': '2026-08-31T12:00:00.000Z',
            'status': 'PENDING_SEND',
          }),
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));

        final pendingState = container.read(chatMessagesProvider(key));
        expect(pendingState.messages.length, equals(1));
        expect(pendingState.messages.first.id, equals(99999));
        expect(pendingState.messages.first.isPending, isTrue);

        // Server confirms message with real ID
        bus.emit(
          const MessageNewEvent({
            'id': 42,
            'tempId': '99999',
            'chatUUID': 'chat-1',
            'subID': 0,
            'userUUID': 'user-1',
            'content': 'Optimistic message',
            'createdAt': '2026-08-31T12:00:00.000Z',
            'status': 'sent',
          }),
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));

        final sentState = container.read(chatMessagesProvider(key));
        expect(sentState.messages.length, equals(1));
        expect(sentState.messages.first.id, equals(42));
        expect(sentState.messages.first.isPending, isFalse);
      },
    );

    test('applies FileDownloadedEvent metadata to the matching file', () async {
      const key = (chatUUID: 'chat-1', subID: 0);
      container.read(chatMessagesProvider(key).notifier);
      final bus = container.read(eventBusProvider);

      bus.emit(
        const MessageNewEvent({
          'id': 1,
          'chatUUID': 'chat-1',
          'subID': 0,
          'userUUID': 'user-1',
          'createdAt': '2026-08-31T12:00:00.000Z',
          'files': [
            {
              'uuid': 'file-1',
              'name': 'novyse_vocal_1.m4a',
              'mimeType': 'audio/aac',
              'size': 10,
            },
          ],
        }),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      bus.emit(
        const FileDownloadedEvent(
          fileUUID: 'file-1',
          uri: 'file:///voice.m4a',
          waveform: [0.1, 0.5],
          duration: 12,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      final file = container
          .read(chatMessagesProvider(key))
          .messages
          .first
          .files
          .first;
      expect(file['uri'], equals('file:///voice.m4a'));
      expect(file['waveform'], equals([0.1, 0.5]));
      expect(file['duration'], equals(12));
    });

    test('bus failure and favorite events update matching messages', () async {
      const key = (chatUUID: 'chat-1', subID: 0);
      final notifier = container.read(chatMessagesProvider(key).notifier);
      notifier.onNewMessage({
        'id': 'tmp-1',
        'chatUUID': 'chat-1',
        'subID': 0,
        'userUUID': 'user-1',
        'content': 'pending',
        'createdAt': '2026-08-31T12:00:00.000Z',
      });
      final bus = container.read(eventBusProvider);

      bus.emit(const MessageFailedEvent(tempId: 'tmp-1', error: 'offline'));
      bus.emit(
        const FavoriteMessageUpdateEvent(
          chatUUID: 'chat-1',
          subID: 0,
          messageID: 'tmp-1',
          action: 'favorite_add',
          data: {},
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      final message = container.read(chatMessagesProvider(key)).messages.single;
      expect(message.status, 'failed');
      expect(message.favorited, isTrue);
    });

    test('loadMore appends older pages and stops at the exact end', () async {
      await db.chat.add({'uuid': 'chat-old', 'name': 'Old', 'type': 'GROUP'});
      for (var i = 1; i <= 3; i++) {
        await db.message.add({
          'id': i,
          'chatUUID': 'chat-old',
          'subID': 0,
          'senderUUID': 'user-1',
          'content': 'message $i',
          'createdAt': '2026-01-0${i}T10:00:00.000Z',
        });
      }
      const key = (chatUUID: 'chat-old', subID: 0);
      final notifier = container.read(chatMessagesProvider(key).notifier);

      await notifier.init(limit: 2);
      expect(
        container.read(chatMessagesProvider(key)).messages.map((m) => m.id),
        [3, 2],
      );
      expect(container.read(chatMessagesProvider(key)).hasMore, isTrue);

      await notifier.loadMore(limit: 1);
      final state = container.read(chatMessagesProvider(key));
      expect(state.messages.map((m) => m.id), [3, 2, 1]);
      expect(state.hasMore, isFalse);
      expect(state.olderStatus, MessageEdgeStatus.idle);
    });

    test('fetchMessageById reads from memory and SQLite without changing the window', () async {
      await db.chat.add({
        'uuid': 'chat-fetch',
        'name': 'Fetch',
        'type': 'GROUP',
      });
      await db.message.add({
        'id': 7,
        'chatUUID': 'chat-fetch',
        'subID': 0,
        'senderUUID': 'user-1',
        'content': 'from db',
        'createdAt': '2026-01-07T10:00:00.000Z',
      });
      const key = (chatUUID: 'chat-fetch', subID: 0);
      final notifier = container.read(chatMessagesProvider(key).notifier);

      final fetched = await notifier.fetchMessageById(7);
      expect(fetched?.content, 'from db');
      expect(container.read(chatMessagesProvider(key)).messages, isEmpty);

      await notifier.init();
      expect(container.read(chatMessagesProvider(key)).messages.single.id, 7);

      final again = await notifier.fetchMessageById(7);
      expect(again?.id, 7);
      expect(await notifier.fetchMessageById(99), isNull);

      await db.message.delete('chat-fetch', 0, 7);
      expect((await notifier.fetchMessageById(7))?.id, 7);
      notifier.clear();
      expect(await notifier.fetchMessageById(7), isNull);
    });

    test(
      'messageLookupProvider reads one message without changing the window',
      () async {
        await db.chat.add({
          'uuid': 'chat-lookup',
          'name': 'Lookup',
          'type': 'GROUP',
        });
        await db.message.add({
          'id': 8,
          'chatUUID': 'chat-lookup',
          'subID': 0,
          'senderUUID': 'user-1',
          'content': 'pinned preview',
          'createdAt': '2026-01-08T10:00:00.000Z',
        });
        const key = (chatUUID: 'chat-lookup', subID: 0);
        const lookup = (chatUUID: 'chat-lookup', subID: 0, messageID: '8');

        final message = await container.read(
          messageLookupProvider(lookup).future,
        );
        expect(message?.content, 'pinned preview');
        expect(container.read(chatMessagesProvider(key)).messages, isEmpty);
        expect(
          await container.read(
            messageLookupProvider((
              chatUUID: 'chat-lookup',
              subID: 0,
              messageID: '999',
            )).future,
          ),
          isNull,
        );
      },
    );
  });
}
