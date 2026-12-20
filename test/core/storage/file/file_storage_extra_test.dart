import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/file/file_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late Directory userDir;
  late FileStorage storage;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('novyse_fs_extra_');
    userDir = Directory('${root.path}/user1')..createSync(recursive: true);
    storage = FileStorage.instance;
    storage.setCustomStoragePath(root.path);
    storage.setCurrentUser('user1');
  });

  tearDown(() async {
    storage.setCustomStoragePath(null);
    storage.setCurrentUser(null);
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  group('empty references are rejected before touching the disk', () {
    test('read, getBytes, exists, getSize and delete', () async {
      expect(await storage.read(''), isNull);
      expect(await storage.getBytes(''), isNull);
      expect(await storage.exists(''), isFalse);
      expect(await storage.getSize(''), isNull);
      expect(await storage.delete(''), isFalse);
      expect(storage.getBytesSync(''), isNull);
    });
  });

  group('reads by path, uri or key', () {
    test('an absolute path resolves to its file uri', () async {
      final file = File('${userDir.path}/abs.bin')..writeAsBytesSync([9]);

      final uri = await storage.read(file.path);

      expect(uri, file.uri.toString());
      expect(await storage.getBytes(file.path), [9]);
      expect(await storage.exists(file.path), isTrue);
    });

    test('a file:// uri is accepted', () async {
      final file = File('${userDir.path}/uri.bin')..writeAsBytesSync([1, 2]);

      expect(await storage.getBytes(file.uri.toString()), [1, 2]);
      expect(await storage.getSize(file.uri.toString()), 2);
    });

    test('a key resolves inside the user folder', () async {
      File('${userDir.path}/key.bin').writeAsBytesSync([5]);

      expect(await storage.exists('key.bin'), isTrue);
      expect(await storage.getBytes('key.bin'), [5]);
    });

    test('a missing key is null, not an error', () async {
      expect(await storage.read('nope.bin'), isNull);
      expect(await storage.getBytes('nope.bin'), isNull);
      expect(await storage.getSize('nope.bin'), isNull);
      expect(await storage.delete('nope.bin'), isFalse);
    });
  });

  group('saving', () {
    test('byUri copies the source under the key', () async {
      final source = File('${root.path}/source.bin')..writeAsBytesSync([3, 4]);
      final saved = await storage.save.byUri(source.uri.toString(), 'copy.bin');

      expect(saved.ref, 'copy.bin');
      expect(saved.size, 2);
      expect(File('${userDir.path}/copy.bin').readAsBytesSync(), [3, 4]);
    });

    test('byUri falls back to the file name as key', () async {
      final source = File('${root.path}/named.bin')..writeAsBytesSync([1]);

      final saved = await storage.save.byUri(source.uri.toString());

      expect(saved.ref, 'named.bin');
    });

    test('byUri overwrites an existing key', () async {
      File('${userDir.path}/old.bin').writeAsBytesSync([1, 1, 1]);
      final source = File('${root.path}/new.bin')..writeAsBytesSync([7]);

      final saved = await storage.save.byUri(source.uri.toString(), 'old.bin');

      expect(saved.size, 1);
      expect(File('${userDir.path}/old.bin').readAsBytesSync(), [7]);
    });

    test('an empty uri or empty bytes is an argument error', () async {
      expect(() => storage.save.byUri(''), throwsArgumentError);
      expect(() => storage.save.byBytes(const []), throwsArgumentError);
    });

    test('a missing source file throws instead of writing nothing', () async {
      await expectLater(
        storage.save.byUri('${root.path}/ghost.bin'),
        throwsA(isA<FileSystemException>()),
      );
    });
  });

  group('clearing', () {
    test('clearCurrentUser empties only the active user folder', () async {
      File('${userDir.path}/a.bin').writeAsBytesSync([1]);
      final other = Directory('${root.path}/user2')..createSync(recursive: true);
      File('${other.path}/b.bin').writeAsBytesSync([2]);

      await storage.clearCurrentUser();

      expect(await storage.exists('a.bin'), isFalse);
      expect(File('${other.path}/b.bin').existsSync(), isTrue);
    });

    test('clearForUser wipes another account and keeps the selection', () async {
      final other = Directory('${root.path}/user2')..createSync(recursive: true);
      File('${other.path}/c.bin').writeAsBytesSync([3]);
      File('${userDir.path}/mine.bin').writeAsBytesSync([4]);

      await storage.clearForUser('user2');

      expect(File('${other.path}/c.bin').existsSync(), isFalse);
      expect(File('${userDir.path}/mine.bin').existsSync(), isTrue);
      expect(storage.currentUserUUID, 'user1');
    });

    test('clearAll empties the storage folder', () async {
      File('${userDir.path}/e.bin').writeAsBytesSync([6]);

      await storage.clearAll();

      expect(File('${userDir.path}/e.bin').existsSync(), isFalse);
      expect(userDir.existsSync(), isTrue);
    });

    test('a user switch moves the resolved folder', () async {
      await storage.save.byBytes([1], 'shared.bin');
      storage.setCurrentUser('user2');

      expect(await storage.exists('shared.bin'), isFalse);
    });

    test('a null user clears the custom root folder', () async {
      File('${root.path}/shared.bin').writeAsBytesSync([1]);
      storage.setCurrentUser(null);

      expect(await storage.exists('shared.bin'), isTrue);
      await storage.clearAll();
      expect(File('${root.path}/shared.bin').existsSync(), isFalse);
      expect(root.existsSync(), isTrue);
    });

    test('byBytes generates a key when none is given', () async {
      final saved = await storage.save.byBytes([1, 2, 3]);

      expect(saved.size, 3);
      expect(saved.ref, isNotEmpty);
      expect(await storage.getBytes(saved.ref), [1, 2, 3]);
    });
  });

  group('filesystem failures are reported safely', () {
    test('invalid path characters are caught by every reader', () async {
      const bad = 'bad\u0000name';

      expect(await storage.exists(bad), isFalse);
      expect(await storage.getBytes(bad), isNull);
      expect(await storage.getSize(bad), isNull);
      expect(await storage.delete(bad), isFalse);
    });

    test('without a custom root the platform folders are used', () async {
      storage.setCustomStoragePath(null);
      storage.setCurrentUser('fallback_user');

      final saved = await storage.save.byBytes([4, 5], 'fallback.bin');
      expect(await storage.getBytes(saved.ref), [4, 5]);

      await storage.clearCurrentUser();
      expect(await storage.exists(saved.ref), isFalse);
    });
  });
}
