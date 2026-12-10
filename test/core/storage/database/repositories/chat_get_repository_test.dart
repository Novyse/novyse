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
    await db.chat.add({'uuid': 'c1', 'type': 'GROUP', 'name': 'G'});
  });
  tearDown(() async {
    await db.close();
  });

  test('all returns list', () async {
    final rows = await db.chat.get.all();
    expect(rows, isA<List>());
  });

  test('all with localUserUUID', () async {
    final rows = await db.chat.get.all('u1');
    expect(rows, isA<List>());
  });
}
