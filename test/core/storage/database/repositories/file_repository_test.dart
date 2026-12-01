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

  group('guards', () {
    test('adding a file fails without a database', () async {
      final repo = FileRepository();

      expect(await repo.add('f1', 'a.png', 'image/png', 10), isFalse);
    });

    test('reads fail without a database', () async {
      final repo = FileRepository();

      expect(await repo.get.ref('f1'), isNull);
      expect(await repo.get.all('f1'), isNull);
      expect(await repo.get.totalSize(), 0);
    });
  });

  group('add', () {
    test('rejects empty uuid, name or mime type', () async {
      expect(await db.file.add('', 'a.png', 'image/png', 10), isFalse);
      expect(await db.file.add('f1', '', 'image/png', 10), isFalse);
      expect(await db.file.add('f1', 'a.png', '', 10), isFalse);
    });

    test('stores the file metadata', () async {
      expect(
        await db.file.add(
          'f1',
          'a.png',
          'image/png',
          2048,
          ref: 'local/a.png',
          duration: 5,
        ),
        isTrue,
      );

      final file = await db.file.get.all('f1');
      expect(file!['name'], 'a.png');
      expect(file['mimeType'], 'image/png');
      expect(file['size'], 2048);
      expect(file['ref'], 'local/a.png');
      expect(file['duration'], 5);
    });

    test('encodes a waveform list and keeps a string waveform', () async {
      await db.file.add('f1', 'a.m4a', 'audio/mp4', 10, waveform: [0.1, 0.5]);
      await db.file.add('f2', 'b.m4a', 'audio/mp4', 10, waveform: '[0.9]');

      expect((await db.file.get.all('f1'))!['waveform'], [0.1, 0.5]);
      expect((await db.file.get.all('f2'))!['waveform'], [0.9]);
    });

    test('replaces a file with the same uuid', () async {
      await db.file.add('f1', 'old.png', 'image/png', 1);
      await db.file.add('f1', 'new.png', 'image/png', 2);

      final file = await db.file.get.all('f1');
      expect(file!['name'], 'new.png');
      expect(file['size'], 2);
    });
  });

  group('get', () {
    test('returns null for an unknown file', () async {
      expect(await db.file.get.ref('nope'), isNull);
      expect(await db.file.get.all('nope'), isNull);
    });

    test('sums the size of every file', () async {
      await db.file.add('f1', 'a.png', 'image/png', 100);
      await db.file.add('f2', 'b.png', 'image/png', 250);

      expect(await db.file.get.totalSize(), 350);
    });

    test('tolerates a corrupt waveform column', () async {
      await db.rawDb!.insert('file', {
        'uuid': 'f1',
        'name': 'a.m4a',
        'mimeType': 'audio/mp4',
        'size': 10,
        'waveform': 'not json',
      });

      expect((await db.file.get.all('f1'))!['waveform'], 'not json');
    });
  });

  group('update', () {
    test('rejects empty ids', () async {
      expect(await db.file.update.ref('', 'x'), isFalse);
      expect(await db.file.update.duration('', 5), isFalse);
      expect(await db.file.update.waveform('', [1]), isFalse);
    });

    test('rejects a null waveform', () async {
      await db.file.add('f1', 'a.m4a', 'audio/mp4', 10);

      expect(await db.file.update.waveform('f1', null), isFalse);
    });

    test('updates ref, waveform and duration', () async {
      await db.file.add('f1', 'a.m4a', 'audio/mp4', 10);

      expect(await db.file.update.ref('f1', 'new/ref'), isTrue);
      expect(await db.file.update.waveform('f1', [0.2, 0.8]), isTrue);
      expect(await db.file.update.duration('f1', 42), isTrue);

      final file = await db.file.get.all('f1');
      expect(file!['ref'], 'new/ref');
      expect(file['waveform'], [0.2, 0.8]);
      expect(file['duration'], 42);
    });

    test('update.uri is an alias of update.ref', () async {
      await db.file.add('f1', 'a.png', 'image/png', 10);

      expect(await db.file.update.uri('f1', 'file:///tmp/a.png'), isTrue);
      expect(await db.file.get.ref('f1'), 'file:///tmp/a.png');
    });
  });
}
