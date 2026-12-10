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
  });
  tearDown(() async {
    await db.close();
  });

  test('guard throws without db', () {
    final repo = EventRepository();
    expect(() => repo.db, throwsStateError);
  });

  test('chat event update', () async {
    final repo = EventRepository(db.message.db);
    // or use db? check if db.event exists
    expect(await repo.chat.update('c1', 5), isTrue);
    expect(await repo.chat.update('', 5), isFalse);
  });

  test('user profile event update', () async {
    final repo = EventRepository(db.message.db);
    expect(await repo.user.profile.update('u1', 3), isTrue);
    expect(await repo.user.profile.update('', 3), isFalse);
  });
}
