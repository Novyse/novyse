import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/message_loading.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  const chat = 'chat-load';
  const otherChat = 'chat-other';

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
    await db.chat.add({'uuid': chat, 'name': 'Load', 'type': 'GROUP'});
    await db.chat.add({'uuid': otherChat, 'name': 'Other', 'type': 'GROUP'});
  });

  tearDown(() async {
    if (db.isOpen) await db.close();
  });

  Future<void> insert(
    int id, {
    String? createdAt,
    String sender = 'u1',
    String chatUUID = chat,
    int subID = 0,
  }) async {
    await db.message.add({
      'id': id,
      'chatUUID': chatUUID,
      'subID': subID,
      'senderUUID': sender,
      'content': 'message $id',
      'created_at':
          createdAt ?? '2026-01-01T10:${id.toString().padLeft(2, '0')}:00.000Z',
    });
  }

  List<int> ids(MessagePage page) =>
      page.messages.map((m) => int.parse(m['id'].toString())).toList();

  test('latest, before and after paginate with exact edge flags', () async {
    for (var i = 1; i <= 5; i++) {
      await insert(i);
    }

    final latest = await db.message.paging.latest(chat, 0, limit: 3);
    expect(ids(latest), [3, 4, 5]);
    expect(latest.hasOlder, isTrue);
    expect(latest.hasNewer, isFalse);
    expect(latest.olderCursor?.id, 3);
    expect(latest.olderCursor?.createdAt, '2026-01-01T10:03:00.000Z');
    expect(latest.newerCursor?.id, 5);

    final older = await db.message.paging.before(
      chat,
      0,
      before: latest.olderCursor!,
      limit: 2,
    );
    expect(ids(older), [1, 2]);
    expect(older.hasOlder, isFalse);
    expect(older.hasNewer, isTrue);
    expect(older.olderCursor?.id, 1);
    expect(older.newerCursor?.id, 2);

    final exact = await db.message.paging.latest(chat, 0, limit: 5);
    expect(ids(exact), [1, 2, 3, 4, 5]);
    expect(exact.hasOlder, isFalse);
  });

  test('mixed timestamp formats order and paginate consistently', () async {
    Future<void> insertRaw(int id, Object createdAt) => db.message.add({
      'id': id,
      'chatUUID': chat,
      'subID': 0,
      'senderUUID': 'u1',
      'content': 'message $id',
      'created_at': createdAt,
    });
    await insertRaw(1, 1767261600);
    await insertRaw(2, 1767261660000);
    await insert(3, createdAt: '2026-01-01T10:02:00.000Z');
    await insert(4, createdAt: '2026-01-01T11:02:00.000+01:00');

    final latest = await db.message.paging.latest(chat, 0, limit: 2);
    expect(ids(latest), [3, 4]);
    expect(latest.hasOlder, isTrue);

    final older = await db.message.paging.before(
      chat,
      0,
      before: latest.olderCursor!,
      limit: 2,
    );
    expect(ids(older), [1, 2]);
    expect(older.hasOlder, isFalse);

    final newer = await db.message.paging.after(
      chat,
      0,
      after: older.newerCursor!,
      limit: 2,
    );
    expect(ids(newer), [3, 4]);
    expect(newer.hasNewer, isFalse);
  });

  test('equal timestamps paginate by id without gaps or duplicates', () async {
    const sameTime = '2026-01-01T10:00:00.000Z';
    for (var i = 1; i <= 5; i++) {
      await insert(i, createdAt: sameTime);
    }

    final newest = await db.message.paging.latest(chat, 0, limit: 2);
    expect(ids(newest), [4, 5]);
    expect(newest.hasOlder, isTrue);
    expect(newest.olderCursor, isA<MessageCursor>());
    expect(newest.olderCursor!.id, 4);
    expect(newest.olderCursor!.createdAt, sameTime);

    final middle = await db.message.paging.before(
      chat,
      0,
      before: newest.olderCursor!,
      limit: 2,
    );
    expect(ids(middle), [2, 3]);
    expect(middle.hasOlder, isTrue);
    expect(middle.olderCursor!.id, 2);

    final oldest = await db.message.paging.before(
      chat,
      0,
      before: middle.olderCursor!,
      limit: 2,
    );
    expect(ids(oldest), [1]);
    expect(oldest.hasOlder, isFalse);

    final afterMiddle = await db.message.paging.after(
      chat,
      0,
      after: middle.olderCursor!,
      limit: 2,
    );
    expect(ids(afterMiddle), [3, 4]);
    expect(afterMiddle.hasNewer, isTrue);
    expect(afterMiddle.newerCursor!.id, 4);

    final afterNewest = await db.message.paging.after(
      chat,
      0,
      after: afterMiddle.newerCursor!,
      limit: 2,
    );
    expect(ids(afterNewest), [5]);
    expect(afterNewest.hasNewer, isFalse);
  });

  test('around includes the anchor with before and after flags', () async {
    for (var i = 1; i <= 10; i++) {
      await insert(i);
    }

    final around = await db.message.paging.around(
      chat,
      0,
      messageId: 5,
      before: 2,
      after: 2,
    );
    expect(ids(around), [3, 4, 5, 6, 7]);
    expect(around.hasOlder, isTrue);
    expect(around.hasNewer, isTrue);
    expect(around.olderCursor?.id, 3);
    expect(around.newerCursor?.id, 7);

    final first = await db.message.paging.around(
      chat,
      0,
      messageId: 1,
      before: 2,
      after: 2,
    );
    expect(ids(first), [1, 2, 3]);
    expect(first.hasOlder, isFalse);
    expect(first.hasNewer, isTrue);

    final last = await db.message.paging.around(
      chat,
      0,
      messageId: 10,
      before: 2,
      after: 2,
    );
    expect(ids(last), [8, 9, 10]);
    expect(last.hasOlder, isTrue);
    expect(last.hasNewer, isFalse);

    final missing = await db.message.paging.around(
      chat,
      0,
      messageId: 99,
      before: 2,
      after: 2,
    );
    expect(missing.messages, isEmpty);
    expect(missing.hasOlder, isFalse);
    expect(missing.hasNewer, isFalse);
  });

  test('pages do not leak messages from another chat or sub', () async {
    await insert(1);
    await insert(2, subID: 1);
    await insert(3, chatUUID: otherChat);

    final page = await db.message.paging.latest(chat, 0, limit: 10);
    expect(ids(page), [1]);

    final otherSub = await db.message.paging.latest(chat, 1, limit: 10);
    expect(ids(otherSub), [2]);

    final otherChatPage = await db.message.paging.latest(
      otherChat,
      0,
      limit: 10,
    );
    expect(ids(otherChatPage), [3]);

    final empty = await db.message.paging.latest('missing-chat', 0);
    expect(empty.messages, isEmpty);
    expect(empty.olderCursor, isNull);
    expect(empty.newerCursor, isNull);
    expect(empty.hasOlder, isFalse);
    expect(empty.hasNewer, isFalse);

    final aroundWrongSub = await db.message.paging.around(
      chat,
      1,
      messageId: 1,
    );
    expect(aroundWrongSub.messages, isEmpty);
  });

  test(
    'pages are enriched with replies, reactions, reads, files and flags',
    () async {
      await db.message.add({
        'id': 1,
        'chatUUID': chat,
        'subID': 0,
        'senderUUID': 'u1',
        'content': 'first',
        'created_at': '2026-01-01T10:01:00.000Z',
        'files': [
          {
            'uuid': 'file-1',
            'name': 'doc.pdf',
            'mimeType': 'application/pdf',
            'waveform': [0.1, 0.2],
          },
        ],
        'reactions': [
          {'reaction': '👍', 'userUUID': 'u2'},
        ],
        'reads': [
          {'userUUID': 'u2', 'readAt': '2026-01-01T10:05:00.000Z'},
        ],
        'replyTos': [
          {
            'chatUUID': chat,
            'subID': 0,
            'messageID': 2,
            'rangeStart': 0,
            'rangeEnd': 4,
          },
        ],
      });
      await insert(2);
      await db.message.edit(chat, 0, 2, 'edited');
      await db.message.pin.add(chat, 0, 2);
      await db.message.favorite.add(chat, 0, 2);

      final page = await db.message.paging.latest(chat, 0, limit: 10);
      expect(ids(page), [1, 2]);
      final first = page.messages.first;
      expect((first['files'] as List).single['uuid'], 'file-1');
      expect((first['files'] as List).single['waveform'], [0.1, 0.2]);
      expect((first['reactions'] as List).single['emoji'], '👍');
      expect((first['reads'] as List).single['userUUID'], 'u2');
      expect((first['replyTos'] as List).single['messageID'], 2);
      expect(first['edited'], isFalse);
      expect(first['pinned'], isFalse);
      expect(first['favorited'], isFalse);

      final second = page.messages.last;
      expect((second['repliedFroms'] as List).single['messageID'], 1);
      expect(second['edited'], isTrue);
      expect(second['pinned'], isTrue);
      expect(second['favorited'], isTrue);
    },
  );

  test(
    'a closed database makes paging fail instead of returning empty',
    () async {
      await db.close();

      await expectLater(
        db.message.paging.latest(chat, 0),
        throwsA(isA<Exception>()),
      );
    },
  );
}
