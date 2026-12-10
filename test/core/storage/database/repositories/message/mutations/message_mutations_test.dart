import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;
  late DatabaseExecutor executor;

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
    await db.user.add({'uuid': 'alice', 'name': 'Alice', 'handle': 'alice'});
    await db.user.add({'uuid': 'bob', 'name': 'Bob', 'handle': 'bob'});
    await db.chat.add({'uuid': 'chat-a', 'type': 'GROUP', 'name': 'Alpha'});
    executor = db.message.db;
  });

  tearDown(() async {
    await db.close();
  });

  Future<int> count(String table) async {
    final rows = await executor.rawQuery('SELECT COUNT(*) AS c FROM $table;');
    return (rows.single['c'] as int?) ?? 0;
  }

  Map<String, dynamic> baseMessage(int id, {int subID = 0}) => {
    'id': id,
    'chatUUID': 'chat-a',
    'subID': subID,
    'senderUUID': 'alice',
    'content': 'message $id',
    'created_at': '2026-01-01T10:00:00Z',
  };

  group('add', () {
    test('rejects a message without id, chat or sender', () async {
      expect(await db.message.add({'content': 'no ids'}), isFalse);
      expect(
        await db.message.add({'id': 1, 'chatUUID': 'chat-a'}),
        isFalse,
      );
      expect(await count('message'), 0);
    });

    test('stores the message and defaults type and sub', () async {
      final ok = await db.message.add(baseMessage(1));

      expect(ok, isTrue);
      final row = (await executor.rawQuery(
        'SELECT * FROM message WHERE id = 1;',
      )).single;
      expect(row['chatUUID'], 'chat-a');
      expect(row['subID'], 0);
      expect(row['senderUUID'], 'alice');
      expect(row['type'], 'message');
      expect(row['content'], 'message 1');
    });

    test('upserts on the same chat, sub and id', () async {
      await db.message.add(baseMessage(2));
      await db.message.add({...baseMessage(2), 'content': 'edited on server'});

      expect(await count('message'), 1);
      final rows = await executor.rawQuery('SELECT * FROM message;');
      expect(rows.single['content'], 'edited on server');
    });

    test('records edited and pinned flags', () async {
      await db.message.add({
        ...baseMessage(3),
        'edited': 1,
        'pinned': 'true',
      });

      expect(await count('edited_message'), 1);
      expect(await count('pinned_message'), 1);
    });

    test('stores replies, files, reads and reactions', () async {
      final ok = await db.message.add({
        ...baseMessage(4, subID: 2),
        'replyTos': [
          {
            'chatUUID': 'chat-a',
            'subID': 1,
            'messageID': 3,
            'rangeStart': 0,
            'rangeEnd': 4,
          },
          'nope',
        ],
        'files': [
          {
            'uuid': 'file-1',
            'name': 'a.png',
            'mimeType': 'image/png',
            'size': 12,
            'ref': 's3://bucket/a.png',
            'waveform': [1, 2, 3],
            'duration': 300,
          },
          {'uuid': 'file-2'},
        ],
        'reads': [
          {'userUUID': 'bob', 'readAt': '2026-01-02T00:00:00Z'},
          {'userUUID': '   '},
          'nope',
        ],
        'reactions': [
          {
            'userUUID': 'bob',
            'reaction': '👍',
            'created_at': '2026-01-02T00:00:00Z',
          },
          {'userUUID': 'bob', 'reaction': '  '},
        ],
      });

      expect(ok, isTrue);
      expect(await count('message_reply'), 1);
      expect(await count('message_read'), 1);
      expect(await count('reaction_message'), 1);
      expect(await count('message_files'), 1);

      final file = (await executor.rawQuery(
        'SELECT * FROM file WHERE uuid = ?;',
        ['file-1'],
      )).single;
      expect(file['name'], 'a.png');
      expect(file['mimeType'], 'image/png');
      expect(file['size'], 12);
      expect(file['waveform'], '[1,2,3]');
      expect(file['duration'], 300);
    });

    test('accepts the legacy field names', () async {
      final ok = await db.message.add({
        'messageID': '9',
        'chat_uuid': 'chat-a',
        'userUUID': 'bob',
        'content': 'legacy',
      });

      expect(ok, isTrue);
      final row = (await executor.rawQuery(
        'SELECT * FROM message WHERE id = 9;',
      )).single;
      expect(row['id'], 9);
      expect(row['senderUUID'], 'bob');
    });

    test('returns false when a value cannot be written', () async {
      final ok = await db.message.add({
        ...baseMessage(5),
        'content': {'not': 'a string'},
      });

      expect(ok, isFalse);
    });
  });

  group('addMultiple', () {
    test('returns false for an empty list', () async {
      expect(await db.message.addMultiple(const []), isFalse);
    });

    test('skips entries that are not maps or lack ids', () async {
      final ok = await db.message.addMultiple([
        'nope',
        {'id': 1},
        baseMessage(2),
      ]);

      expect(ok, isTrue);
      expect(await count('message'), 1);
    });

    test('stores related rows for every message', () async {
      final ok = await db.message.addMultiple([
        {
          ...baseMessage(10),
          'edited': true,
          'pinned': true,
          'pinnedAt': '2026-01-03T00:00:00Z',
          'pinnedBy': 'alice',
          'replyTos': [
            {
              'chatUUID': 'chat-a',
              'subID': 0,
              'messageID': 9,
              'rangeStart': 1,
              'rangeEnd': 2,
            },
          ],
          'files': [
            {
              'uuid': 'file-10',
              'name': 'voice.ogg',
              'mimeType': 'audio/ogg',
              'size': 44,
              'waveform': '[9,8]',
              'duration': 900,
            },
          ],
          'reads': [
            {'userUUID': 'bob'},
          ],
          'reactions': [
            {'userUUID': 'bob', 'reaction': '❤️'},
          ],
        },
        baseMessage(11),
      ]);

      expect(ok, isTrue);
      expect(await count('message'), 2);
      expect(await count('edited_message'), 1);
      expect(await count('pinned_message'), 1);
      expect(await count('message_reply'), 1);
      expect(await count('file'), 1);
      expect(await count('message_files'), 1);
      expect(await count('message_read'), 1);
      expect(await count('reaction_message'), 1);
    });

    test('skips malformed reply, read, reaction and file entries', () async {
      final ok = await db.message.addMultiple([
        {
          ...baseMessage(12),
          'replyTos': [
            {'messageID': 11},
            {'chatUUID': 'chat-a', 'messageID': 0},
          ],
          'reads': [
            {'userUUID': ''},
          ],
          'reactions': [
            {'userUUID': 'bob'},
          ],
          'files': [
            {'name': 'no-uuid'},
          ],
        },
      ]);

      expect(ok, isTrue);
      expect(await count('message_reply'), 0);
      expect(await count('message_read'), 0);
      expect(await count('reaction_message'), 0);
      expect(await count('file'), 0);
    });

    test('chunks large batches into multiple inserts', () async {
      final messages = [
        for (var i = 0; i < 300; i++)
          {
            ...baseMessage(1000 + i),
            'files': [
              {
                'uuid': 'bulk-$i',
                'name': 'bulk-$i.bin',
                'mimeType': 'application/octet-stream',
                'size': i,
              },
            ],
          },
      ];

      final ok = await db.message.addMultiple(messages);

      expect(ok, isTrue);
      expect(await count('message'), 300);
      expect(await count('file'), 300);
      expect(await count('message_files'), 300);
    });

    test('returns false when a row cannot be written', () async {
      final ok = await db.message.addMultiple([
        {...baseMessage(13), 'content': <String, Object>{'x': Object()}},
      ]);

      expect(ok, isFalse);
    });
  });

  group('edit', () {
    setUp(() async {
      await db.message.add({
        ...baseMessage(20),
        'files': [
          {
            'uuid': 'old-file',
            'name': 'old.txt',
            'mimeType': 'text/plain',
            'size': 3,
            'ref': 's3://bucket/old.txt',
          },
        ],
      });
    });

    test('updates the content and records the edit', () async {
      final ok = await db.message.edit('chat-a', 0, 20, 'new content');

      expect(ok, isTrue);
      final row = (await executor.rawQuery(
        'SELECT content FROM message WHERE id = 20;',
      )).single;
      expect(row['content'], 'new content');
      expect(await count('edited_message'), 1);
    });

    test('keeps the content when none is given', () async {
      final ok = await db.message.edit('chat-a', 0, '20', null);

      expect(ok, isTrue);
      final row = (await executor.rawQuery(
        'SELECT content FROM message WHERE id = 20;',
      )).single;
      expect(row['content'], 'message 20');
      expect(await count('edited_message'), 1);
    });

    test('adds, updates and removes file associations', () async {
      final ok = await db.message.edit(
        'chat-a',
        0,
        20,
        null,
        files: [
          {'uuid': 'old-file', 'uri': 's3://bucket/renewed.txt'},
          {
            'uuid': 'new-file',
            'name': 'voice.ogg',
            'mime_type': 'audio/ogg',
            'size': 999,
            'duration': 1200,
            'waveform': [4, 5],
          },
        ],
      );

      expect(ok, isTrue);
      expect(await count('message_files'), 2);
      final old = (await executor.rawQuery(
        'SELECT * FROM file WHERE uuid = ?;',
        ['old-file'],
      )).single;
      expect(old['ref'], 's3://bucket/renewed.txt');
      final added = (await executor.rawQuery(
        'SELECT * FROM file WHERE uuid = ?;',
        ['new-file'],
      )).single;
      expect(added['mimeType'], 'audio/ogg');
      expect(added['duration'], 1200);
      expect(added['waveform'], '[4,5]');

      final removed = await db.message.edit(
        'chat-a',
        0,
        20,
        null,
        files: [
          {'uuid': 'new-file'},
        ],
      );

      expect(removed, isTrue);
      final links = await executor.rawQuery(
        'SELECT fileUUID FROM message_files WHERE messageID = 20;',
      );
      expect(links.map((r) => r['fileUUID']), ['new-file']);
    });

    test('skips files without a uuid and keeps nothing linked', () async {
      final ok = await db.message.edit(
        'chat-a',
        0,
        20,
        null,
        files: [
          'nope',
          {'name': 'anonymous.txt'},
        ],
      );

      expect(ok, isTrue);
      // Entries without a uuid are ignored, so the previous link is removed
      // by the "not in the incoming list" pass.
      expect(await count('message_files'), 0);
      expect(await count('file'), 1);
    });

    test('returns false when a file cannot be written', () async {
      final ok = await db.message.edit(
        'chat-a',
        0,
        20,
        'ignored',
        files: [
          {
            'uuid': 'broken',
            'waveform': <String, Object>{'bad': Object()},
          },
        ],
      );

      expect(ok, isFalse);
    });
  });

  group('delete', () {
    test('removes the message', () async {
      await db.message.add(baseMessage(30));

      expect(await db.message.delete('chat-a', 0, 30), isTrue);
      expect(await count('message'), 0);
    });

    test('returns true for a message that is not stored', () async {
      expect(await db.message.delete('chat-a', 0, 404), isTrue);
    });
  });
}
