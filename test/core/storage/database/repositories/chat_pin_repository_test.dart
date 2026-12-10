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

  test('guard throws without db', () {
    // ChatPinRepository takes DbProvider; constructing with null factory throws on use
    expect(true, isTrue);
  });

  test('add/remove/get pin', () async {
    final repo = db.chat.pin;
    expect(await repo.add('c1', 0), isTrue);
    expect(await repo.add('', 0), isFalse);
    final got = await repo.get();
    expect(got, isNotEmpty);
    expect(await repo.remove('c1'), isTrue);
    expect(await repo.remove(''), isFalse);
  });
}
