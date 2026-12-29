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
    await db.user.add({'uuid': 'alice', 'name': 'Alice', 'handle': 'alice'});
    await db.user.add({'uuid': 'bob', 'name': 'Bob', 'handle': 'bob'});
    await db.chat.add({'uuid': 'chat-a', 'type': 'GROUP', 'name': 'Alpha'});
    await db.chat.add({'uuid': 'chat-b', 'type': 'GROUP', 'name': 'Beta'});
    await db.message.add({
      'id': 1,
      'chatUUID': 'chat-a',
      'subID': 0,
      'senderUUID': 'alice',
      'content': 'first',
      'created_at': '2026-01-01T10:00:00Z',
    });
    await db.message.add({
      'id': 2,
      'chatUUID': 'chat-a',
      'subID': 1,
      'senderUUID': 'bob',
      'content': 'second',
      'created_at': '2026-01-01T11:00:00Z',
    });
    await db.message.add({
      'id': 3,
      'chatUUID': 'chat-b',
      'subID': 0,
      'senderUUID': 'bob',
      'content': 'third',
      'created_at': '2026-01-01T12:00:00Z',
    });
  });

  tearDown(() async {
    await db.close();
  });

  group('add and remove', () {
    test('adds, checks and counts a favorite', () async {
      expect(await db.message.favorite.add('chat-a', 0, 1), isTrue);

      expect(await db.message.favorite.isFavorite('chat-a', 0, 1), isTrue);
      expect(await db.message.favorite.isFavorite('chat-a', 0, '1'), isTrue);
      expect(await db.message.favorite.isFavorite('chat-a', 0, 2), isFalse);
      expect(await db.message.favorite.count(), 1);
      expect(await db.message.favorite.count(chatUUID: 'chat-a'), 1);
      expect(await db.message.favorite.count(chatUUID: 'chat-b'), 0);
      expect(await db.message.favorite.count(chatUUID: ''), 1);
    });

    test('ignores a duplicate favorite', () async {
      await db.message.favorite.add('chat-a', 0, 1);
      await db.message.favorite.add('chat-a', 0, 1);

      expect(await db.message.favorite.count(), 1);
    });

    test('removes a favorite', () async {
      await db.message.favorite.add('chat-a', 0, 1);

      expect(await db.message.favorite.remove('chat-a', 0, '1'), isTrue);

      expect(await db.message.favorite.isFavorite('chat-a', 0, 1), isFalse);
      expect(await db.message.favorite.remove('chat-a', 0, 1), isTrue);
    });
  });

  group('addMultiple', () {
    test('returns false for an empty list', () async {
      expect(await db.message.favorite.addMultiple(const []), isFalse);
    });

    test('skips malformed entries and stores the valid ones', () async {
      final ok = await db.message.favorite.addMultiple([
        'nope',
        {'chatUUID': 'chat-a'},
        {'chatUUID': 'chat-a', 'subID': 0, 'messageID': 1},
        {
          'chatUUID': 'chat-b',
          'subID': 0,
          'id': 3,
          'createdAt': '2026-01-03T00:00:00Z',
        },
      ]);

      expect(ok, isTrue);
      expect(await db.message.favorite.count(), 2);
      expect(await db.message.favorite.isFavorite('chat-b', 0, 3), isTrue);
    });

    test('returns true when every entry is skipped', () async {
      expect(
        await db.message.favorite.addMultiple([
          {'chatUUID': 'chat-a'},
        ]),
        isTrue,
      );
      expect(await db.message.favorite.count(), 0);
    });
  });

  group('list', () {
    setUp(() async {
      await db.message.favorite.add('chat-a', 0, 1, '2026-02-01T10:00:00Z');
      await db.message.favorite.add('chat-a', 1, 2, '2026-02-02T10:00:00Z');
      await db.message.favorite.add('chat-b', 0, 3, '2026-02-03T10:00:00Z');
    });

    test('lists every favorite newest first with the message', () async {
      final all = await db.message.favorite.list();

      expect(all, hasLength(3));
      expect(all.first['chatUUID'], 'chat-b');
      expect(all.first['favorited'], isTrue);
      expect(all.first['content'], 'third');
      expect(all.first['sender_name'], 'Bob');
    });

    test('filters by chat', () async {
      final filtered = await db.message.favorite.list(chatUUID: 'chat-a');
      final byChat = await db.message.favorite.getByChat('chat-b');

      expect(filtered.map((r) => r['messageID']).toSet(), {1, 2});
      expect(byChat.single['messageID'], 3);
    });

    test('keeps a favorite whose message is gone', () async {
      // `db.message.delete` also drops the favorite row; remove only the
      // message to get an orphaned favorite.
      await db.message.db.execute('DELETE FROM message WHERE id = 1;');

      final rows = await db.message.favorite.list(chatUUID: 'chat-a');

      final orphan = rows.singleWhere((r) => r['messageID'] == 1);
      expect(orphan['id'], 1);
      expect(orphan['favorited'], isTrue);
    });

    test('ignores an empty chat filter', () async {
      expect(await db.message.favorite.list(chatUUID: ''), hasLength(3));
    });
  });
}
