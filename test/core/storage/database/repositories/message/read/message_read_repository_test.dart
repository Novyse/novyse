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
    await db.chat.add({'uuid': 'c1', 'type': 'GROUP'});
    await db.chat.add({'uuid': 'c2', 'type': 'GROUP'});
  });
  tearDown(() async {
    if (db.isOpen) await db.close();
  });

  Future<void> insertMessage(
    int id, {
    String sender = 'u2',
    String chatUUID = 'c1',
    int subID = 0,
  }) async {
    await db.message.add({
      'id': id,
      'chatUUID': chatUUID,
      'subID': subID,
      'senderUUID': sender,
      'content': 'message $id',
      'created_at': '2026-01-01T10:${id.toString().padLeft(2, '0')}:00.000Z',
    });
  }

  test('add read receipt', () async {
    final repo = MessageReadRepository(db.message);
    expect(await repo.add('c1', 0, 1, 'u1', '2024-01-01'), isTrue);
  });

  test('getReadPosition is empty without messages', () async {
    final pos = await db.message.read.getReadPosition('c1', 0, 'me');
    expect(pos.watermark, 0);
    expect(pos.firstUnreadId, 0);
    expect(pos.unreadCount, 0);
  });

  test(
    'getReadPosition counts only incoming messages above the watermark',
    () async {
      await insertMessage(1, sender: 'u2');
      await insertMessage(2, sender: 'me');
      await insertMessage(3, sender: 'u2');
      await insertMessage(4, sender: 'u2');
      await insertMessage(5, sender: 'me');
      await insertMessage(6, sender: 'u2');

      final initial = await db.message.read.getReadPosition('c1', 0, 'me');
      expect(initial.watermark, 0);
      expect(initial.firstUnreadId, 1);
      expect(initial.unreadCount, 4);

      await db.message.read.add('c1', 0, 2, 'me', '2026-01-02T10:00:00.000Z');
      final atTwo = await db.message.read.getReadPosition('c1', 0, 'me');
      expect(atTwo.watermark, 2);
      expect(atTwo.firstUnreadId, 3);
      expect(atTwo.unreadCount, 3);

      await db.message.read.add('c1', 0, 4, 'me', '2026-01-02T10:01:00.000Z');
      final atFour = await db.message.read.getReadPosition('c1', 0, 'me');
      expect(atFour.watermark, 4);
      expect(atFour.firstUnreadId, 6);
      expect(atFour.unreadCount, 1);

      await db.message.read.add('c1', 0, 6, 'me', '2026-01-02T10:02:00.000Z');
      final allRead = await db.message.read.getReadPosition('c1', 0, 'me');
      expect(allRead.watermark, 6);
      expect(allRead.firstUnreadId, 0);
      expect(allRead.unreadCount, 0);
    },
  );

  test('getReadPosition throws when the database is closed', () async {
    await db.close();
    await expectLater(
      db.message.read.getReadPosition('c1', 0, 'me'),
      throwsA(isA<Exception>()),
    );
  });

  test(
    'getReadPosition ignores own messages and other users/chats/subs',
    () async {
      await insertMessage(1, sender: 'me');
      await insertMessage(2, sender: 'me');
      final onlyOwn = await db.message.read.getReadPosition('c1', 0, 'me');
      expect(onlyOwn.watermark, 0);
      expect(onlyOwn.firstUnreadId, 0);
      expect(onlyOwn.unreadCount, 0);

      await insertMessage(3, sender: 'u2');
      await insertMessage(3, sender: 'u2', chatUUID: 'c2');
      await insertMessage(3, sender: 'u2', subID: 1);
      await db.message.read.add(
        'c1',
        0,
        3,
        'other',
        '2026-01-02T10:00:00.000Z',
      );
      await db.message.read.add('c2', 0, 3, 'me', '2026-01-02T10:00:00.000Z');
      await db.message.read.add('c1', 1, 3, 'me', '2026-01-02T10:00:00.000Z');

      final pos = await db.message.read.getReadPosition('c1', 0, 'me');
      expect(pos.watermark, 0);
      expect(pos.firstUnreadId, 3);
      expect(pos.unreadCount, 1);
    },
  );
}
