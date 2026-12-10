import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase app;
  late UserRepository users;

  setUp(() async {
    app = AppDatabase.instance;
    await app.initialize(inMemory: true);
    await app.clear();
    users = UserRepository(app.message.db);
  });

  tearDown(() async {
    await app.close();
  });

  test('the guard throws until a database is set', () async {
    final repo = UserRepository();

    expect(() => repo.db, throwsStateError);
    expect(await repo.add({'uuid': 'u1', 'name': 'A'}), isFalse);
    expect(
      await repo.addMultiple([
        {'uuid': 'u1', 'name': 'A'},
      ]),
      isFalse,
    );

    repo.setDb(app.message.db);
    expect(await repo.add({'uuid': 'u1', 'name': 'A'}), isTrue);
  });

  test('add rejects a user without uuid or name', () async {
    expect(await users.add({}), isFalse);
    expect(await users.add({'uuid': 'u1'}), isFalse);
    expect(await users.add({'name': 'NoId'}), isFalse);
  });

  test('add writes the columns, the customization and the handle', () async {
    final ok = await users.add({
      'uuid': 'u1',
      'name': 'Alice',
      'surname': 'Bianchi',
      'biography': 'hi',
      'lastActive': '2026-01-02T10:00:00Z',
      'cardColor': {'a': 1},
      'nameColor': '#fff',
      'handle': 'alice',
      'customization': {'cardEffect': 'glow', 'nameFont': 'serif'},
    });

    expect(ok, isTrue);
    final row = (await users.get.byUUID('u1'))!;
    expect(row['surname'], 'Bianchi');
    expect(row['biography'], 'hi');
    expect(row['lastActive'], '2026-01-02T10:00:00Z');
    expect(row['cardColor'], '{"a":1}');
    expect(row['nameColor'], '#fff');
    expect(row['cardEffect'], 'glow');
    expect(row['nameFont'], 'serif');
    expect(row['handle'], 'alice');
  });

  test('add merges into an existing row', () async {
    await users.add({'uuid': 'u1', 'name': 'Alice', 'biography': 'old'});
    await users.add({'uuid': 'u1', 'name': 'Alice 2'});

    final row = (await users.get.byUUID('u1'))!;
    expect(row['name'], 'Alice 2');
    expect(row['biography'], 'old');
  });

  test('addMultiple handles empty and non-map entries', () async {
    expect(await users.addMultiple([]), isFalse);

    expect(
      await users.addMultiple([
        'skip me',
        {'uuid': 'u1', 'name': 'A'},
        {'uuid': 'u2', 'name': 'B'},
      ]),
      isTrue,
    );

    final all = await users.get.all();
    final uuids = all.map((r) => r['uuid']).toSet();
    expect(uuids, containsAll(['u1', 'u2']));
  });

  test('byUUID returns null for a missing user', () async {
    expect(await users.get.byUUID('ghost'), isNull);
  });

  test('byHandle resolves the user and its handle', () async {
    await users.add({'uuid': 'u1', 'name': 'Alice', 'handle': 'alice'});

    expect(await users.get.byHandle('ghost'), isNull);
    final row = (await users.get.byHandle('alice'))!;
    expect(row['uuid'], 'u1');
    expect(row['handle'], 'alice');
  });

  test('all joins the handle of every user', () async {
    await users.add({'uuid': 'u1', 'name': 'A', 'handle': 'a'});
    await users.add({'uuid': 'u2', 'name': 'B'});

    final rows = await users.get.all();
    final byUUID = {for (final r in rows) r['uuid']: r};

    expect(rows.length, greaterThanOrEqualTo(2));
    expect(byUUID['u1']!['handle'], 'a');
    expect(byUUID['u2']!['handle'], isNull);
  });

  test('getAllEventsIDs collects chats, subs and users', () async {
    await users.add({'uuid': 'u1', 'name': 'A'});

    final ids = await users.update.getAllEventsIDs();

    expect(ids['chats'], isA<List<dynamic>>());
    expect((ids['users'] as List).map((u) => u['userUUID']), contains('u1'));
  });

  test('profile fields update and reject an empty user', () async {
    await users.add({'uuid': 'u1', 'name': 'A'});

    expect(await users.profile.name.update('', 'x'), isFalse);
    expect(await users.profile.name.update('u1', 'Alice'), isTrue);
    expect(await users.profile.biography.update('u1', 'bio'), isTrue);
    expect(await users.profile.cardBorder.update('u1', 'thin'), isTrue);

    final row = (await users.get.byUUID('u1'))!;
    expect(row['name'], 'Alice');
    expect(row['biography'], 'bio');
    expect(row['cardBorder'], 'thin');
  });

  test('profile picture updates, reads and clears', () async {
    await users.add({'uuid': 'u1', 'name': 'A'});

    expect(await users.profile.picture.update('u1', ''), isFalse);
    expect(await users.profile.picture.update('', 'p1'), isFalse);
    expect(await users.profile.picture.update('u1', 'p1'), isTrue);
    expect(await users.profile.picture.get('u1'), 'p1');
    expect(await users.profile.picture.get('ghost'), isNull);
    expect(await users.profile.picture.clear(''), isFalse);
    expect(await users.profile.picture.clear('u1'), isTrue);
    expect(await users.profile.picture.get('u1'), isNull);
  });

  test('the profile guard throws without a database', () {
    final profile = ProfileRepository();
    expect(() => profile.db, throwsStateError);
  });
}
