import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/file/file_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late FileStorage storage;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('fs_test_');
    storage = FileStorage.instance;
    storage.setCustomStoragePath(tmp.path);
    storage.setCurrentUser('user1');
  });

  tearDown(() async {
    storage.setCustomStoragePath(null);
    storage.setCurrentUser(null);
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  group('FileStorage', () {
    test('FileSaveResult.toMap', () {
      final r = FileSaveResult(ref: 'a', size: 5);
      expect(r.toMap(), {'ref': 'a', 'size': 5});
    });

    test('setCustomStoragePath and setCurrentUser cache invalidation', () {
      storage.setCustomStoragePath(tmp.path);
      storage.setCurrentUser('user2');
      expect(storage.currentUserUUID, 'user2');
    });

    test('byBytes saves and read returns uri', () async {
      final res = await storage.save.byBytes([1, 2, 3], 'f.bin');
      expect(res.ref, 'f.bin');
      expect(res.size, 3);
      final uri = await storage.read('f.bin');
      expect(uri, isNotNull);
      final bytes = await storage.getBytes('f.bin');
      expect(bytes, Uint8List.fromList([1, 2, 3]));
      expect(storage.getBytesSync('f.bin'), isNull); // native path, not memory
    });

    test('exists and getSize', () async {
      await storage.save.byBytes([1, 2], 'g.bin');
      expect(await storage.exists('g.bin'), isTrue);
      expect(await storage.exists('nope'), isFalse);
      expect(await storage.getSize('g.bin'), 2);
      expect(await storage.getSize('nope'), isNull);
    });

    test('delete removes the file', () async {
      await storage.save.byBytes([1], 'h.bin');
      expect(await storage.delete('h.bin'), isTrue);
      expect(await storage.exists('h.bin'), isFalse);
      expect(await storage.delete('h.bin'), isFalse);
    });

    test('read empty ref returns null', () async {
      expect(await storage.read(''), isNull);
    });

    test('clearCurrentUser wipes user dir', () async {
      await storage.save.byBytes([1], 'i.bin');
      await storage.clearCurrentUser();
      expect(await storage.exists('i.bin'), isFalse);
    });

    test('clearForUser switches and restores user', () async {
      storage.setCurrentUser('user1');
      await storage.save.byBytes([1], 'j.bin');
      await storage.clearForUser('user2');
      storage.setCurrentUser('user1');
      expect(await storage.exists('j.bin'), isTrue);
    });

    test('getStorage path via byUri copy', () async {
      final src = File('${tmp.path}/src.txt');
      await src.writeAsBytes([9]);
      final res = await storage.save.byUri(src.path, 'copied.txt');
      expect(res.ref, 'copied.txt');
      expect(await storage.exists('copied.txt'), isTrue);
    });
  });
}
