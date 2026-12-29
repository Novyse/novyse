import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;
  late MessageEnrichment enrich;

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
    enrich = MessageEnrichment(() => db.message.db);
    await db.user.add({'uuid': 'u1', 'name': 'Alice', 'handle': 'alice'});
    await db.user.add({'uuid': 'u2', 'name': 'Bob', 'handle': 'bob'});
    await db.chat.add({'uuid': 'c1', 'type': 'GROUP'});
    await db.chat.add({'uuid': 'c2', 'type': 'GROUP'});
  });

  tearDown(() async {
    if (db.isOpen) await db.close();
  });

  Map<String, dynamic> raw(
    int id, {
    String chatUUID = 'c1',
    int subID = 0,
    String sender = 'u1',
    String? content,
  }) => {
    'id': id,
    'chatUUID': chatUUID,
    'subID': subID,
    'senderUUID': sender,
    'content': content ?? 'message $id',
  };

  Future<void> insert(
    int id, {
    String chatUUID = 'c1',
    int subID = 0,
    String sender = 'u1',
    String? createdAt,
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

  test('addInfos enriches one message with all its parts', () async {
    await insert(2, sender: 'u2');
    await db.message.add({
      'id': 1,
      'chatUUID': 'c1',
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
          'chatUUID': 'c1',
          'subID': 0,
          'messageID': 2,
          'rangeStart': 0,
          'rangeEnd': 4,
        },
      ],
    });
    await db.message.reaction.add(
      'c1',
      0,
      1,
      '❤️',
      '2026-01-01T10:06:00.000Z',
      'u1',
    );
    await db.message.read.add('c1', 0, 2, 'u3', '2026-01-01T10:07:00.000Z');
    await db.message.edit('c1', 0, 2, 'edited');
    await db.message.pin.add('c1', 0, 2);
    await db.message.favorite.add('c1', 0, 2);

    final first = raw(1);
    await enrich.addInfos(first);

    final reply = (first['replyTos'] as List).single as Map;
    expect(reply['chatUUID'], 'c1');
    expect(reply['messageID'], 2);
    expect(reply['rangeStart'], 0);
    expect(reply['rangeEnd'], 4);
    expect(first['repliedFroms'], isEmpty);

    final reactions = first['reactions'] as List;
    expect(reactions, hasLength(2));
    final thumbs =
        reactions.firstWhere((r) => (r as Map)['emoji'] == '👍') as Map;
    expect(thumbs['userUUIDs'], ['u2']);
    expect((thumbs['details'] as List).single['userUUID'], 'u2');
    final heart =
        reactions.firstWhere((r) => (r as Map)['emoji'] == '❤️') as Map;
    expect(heart['userUUIDs'], ['u1']);

    final reads = first['reads'] as List;
    expect(reads.map((r) => (r as Map)['userUUID']), containsAll(['u2', 'u3']));

    final file = (first['files'] as List).single as Map;
    expect(file['uuid'], 'file-1');
    expect(file['waveform'], [0.1, 0.2]);

    expect(first['edited'], isFalse);
    expect(first['pinned'], isFalse);
    expect(first['favorited'], isFalse);

    final second = raw(2, sender: 'u2');
    await enrich.addInfos(second);
    expect(second['replyTos'], isEmpty);
    expect((second['repliedFroms'] as List).single['messageID'], 1);
    // The sender never appears among reads of their own message.
    expect((second['reads'] as List).map((r) => (r as Map)['userUUID']), [
      'u3',
    ]);
    expect(second['edited'], isTrue);
    expect(second['pinned'], isTrue);
    expect(second['favorited'], isTrue);
  });

  test('addInfosBatch groups by conversation and does not leak rows', () async {
    // Same id 1 in two conversations: relations must not mix.
    await insert(1, subID: 0, sender: 'u1');
    await insert(2, subID: 0, sender: 'u2');
    await insert(1, subID: 1, sender: 'u2');
    await db.message.add({
      'id': 1,
      'chatUUID': 'c1',
      'subID': 0,
      'senderUUID': 'u1',
      'content': 'replaced',
      'created_at': '2026-01-01T10:01:00.000Z',
      'replyTos': [
        {
          'chatUUID': 'c1',
          'subID': 0,
          'messageID': 2,
          'rangeStart': 1,
          'rangeEnd': 3,
        },
      ],
      'reactions': [
        {'reaction': '👍', 'userUUID': 'u2'},
      ],
    });
    await db.message.reaction.add(
      'c1',
      1,
      1,
      '🔥',
      '2026-01-01T10:05:00.000Z',
      'u1',
    );

    final firstSub0 = raw(1, subID: 0, sender: 'u1');
    final secondSub0 = raw(2, subID: 0, sender: 'u2');
    final firstSub1 = raw(1, subID: 1, sender: 'u2');
    final noConversation = raw(3, chatUUID: '', subID: 0);

    await enrich.addInfosBatch([
      firstSub0,
      secondSub0,
      firstSub1,
      noConversation,
    ]);

    expect((firstSub0['replyTos'] as List).single['messageID'], 2);
    expect((firstSub0['reactions'] as List).single['emoji'], '👍');
    expect((secondSub0['repliedFroms'] as List).single['messageID'], 1);
    expect(secondSub0['reactions'], isEmpty);

    expect(firstSub1['replyTos'], isEmpty);
    expect(firstSub1['repliedFroms'], isEmpty);
    expect((firstSub1['reactions'] as List).single['emoji'], '🔥');

    expect(noConversation['replyTos'], isEmpty);
    expect(noConversation['repliedFroms'], isEmpty);
    expect(noConversation['reactions'], isEmpty);
    expect(noConversation['reads'], isEmpty);
    expect(noConversation['files'], isEmpty);
    expect(noConversation['edited'], isFalse);
    expect(noConversation['pinned'], isFalse);
    expect(noConversation['favorited'], isFalse);
  });

  test(
    'addInfosBatch keeps the latest read per reader and skips the sender',
    () async {
      await db.message.add({
        'id': 1,
        'chatUUID': 'c1',
        'subID': 0,
        'senderUUID': 'u1',
        'content': 'one',
        'created_at': '2026-01-01T10:01:00.000Z',
      });
      await db.message.add({
        'id': 2,
        'chatUUID': 'c1',
        'subID': 0,
        'senderUUID': 'u2',
        'content': 'two',
        'created_at': '2026-01-01T10:02:00.000Z',
      });
      await db.message.add({
        'id': 3,
        'chatUUID': 'c1',
        'subID': 0,
        'senderUUID': 'u2',
        'content': 'three',
        'created_at': '2026-01-01T10:03:00.000Z',
      });
      await db.message.read.add('c1', 0, 2, 'u3', '2026-01-01T10:04:00.000Z');
      await db.message.read.add('c1', 0, 3, 'u3', '2026-01-01T10:06:00.000Z');
      await db.message.read.add('c1', 0, 3, 'u1', '2026-01-01T10:05:00.000Z');
      // A read row by the sender of message 2 must be ignored for message 2.
      await db.message.read.add('c1', 0, 3, 'u2', '2026-01-01T10:07:00.000Z');

      final messages = [
        raw(1, sender: 'u1'),
        raw(2, sender: 'u2'),
        raw(3, sender: 'u2'),
      ];
      await enrich.addInfosBatch(messages);

      final reads1 = (messages[0]['reads'] as List).cast<Map>();
      // u1 is the sender of message 1, so their read row is excluded.
      expect(reads1.map((r) => r['userUUID']), unorderedEquals(['u2', 'u3']));
      final reader3 = reads1.firstWhere((r) => r['userUUID'] == 'u3');
      expect(reader3['readAt'], '2026-01-01T10:06:00.000Z');

      final reads2 = (messages[1]['reads'] as List).cast<Map>();
      expect(reads2.map((r) => r['userUUID']), unorderedEquals(['u1', 'u3']));
      final reads3 = (messages[2]['reads'] as List).cast<Map>();
      expect(reads3.map((r) => r['userUUID']), unorderedEquals(['u1', 'u3']));
      expect(
        reads3.firstWhere((r) => r['userUUID'] == 'u3')['readAt'],
        '2026-01-01T10:06:00.000Z',
      );
    },
  );

  test(
    'addInfosBatch decodes waveforms and keeps invalid ones as text',
    () async {
      await db.message.add({
        'id': 1,
        'chatUUID': 'c1',
        'subID': 0,
        'senderUUID': 'u1',
        'content': 'one',
        'created_at': '2026-01-01T10:01:00.000Z',
        'files': [
          {
            'uuid': 'file-good',
            'name': 'good.m4a',
            'mimeType': 'audio/aac',
            'waveform': [0.25, 0.75],
          },
          {
            'uuid': 'file-bad',
            'name': 'bad.m4a',
            'mimeType': 'audio/aac',
            'waveform': 'not-json',
          },
        ],
      });

      final message = raw(1);
      await enrich.addInfosBatch([message]);

      final files = (message['files'] as List).cast<Map>();
      expect(files, hasLength(2));
      final good = files.firstWhere((f) => f['uuid'] == 'file-good');
      expect(good['waveform'], [0.25, 0.75]);
      final bad = files.firstWhere((f) => f['uuid'] == 'file-bad');
      expect(bad['waveform'], 'not-json');
    },
  );

  test('addInfosBatch preserves known flags and accepts empty input', () async {
    await insert(1, sender: 'u1');
    await db.message.edit('c1', 0, 1, 'updated');
    await db.message.pin.add('c1', 0, 1);
    await db.message.favorite.add('c1', 0, 1);

    await enrich.addInfosBatch([]);
    await enrich.addInfosBatch([
      {'id': 1, 'chatUUID': 'c1', 'subID': 0, 'senderUUID': 'u1'},
    ]);

    final known = {
      'id': 1,
      'chatUUID': 'c1',
      'subID': 0,
      'senderUUID': 'u1',
      'edited': false,
      'pinned': true,
      'favorited': true,
    };
    await enrich.addInfosBatch([known]);

    // Provided flags are trusted (skip the lookup queries).
    expect(known['edited'], isFalse);
    expect(known['pinned'], isTrue);
    expect(known['favorited'], isTrue);
  });
}
