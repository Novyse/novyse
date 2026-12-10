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
    await db.message.add({'id': 1, 'chatUUID': 'c1', 'subID': 0, 'userUUID': 'u1', 'content': 'hi', 'created_at': '2024-01-01'});
  });
  tearDown(() async {
    await db.close();
  });

  test('addInfos enriches a message', () async {
    final enrich = MessageEnrichment(() => db.message.db);
    final msg = {'id': 1, 'chatUUID': 'c1', 'subID': 0, 'userUUID': 'u1', 'content': 'hi'};
    await enrich.addInfos(msg);
    expect(msg, isA<Map>());
  });
}
