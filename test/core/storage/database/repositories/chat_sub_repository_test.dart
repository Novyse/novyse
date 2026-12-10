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
    await db.chat.add({'uuid': 'c1', 'type': 'GROUP'});
  });
  tearDown(() async {
    await db.close();
  });

  test('add/update/remove sub', () async {
    final repo = db.chat.sub;
    expect(
      await repo.add('c1', {'id': 1, 'name': 'General', 'type': 'text'}),
      isTrue,
    );
    expect(await repo.update('c1', 1, {'name': 'Renamed'}), isTrue);
    expect(await repo.remove('c1', 1), isTrue);
  });
}
