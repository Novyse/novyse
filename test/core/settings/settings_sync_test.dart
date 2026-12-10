import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/settings/settings_sync.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    final db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
  });

  tearDown(() async {
    await AppDatabase.instance.close();
  });

  test('applyRemoteValues empty is no-op', () async {
    await SettingsSync.applyRemoteValues({});
  });

  test('applyRemoteValues with unknown keys is no-op', () async {
    await SettingsSync.applyRemoteValues({'unknown_key': 1});
  });
}
