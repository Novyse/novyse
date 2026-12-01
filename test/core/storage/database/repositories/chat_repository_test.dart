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
  });

  tearDown(() async {
    await db.close();
  });

  group('database guard', () {
    test('throws when the repository is used without a database', () {
      final repo = ChatRepository();

      expect(() => repo.db, throwsStateError);
    });

    test('updateInfo fails gracefully without a database', () async {
      final repo = ChatRepository();

      expect(await repo.updateInfo('chat-1', name: 'x'), isFalse);
    });
  });

  group('add', () {
    test('rejects a chat without uuid or type', () async {
      expect(await db.chat.add({'type': 'GROUP'}), isFalse);
      expect(await db.chat.add({'uuid': 'chat-1'}), isFalse);
    });

    test('stores the chat fields', () async {
      final ok = await db.chat.add({
        'uuid': 'chat-1',
        'type': 'GROUP',
        'name': 'Alpha',
        'description': 'A group',
        'profilePictureUUID': 'pic-1',
        'eventID': 7,
      });

      expect(ok, isTrue);
      final chat = (await db.chat.get.all()).single;
      expect(chat['name'], 'Alpha');
      expect(chat['description'], 'A group');
      expect(chat['profilePictureUUID'], 'pic-1');
      expect(chat['eventID'], 7);
    });

    test('stores the handle', () async {
      await db.chat.add({
        'uuid': 'chat-1',
        'type': 'GROUP',
        'name': 'Alpha',
        'handle': 'alpha',
      });

      expect(await db.handle.get.by.uuid('chat', 'chat-1'), 'alpha');
    });

    test('stores members given as strings or maps', () async {
      await db.user.add({'uuid': 'u1', 'name': 'One', 'handle': 'u1'});
      await db.user.add({'uuid': 'u2', 'name': 'Two', 'handle': 'u2'});

      await db.chat.add({
        'uuid': 'chat-1',
        'type': 'GROUP',
        'members': [
          'u1',
          {'uuid': 'u2', 'roleIDs': [2], 'joinedAt': '2026-01-01T00:00:00Z'},
        ],
      });

      final members = await db.chat.member.get.by.chatUUID('chat-1');
      expect(members.map((m) => m['uuid']).toSet(), {'u1', 'u2'});
      expect(
        members.firstWhere((m) => m['uuid'] == 'u2')['roleIDs'],
        [2],
      );
    });

    test('stores roles and decodes the JSON color', () async {
      await db.chat.add({
        'uuid': 'chat-1',
        'type': 'GROUP',
        'roles': [
          {'id': 1, 'name': 'Owner', 'permission': '255', 'level': 100},
          {
            'id': 2,
            'name': 'Admin',
            'permission': '3',
            'level': 50,
            'color': {'start': '#fff', 'end': '#000'},
          },
          {'id': 3, 'name': 'User', 'permission': '1', 'level': 1, 'color': '#F00'},
        ],
      });

      final roles = ((await db.chat.get.all()).single['roles'] as List)
          .cast<Map>();
      expect(roles, hasLength(3));
      expect(roles[1]['color'], {'start': '#fff', 'end': '#000'});
      expect(roles[2]['color'], '#F00');
    });

    test('stores subs with their ids and types', () async {
      await db.chat.add({
        'uuid': 'chat-1',
        'type': 'FORUM',
        'subs': [
          {'id': 0, 'name': 'General', 'type': 'MIXED'},
          {'id': 5, 'name': 'Dev', 'type': 'ANNOUNCE'},
        ],
      });

      final subs = ((await db.chat.get.all()).single['subs'] as List)
          .cast<Map>();
      expect(subs.map((s) => s['id']), [0, 5]);
      expect(subs[1]['type'], 'ANNOUNCE');
    });

    test('ignores malformed role and sub entries', () async {
      await db.chat.add({
        'uuid': 'chat-1',
        'type': 'GROUP',
        'roles': ['nope', 3],
        'subs': ['nope'],
      });

      final chat = (await db.chat.get.all()).single;
      expect(chat['roles'], isEmpty);
      expect(chat['subs'], isEmpty);
    });

    test('pins the messages declared on the chat', () async {
      await db.chat.add({'uuid': 'chat-1', 'type': 'GROUP'});
      await db.user.add({'uuid': 'u1', 'name': 'One', 'handle': 'u1'});
      await db.message.add({
        'id': 10,
        'chatUUID': 'chat-1',
        'subID': 0,
        'senderUUID': 'u1',
        'content': 'pinned',
      });

      final ok = await db.chat.add({
        'uuid': 'chat-1',
        'type': 'GROUP',
        'pinnedMessages': [
          {'messageID': 10, 'subID': 0, 'pinnedAt': '2026-01-02T00:00:00Z'},
        ],
      });

      expect(ok, isTrue);
      final pinned = await db.message.pin.get('chat-1');
      expect(pinned.single['messageID'], 10);
      final chat = (await db.chat.get.all()).single;
      expect((chat['pinnedMessages'] as List), hasLength(1));
    });
  });

  group('addMultiple', () {
    test('returns false for an empty list', () async {
      expect(await db.chat.addMultiple(const []), isFalse);
    });

    test('skips entries without uuid or type', () async {
      final ok = await db.chat.addMultiple([
        {'name': 'no uuid'},
        'nope',
        {'uuid': 'chat-1', 'type': 'GROUP', 'name': 'Kept'},
      ]);

      expect(ok, isTrue);
      final chats = await db.chat.get.all();
      expect(chats.map((c) => c['uuid']), ['chat-1']);
    });

    test('stores members, roles, subs and handles in batch', () async {
      await db.user.add({'uuid': 'u1', 'name': 'One', 'handle': 'u1'});

      await db.chat.addMultiple([
        {
          'uuid': 'chat-a',
          'type': 'FORUM',
          'name': 'Alpha',
          'handle': 'alpha',
          'members': [
            {'uuid': 'u1', 'roleIDs': [1]},
          ],
          'roles': [
            {'id': 1, 'name': 'Owner', 'permission': '9', 'level': 9},
          ],
          'subs': [
            {'id': 2, 'name': 'Dev', 'type': 'MIXED'},
          ],
        },
        {'uuid': 'chat-b', 'type': 'DM'},
      ]);

      final chats = await db.chat.get.all();
      expect(chats, hasLength(2));
      final alpha = chats.firstWhere((c) => c['uuid'] == 'chat-a');
      expect((alpha['members'] as List), hasLength(1));
      expect((alpha['roles'] as List), hasLength(1));
      expect((alpha['subs'] as List).single['id'], 2);
      expect(alpha['handle'], 'alpha');
    });

    test('pins the messages declared on batched chats', () async {
      await db.chat.add({'uuid': 'chat-a', 'type': 'GROUP'});
      await db.user.add({'uuid': 'u1', 'name': 'One', 'handle': 'u1'});
      await db.message.add({
        'id': 1,
        'chatUUID': 'chat-a',
        'subID': 0,
        'senderUUID': 'u1',
        'content': 'pin me',
      });

      await db.chat.addMultiple([
        {
          'uuid': 'chat-a',
          'type': 'GROUP',
          'pinnedMessages': [
            {'messageID': 1, 'subID': 0},
          ],
        },
      ]);

      expect(await db.message.pin.get('chat-a'), hasLength(1));
    });
  });

  group('updateInfo', () {
    test('rejects empty ids and empty updates', () async {
      await db.chat.add({'uuid': 'chat-1', 'type': 'GROUP', 'name': 'Old'});

      expect(await db.chat.updateInfo('', name: 'x'), isFalse);
      expect(await db.chat.updateInfo('chat-1'), isFalse);
    });

    test('updates only the supplied fields', () async {
      await db.chat.add({
        'uuid': 'chat-1',
        'type': 'GROUP',
        'name': 'Old',
        'profilePictureUUID': 'old-pic',
      });

      expect(await db.chat.updateInfo('chat-1', name: 'New'), isTrue);
      var chat = (await db.chat.get.all()).single;
      expect(chat['name'], 'New');
      expect(chat['profilePictureUUID'], 'old-pic');

      expect(
        await db.chat.updateInfo('chat-1', pictureUUID: 'new-pic'),
        isTrue,
      );
      chat = (await db.chat.get.all()).single;
      expect(chat['name'], 'New');
      expect(chat['profilePictureUUID'], 'new-pic');
    });
  });

  group('sub channels', () {
    setUp(() async {
      await db.chat.add({'uuid': 'chat-1', 'type': 'FORUM'});
    });

    test('adds and updates a sub', () async {
      expect(
        await db.chat.sub.add('chat-1', {
          'id': 3,
          'name': 'Old',
          'type': 'MIXED',
        }),
        isTrue,
      );
      expect(
        await db.chat.sub.update('chat-1', 3, {'name': 'New'}),
        isTrue,
      );

      final subs = ((await db.chat.get.all()).single['subs'] as List)
          .cast<Map>();
      expect(subs.single['name'], 'New');
    });

    test('defaults a missing sub id to zero', () async {
      await db.chat.sub.add('chat-1', {'name': 'General', 'type': 'MIXED'});

      final subs = ((await db.chat.get.all()).single['subs'] as List)
          .cast<Map>();
      expect(subs.single['id'], 0);
    });

    test('removing a sub also deletes its messages', () async {
      await db.user.add({'uuid': 'u1', 'name': 'One', 'handle': 'u1'});
      await db.chat.sub.add('chat-1', {'id': 2, 'name': 'Dev', 'type': 'MIXED'});
      await db.message.add({
        'id': 1,
        'chatUUID': 'chat-1',
        'subID': 2,
        'senderUUID': 'u1',
        'content': 'doomed',
      });

      expect(await db.chat.sub.remove('chat-1', 2), isTrue);

      expect(await db.message.get.by.id('chat-1', 2, 1), isNull);
      final subs = ((await db.chat.get.all()).single['subs'] as List);
      expect(subs.where((s) => (s as Map)['id'] == 2), isEmpty);
    });
  });
}
