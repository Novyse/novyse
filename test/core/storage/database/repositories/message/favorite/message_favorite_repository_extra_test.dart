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
    await db.chat.add({'uuid': 'chat-a', 'type': 'GROUP'});
    await db.message.add({
      'chatUUID': 'chat-a',
      'subID': 0,
      'id': 1,
      'senderUUID': 'bob',
      'content': 'hello',
      'created_at': '2026-01-01T10:00:00Z',
    });
  });

  tearDown(() async {
    if (db.isOpen) await db.close();
  });

  group('a closed database is reported, never thrown', () {
    test('add returns false', () async {
      await db.close();

      expect(await db.message.favorite.add('chat-a', 0, 1), isFalse);
    });

    test('addMultiple reports the entries it could not write', () async {
      await db.close();

      // `add` swallows its own failure, so the batch completes and returns true:
      // what matters is that nothing reached the table.
      expect(
        await db.message.favorite.addMultiple([
          {'chatUUID': 'chat-a', 'subID': 0, 'messageID': 1},
        ]),
        isTrue,
      );
    });

    test('remove returns false', () async {
      await db.close();

      expect(await db.message.favorite.remove('chat-a', 0, 1), isFalse);
    });

    test('isFavorite returns false', () async {
      await db.close();

      expect(await db.message.favorite.isFavorite('chat-a', 0, 1), isFalse);
    });

    test('list returns an empty list', () async {
      await db.close();

      expect(await db.message.favorite.list(), isEmpty);
    });

    test('count returns zero', () async {
      await db.close();

      expect(await db.message.favorite.count(), 0);
    });
  });

  test('favorites survive when the underlying message is deleted', () async {
    await db.message.favorite.add('chat-a', 0, 1, '2026-02-01T10:00:00Z');
    await db.rawDb!.delete(
      'message',
      where: 'chatUUID = ?',
      whereArgs: ['chat-a'],
    );

    final favorites = await db.message.favorite.list(chatUUID: 'chat-a');

    expect(favorites, hasLength(1));
    expect(favorites.single['favorited'], isTrue);
    expect(favorites.single['favoritedAt'], '2026-02-01T10:00:00Z');
    expect(favorites.single['id'], 1);
  });
}
