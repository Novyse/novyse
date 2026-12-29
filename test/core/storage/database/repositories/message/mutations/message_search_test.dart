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
    await db.chat.add({
      'uuid': 'chat-a',
      'type': 'GROUP',
      'name': 'Alpha',
      'subs': [
        {'id': 0, 'name': 'General', 'type': 'MIXED'},
        {'id': 1, 'name': 'Dev', 'type': 'MIXED'},
      ],
    });
    await db.chat.add({'uuid': 'chat-b', 'type': 'DM', 'name': 'Beta'});

    await db.message.add({
      'id': 1,
      'chatUUID': 'chat-a',
      'subID': 0,
      'senderUUID': 'alice',
      'content': 'hello world',
      'created_at': '2026-01-01T10:00:00.000Z',
    });
    await db.message.add({
      'id': 2,
      'chatUUID': 'chat-a',
      'subID': 1,
      'senderUUID': 'bob',
      'content': 'world of flutter',
      'created_at': '2026-01-01T11:00:00.000Z',
    });
    await db.message.add({
      'id': 3,
      'chatUUID': 'chat-b',
      'subID': 0,
      'senderUUID': 'bob',
      'content': 'world elsewhere',
      'created_at': '2026-01-01T12:00:00.000Z',
    });
    await db.message.add({
      'id': 4,
      'chatUUID': 'chat-b',
      'subID': 0,
      'senderUUID': 'alice',
      'content': '100% done',
      'created_at': '2026-01-01T13:00:00.000Z',
    });
    await db.message.add({
      'id': 5,
      'chatUUID': 'chat-b',
      'subID': 0,
      'senderUUID': 'alice',
      'content': '100x done',
      'created_at': '2026-01-01T14:00:00.000Z',
    });
  });

  tearDown(() async {
    await db.close();
  });

  test('returns nothing for empty or whitespace queries', () async {
    expect(await db.message.search(''), isEmpty);
    expect(await db.message.search('   '), isEmpty);
  });

  test('matches a substring across every chat', () async {
    final results = await db.message.search('world');

    expect(results.map((r) => r['id']).toSet(), {1, 2, 3});
  });

  test('returns the sender name with each hit', () async {
    final results = await db.message.search('flutter');

    expect(results, hasLength(1));
    expect(results.single['sender_name'], 'Bob');
    expect(results.single['content'], 'world of flutter');
  });

  test('filters by chat UUID', () async {
    final results = await db.message.search('world', chatUUID: 'chat-b');

    expect(results.map((r) => r['id']), [3]);
  });

  test('filters by sub only when a chat is given', () async {
    final scoped = await db.message.search(
      'world',
      chatUUID: 'chat-a',
      subID: 1,
    );
    final unscoped = await db.message.search('world', subID: 1);

    expect(scoped.map((r) => r['id']), [2]);
    expect(unscoped.map((r) => r['id']).toSet(), {1, 2, 3});
  });

  test('honours the limit and sorts newest first', () async {
    final results = await db.message.search('done', limit: 1);

    expect(results, hasLength(1));
    expect(results.single['id'], 5);
  });

  test('escapes LIKE wildcards', () async {
    final percent = await db.message.search('100%');
    final underscoreFree = await db.message.search('100x');

    expect(percent.map((r) => r['id']), [4]);
    expect(underscoreFree.map((r) => r['id']), [5]);
  });

  test('returns nothing for a missing term', () async {
    expect(await db.message.search('nothing-matches'), isEmpty);
  });

  test('matches accented text regardless of case', () async {
    await db.message.add({
      'id': 6,
      'chatUUID': 'chat-b',
      'subID': 0,
      'senderUUID': 'alice',
      'content': 'Café crème',
      'created_at': '2026-01-01T15:00:00.000Z',
    });

    final results = await db.message.search('CAFÉ');

    expect(results.map((r) => r['id']), [6]);
  });

  test('searchIds returns every matching id without a result cap', () async {
    final ids = await db.message.searchIds('world');

    expect(ids, ['3', '2', '1']);
    expect(await db.message.searchIds('world', chatUUID: 'chat-a', subID: 0), [
      '1',
    ]);
    expect(await db.message.searchIds(''), isEmpty);
  });

  test(
    'a closed database makes search fail instead of returning empty',
    () async {
      await db.close();

      await expectLater(db.message.search('world'), throwsA(isA<Exception>()));
      await expectLater(
        db.message.searchIds('world'),
        throwsA(isA<Exception>()),
      );
    },
  );
}
