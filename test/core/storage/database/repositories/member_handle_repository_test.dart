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
    await db.chat.add({'uuid': 'chat-1', 'type': 'GROUP'});
    await db.user.add({'uuid': 'u1', 'name': 'One', 'handle': 'u1'});
    await db.user.add({'uuid': 'u2', 'name': 'Two', 'handle': 'u2'});
  });

  tearDown(() async {
    await db.close();
  });

  group('MemberRepository guards', () {
    test('add fails without a database', () async {
      final repo = MemberRepository();

      expect(await repo.add('chat-1', 'u1'), isFalse);
    });

    test('remove fails without a database', () async {
      final repo = MemberRepository();

      expect(await repo.remove('chat-1', 'u1'), isFalse);
    });
  });

  group('MemberRepository.add', () {
    test('accepts a user uuid string with no roles', () async {
      expect(await db.chat.member.add('chat-1', 'u1'), isTrue);

      final members = await db.chat.member.get.by.chatUUID('chat-1');
      expect(members.single['uuid'], 'u1');
      expect(members.single['roleIDs'], isEmpty);
      expect(members.single['action'], isNull);
      expect(members.single['joinedAt'], isNotNull);
    });

    test('accepts a map with roleIDs and joinedAt', () async {
      await db.chat.member.add('chat-1', {
        'uuid': 'u2',
        'roleIDs': [1, 2],
        'joinedAt': '2026-01-01T00:00:00Z',
      });

      final members = await db.chat.member.get.by.chatUUID('chat-1');
      expect(members.single['roleIDs'], [1, 2]);
      expect(members.single['joinedAt'], '2026-01-01T00:00:00Z');
    });

    test('accepts the userUUID and roles aliases', () async {
      await db.chat.member.add('chat-1', {
        'userUUID': 'u1',
        'roles': [3],
      });

      final members = await db.chat.member.get.by.chatUUID('chat-1');
      expect(members.single['uuid'], 'u1');
      expect(members.single['roleIDs'], [3]);
    });

    test('rejects missing chat or user ids', () async {
      expect(await db.chat.member.add('', 'u1'), isFalse);
      expect(await db.chat.member.add('chat-1', ''), isFalse);
      expect(await db.chat.member.add('chat-1', <String, dynamic>{}), isFalse);
      expect(await db.chat.member.add('chat-1', 42), isFalse);
    });

    test('ignores a duplicate membership', () async {
      expect(await db.chat.member.add('chat-1', 'u1'), isTrue);
      expect(await db.chat.member.add('chat-1', 'u1'), isTrue);

      expect(await db.chat.member.get.by.chatUUID('chat-1'), hasLength(1));
    });
  });

  group('MemberRepository.addMultiple', () {
    test('returns false for an empty list', () async {
      expect(await db.chat.member.addMultiple(const []), isFalse);
    });

    test('stores the valid entries and skips the rest', () async {
      await db.chat.member.addMultiple([
        'nope',
        {'user': 'u1'},
        {
          'chatUUID': 'chat-1',
          'user': {'uuid': 'u2', 'roleIDs': [5]},
        },
      ]);

      final members = await db.chat.member.get.by.chatUUID('chat-1');
      expect(members.map((m) => m['uuid']), ['u2']);
      expect(members.single['roleIDs'], [5]);
    });
  });

  group('MemberRepository.remove', () {
    test('removes an existing member', () async {
      await db.chat.member.add('chat-1', 'u1');

      expect(await db.chat.member.remove('chat-1', 'u1'), isTrue);
      expect(await db.chat.member.get.by.chatUUID('chat-1'), isEmpty);
    });

    test('accepts a member map', () async {
      await db.chat.member.add('chat-1', 'u1');

      expect(await db.chat.member.remove('chat-1', {'uuid': 'u1'}), isTrue);
    });

    test('rejects missing ids', () async {
      expect(await db.chat.member.remove('', 'u1'), isFalse);
      expect(await db.chat.member.remove('chat-1', ''), isFalse);
    });
  });

  group('MemberGetByRepository.chatUUID', () {
    test('returns an empty list for an empty chat id', () async {
      expect(await db.chat.member.get.by.chatUUID(''), isEmpty);
    });

    test('tolerates a corrupt role ids column', () async {
      await db.rawDb!.insert('member', {
        'userUUID': 'u1',
        'chatUUID': 'chat-1',
        'role_ids': 'not json',
        'joined_at': '2026-01-01T00:00:00Z',
      });

      final members = await db.chat.member.get.by.chatUUID('chat-1');
      expect(members.single['roleIDs'], isEmpty);
    });
  });

  group('HandleRepository guards', () {
    test('reads and writes fail without a database', () async {
      final repo = HandleRepository();

      expect(await repo.get.by.uuid('user', 'u1'), isNull);
      expect(await repo.update.user('u1', 'handle'), isFalse);
      expect(await repo.update.chat('chat-1', 'handle'), isFalse);
      expect(await repo.update.replaceUser('u1', 'handle'), isFalse);
    });
  });

  group('HandleGetByRepository.uuid', () {
    test('resolves user, chat and default handle types', () async {
      await db.handle.update.replaceUser('u1', 'alice');
      await db.handle.update.chat('chat-1', 'alpha');

      expect(await db.handle.get.by.uuid('user', 'u1'), 'alice');
      expect(await db.handle.get.by.uuid('USER', 'u1'), 'alice');
      expect(await db.handle.get.by.uuid('chat', 'chat-1'), 'alpha');
      expect(await db.handle.get.by.uuid('bot', 'nope'), isNull);
      expect(await db.handle.get.by.uuid('other', 'u1'), isNull);
    });
  });

  group('HandleUpdateRepository', () {
    test('rejects empty user or handle', () async {
      expect(await db.handle.update.user('', 'alice'), isFalse);
      expect(await db.handle.update.user('u1', ''), isFalse);
      expect(await db.handle.update.chat('', 'alpha'), isFalse);
      expect(await db.handle.update.chat('chat-1', ''), isFalse);
    });

    test('replaces the previous user handle', () async {
      await db.handle.update.user('u1', 'alice');
      await db.handle.update.replaceUser('u1', 'alice2');

      expect(await db.handle.get.by.uuid('user', 'u1'), 'alice2');
      expect(await db.user.get.byHandle('alice'), isNull);
      expect(await db.user.get.byHandle('alice2'), isNotNull);
    });

    test('moving a handle to another user detaches the previous owner', () async {
      await db.user.add({'uuid': 'u3', 'name': 'Three'});
      await db.handle.update.replaceUser('u1', 'shared');

      expect(await db.handle.update.user('u3', 'shared'), isTrue);
      expect(await db.handle.get.by.uuid('user', 'u3'), 'shared');
      expect(await db.handle.get.by.uuid('user', 'u1'), isNull);
    });
  });
}
