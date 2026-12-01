import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
    await db.user.add({'uuid': 'u1', 'name': 'Alice', 'handle': 'alice'});
    await db.user.add({'uuid': 'u2', 'name': 'Bob', 'handle': 'bob'});
    await db.chat.add({'uuid': 'chat-1', 'type': 'GROUP'});
    await db.chat.add({'uuid': 'chat-2', 'type': 'DM'});

    await db.message.add({
      'id': 1,
      'chatUUID': 'chat-1',
      'subID': 0,
      'senderUUID': 'u1',
      'content': 'first',
      'created_at': '2026-01-01T10:00:00.000Z',
    });
    await db.message.add({
      'id': 2,
      'chatUUID': 'chat-1',
      'subID': 1,
      'senderUUID': 'u2',
      'content': 'second',
      'created_at': '2026-01-01T11:00:00.000Z',
      'files': [
        {'uuid': 'file-1', 'name': 'doc.pdf', 'mimeType': 'application/pdf'},
      ],
      'reactions': [
        {'reaction': '👍', 'userUUID': 'u1'},
      ],
      'reads': [
        {'userUUID': 'u1', 'readAt': '2026-01-01T11:30:00.000Z'},
      ],
      'replyTos': [
        {
          'chatUUID': 'chat-1',
          'subID': 0,
          'messageID': 1,
          'rangeStart': 0,
          'rangeEnd': 4,
        },
      ],
    });
    await db.message.add({
      'id': 3,
      'chatUUID': 'chat-1',
      'subID': 1,
      'senderUUID': 'u2',
      'content': 'third',
      'created_at': '2026-01-01T12:00:00.000Z',
    });
    await db.message.add({
      'id': 1,
      'chatUUID': 'chat-2',
      'subID': 0,
      'senderUUID': 'u1',
      'content': 'other chat',
      'created_at': '2026-01-01T13:00:00.000Z',
    });
  });

  tearDown(() async {
    await db.close();
  });

  group('by.id', () {
    test('returns the message with its sender and enrichments', () async {
      final message = await db.message.get.by.id('chat-1', 0, 1);

      expect(message, isNotNull);
      expect(message!['content'], 'first');
      expect(message['sender_name'], 'Alice');
      expect(message['files'], isEmpty);
      expect(message['reactions'], isEmpty);
      expect(message['reads'], isEmpty);
      expect(message['replyTos'], isEmpty);
    });

    test('returns every enrichment of the message', () async {
      final message = await db.message.get.by.id('chat-1', 1, 2);

      expect(message!['sender_name'], 'Bob');
      expect((message['files'] as List).single['uuid'], 'file-1');
      final reaction = (message['reactions'] as List).single as Map;
      expect(reaction['emoji'], '👍');
      expect(reaction['userUUIDs'], ['u1']);
      expect((message['reads'] as List).single['userUUID'], 'u1');
      expect((message['replyTos'] as List).single['messageID'], 1);
    });

    test('returns null for a missing message', () async {
      expect(await db.message.get.by.id('chat-1', 0, 99), isNull);
      expect(await db.message.get.by.id('chat-1', 9, 1), isNull);
      expect(await db.message.get.by.id('chat-2', 0, 2), isNull);
    });

    test('returns null for an unparsable id', () async {
      expect(await db.message.get.by.id('chat-1', 0, 'nope'), isNull);
    });
  });

  group('by.chatUUID', () {
    test('returns the messages of the chat in chronological order', () async {
      final messages = await db.message.get.by.chatUUID('chat-1');

      expect(messages.map((m) => m['id']), [1, 2, 3]);
      expect(messages.map((m) => m['content']), ['first', 'second', 'third']);
    });

    test('does not leak messages of another chat', () async {
      final messages = await db.message.get.by.chatUUID('chat-2');

      expect(messages, hasLength(1));
      expect(messages.single['content'], 'other chat');
    });

    test('applies the limit and offset', () async {
      final firstPage = await db.message.get.by.chatUUID(
        'chat-1',
        limit: 2,
      );
      final secondPage = await db.message.get.by.chatUUID(
        'chat-1',
        limit: 2,
        offset: 2,
      );

      expect(firstPage.map((m) => m['id']), [2, 3]);
      expect(secondPage.map((m) => m['id']), [1]);
    });

    test('returns an empty list for a chat without messages', () async {
      await db.chat.add({'uuid': 'chat-3', 'type': 'DM'});

      expect(await db.message.get.by.chatUUID('chat-3'), isEmpty);
    });
  });

  group('by.sub', () {
    test('returns only the messages of the sub', () async {
      final messages = await db.message.get.by.sub('chat-1', 1);

      expect(messages.map((m) => m['id']), [2, 3]);
    });

    test('filters by the beforeTime watermark', () async {
      final before = await db.message.get.by.sub(
        'chat-1',
        1,
        beforeTime: '2026-01-01T11:30:00.000Z',
      );
      final after = await db.message.get.by.sub(
        'chat-1',
        1,
        beforeTime: '2026-01-01T12:30:00.000Z',
      );

      expect(before.map((m) => m['id']), [2]);
      expect(after.map((m) => m['id']), [2, 3]);
    });

    test('applies the limit', () async {
      final messages = await db.message.get.by.sub(
        'chat-1',
        1,
        limit: 1,
      );

      expect(messages.map((m) => m['id']), [3]);
    });

    test('ignores an empty beforeTime', () async {
      final messages = await db.message.get.by.sub(
        'chat-1',
        1,
        beforeTime: '',
      );

      expect(messages, hasLength(2));
    });

    test('returns an empty list for an unknown sub', () async {
      expect(await db.message.get.by.sub('chat-1', 9), isEmpty);
    });
  });
}
