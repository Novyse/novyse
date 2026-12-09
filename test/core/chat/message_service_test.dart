import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/message_service.dart';
import 'package:novyse/core/storage/database/database.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
  });

  tearDown(() async {
    await db.close();
  });

  group('add', () {
    test('stores a valid message', () async {
      final ok = await MessageService.instance.add({
        'id': 1,
        'chatUUID': 'chat-1',
        'subID': 0,
        'senderUUID': 'alice',
        'content': 'hello',
        'created_at': '2026-01-01T10:00:00.000Z',
      });

      expect(ok, isTrue);
      final rows = await db.rawDb!.query('message');
      expect(rows, hasLength(1));
      expect(rows.single['content'], 'hello');
    });

    test('rejects a message without the required fields', () async {
      final ok = await MessageService.instance.add({'content': 'orphan'});

      expect(ok, isFalse);
    });

    test('upserts a message with the same id', () async {
      final message = {
        'id': 1,
        'chatUUID': 'chat-1',
        'subID': 0,
        'senderUUID': 'alice',
        'content': 'first',
        'created_at': '2026-01-01T10:00:00.000Z',
      };
      await MessageService.instance.add(message);
      await MessageService.instance.add({...message, 'content': 'edited'});

      final rows = await db.rawDb!.query(
        'message',
        where: 'id = ?',
        whereArgs: [1],
      );
      expect(rows, hasLength(1));
      expect(rows.single['content'], 'edited');
    });
  });

  group('addMultiple', () {
    test('an empty batch is a successful no-op', () async {
      expect(await MessageService.instance.addMultiple(const []), isTrue);
    });

    test('stores every valid message in one call', () async {
      final ok = await MessageService.instance.addMultiple([
        {
          'id': 1,
          'chatUUID': 'chat-1',
          'subID': 0,
          'senderUUID': 'alice',
          'content': 'one',
          'created_at': '2026-01-01T10:00:00.000Z',
        },
        {
          'id': 2,
          'chatUUID': 'chat-1',
          'subID': 0,
          'senderUUID': 'bob',
          'content': 'two',
          'created_at': '2026-01-01T10:01:00.000Z',
        },
      ]);

      expect(ok, isTrue);
      final rows = await db.rawDb!.query('message');
      expect(rows, hasLength(2));
    });
  });
}
