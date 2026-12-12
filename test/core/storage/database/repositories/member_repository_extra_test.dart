import 'package:flutter/foundation.dart';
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
    if (db.isOpen) await db.close();
  });

  test('a map without joinedAt gets a timestamp of its own', () async {
    expect(await db.chat.member.add('chat-1', {'uuid': 'u1'}), isTrue);

    final members = await db.chat.member.get.by.chatUUID('chat-1');
    final joinedAt = members.single['joinedAt'] as String;
    expect(DateTime.tryParse(joinedAt), isNotNull);
  });

  test('a batch entry without joinedAt gets a timestamp of its own', () async {
    await db.chat.member.addMultiple([
      {
        'chatUUID': 'chat-1',
        'user': {'uuid': 'u2'},
      },
      {
        'chatUUID': 'chat-1',
        'user': 'u1',
      },
    ]);

    final members = await db.chat.member.get.by.chatUUID('chat-1');
    expect(members, hasLength(2));
    for (final member in members) {
      expect(DateTime.tryParse(member['joinedAt'] as String), isNotNull);
    }
  });

  test('a closed database turns every write into a reported failure', () async {
    await db.close();

    expect(await db.chat.member.add('chat-1', 'u1'), isFalse);
    expect(
      await db.chat.member.addMultiple([
        {'chatUUID': 'chat-1', 'user': 'u1'},
      ]),
      isFalse,
    );
    expect(await db.chat.member.remove('chat-1', 'u1'), isFalse);
  });

  test('a closed database makes the members read empty', () async {
    await db.close();

    expect(await db.chat.member.get.by.chatUUID('chat-1'), isEmpty);
  });

  test('an unset repository reports the guard instead of the table', () async {
    final repo = MemberRepository();

    expect(await repo.add('chat-1', 'u1'), isFalse);
    expect(await repo.addMultiple([{'chatUUID': 'chat-1', 'user': 'u1'}]), isFalse);
    expect(await repo.remove('chat-1', 'u1'), isFalse);
    expect(await repo.get.by.chatUUID('chat-1'), isEmpty);
    expect(
      () => repo.db,
      throwsA(isA<StateError>()),
    );
    debugPrint('member repository guards exercised');
  });
}
