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
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> addMessage({
    required int id,
    String chatUUID = 'chat-a',
    int subID = 0,
    String sender = 'alice',
    required String createdAt,
  }) async {
    await db.message.add({
      'id': id,
      'chatUUID': chatUUID,
      'subID': subID,
      'senderUUID': sender,
      'content': 'message $id',
      'created_at': createdAt,
    });
  }

  test('returns nothing for a chat without messages', () async {
    expect(await db.message.last.get('chat-a'), isEmpty);
    expect(await db.message.last.getBySub('chat-a'), isEmpty);
  });

  test('returns only the newest message of the chat', () async {
    await addMessage(id: 1, createdAt: '2026-01-01T10:00:00Z');
    await addMessage(id: 2, sender: 'bob', createdAt: '2026-01-01T11:00:00Z');
    await addMessage(
      id: 3,
      chatUUID: 'chat-b',
      createdAt: '2026-01-02T10:00:00Z',
    );

    final rows = await db.message.last.get('chat-a');

    expect(rows, hasLength(1));
    expect(rows.single['id'], 2);
    expect(rows.single['sender_name'], 'Bob');
  });

  test('returns the newest message of every sub', () async {
    await addMessage(id: 1, createdAt: '2026-01-01T10:00:00Z');
    await addMessage(id: 2, subID: 1, createdAt: '2026-01-01T11:00:00Z');
    await addMessage(id: 3, subID: 1, createdAt: '2026-01-01T12:00:00Z');
    await addMessage(
      id: 4,
      chatUUID: 'chat-b',
      createdAt: '2026-01-01T13:00:00Z',
    );

    final rows = await db.message.last.getBySub('chat-a');

    expect(rows.map((r) => r['id']).toSet(), {1, 3});
    expect(rows.firstWhere((r) => r['id'] == 3)['sender_name'], 'Alice');
  });

  test('falls back to an empty list when the database is closed', () async {
    await addMessage(id: 1, createdAt: '2026-01-01T10:00:00Z');
    await db.close();

    expect(await db.message.last.get('chat-a'), isEmpty);
    expect(await db.message.last.getBySub('chat-a'), isEmpty);
  });
}
