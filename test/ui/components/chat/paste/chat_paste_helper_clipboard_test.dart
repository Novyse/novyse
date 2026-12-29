import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/queue/queue_manager.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/paste/chat_paste_helper.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:super_clipboard/super_clipboard.dart';

/// Complements `chat_paste_helper_test.dart` and `chat_paste_helper_paths_test.dart`
/// with the `super_clipboard` side: the suite needs a `DataReader`, which only
/// exists on a real clipboard, so this file supplies its own.
class _FakeProgress implements ReadProgress {
  @override
  final ValueNotifier<double?> fraction = ValueNotifier<double?>(1.0);

  @override
  final ValueNotifier<bool> cancellable = ValueNotifier<bool>(false);

  @override
  void cancel() {}
}

class _FakeFile implements DataReaderFile {
  _FakeFile(this.bytes, {this.fileName, this.throwOnRead = false});

  final Uint8List bytes;

  @override
  final String? fileName;

  final bool throwOnRead;

  @override
  int? get fileSize => bytes.length;

  @override
  Stream<Uint8List> getStream() => Stream<Uint8List>.value(bytes);

  @override
  void close() {}

  @override
  Future<Uint8List> readAll() async {
    if (throwOnRead) throw StateError('read failed');
    return bytes;
  }
}

/// A clipboard item that offers exactly what the test set up: file formats with
/// bytes, plain values, and a suggested name.
class _FakeItem extends ClipboardDataReader {
  _FakeItem({
    Map<FileFormat, Uint8List>? files,
    this.genericBytes,
    this.values = const {},
    this.suggestedName,
    this.fileName,
    this.throwOnRead = false,
    this.fileError,
    this.errorFormats = const {},
  }) : files = files ?? const {};

  final Map<FileFormat, Uint8List> files;
  final Uint8List? genericBytes;
  final Map<DataFormat<Object>, Object> values;
  final String? suggestedName;
  final String? fileName;
  final bool throwOnRead;
  final Object? fileError;
  final Set<DataFormat> errorFormats;

  @override
  List<DataFormat> getFormats(List<DataFormat> allFormats) => [
    for (final format in allFormats)
      if (canProvide(format)) format,
  ];

  @override
  bool canProvide(DataFormat format) =>
      files.containsKey(format) || values.containsKey(format);

  @override
  ReadProgress? getValue<T extends Object>(
    ValueFormat<T> format,
    AsyncValueChanged<T?> onValue, {
    ValueChanged<Object>? onError,
  }) {
    if (errorFormats.contains(format)) {
      Future<void>.microtask(() async {
        onError?.call('read failed');
      });
      return _FakeProgress();
    }
    final value = values[format];
    if (value == null) return null;
    Future<void>.microtask(() async {
      await onValue(value is T ? value : null);
    });
    return _FakeProgress();
  }

  @override
  ReadProgress? getFile(
    FileFormat? format,
    AsyncValueChanged<DataReaderFile> onFile, {
    ValueChanged<Object>? onError,
    bool allowVirtualFiles = true,
    bool synthesizeFilesFromURIs = true,
  }) {
    final bytes = format == null ? genericBytes : files[format];
    if (bytes == null) return null;
    Future<void>.microtask(() async {
      final error = fileError;
      if (error != null) {
        onError?.call(error);
        return;
      }
      await onFile(
        _FakeFile(bytes, fileName: fileName, throwOnRead: throwOnRead),
      );
    });
    return _FakeProgress();
  }

  @override
  Future<String?> getSuggestedName() async => suggestedName;

  @override
  bool isSynthesized(DataFormat format) => false;

  @override
  bool isVirtual(DataFormat format) => false;

  @override
  Future<VirtualFileReceiver?> getVirtualFileReceiver({
    FileFormat? format,
  }) async => null;

  @override
  List<PlatformFormat> get platformFormats => const [];

  @override
  Future<T?> readValue<T extends Object>(ValueFormat<T> format) async {
    final value = values[format];
    return value is T ? value : null;
  }
}

class _Users extends UserNotifier {
  _Users(this.seed);

  final UserStoreState seed;

  @override
  UserStoreState build() => seed;
}

/// A Gboard-style payload: a `data`, `mimeType` and `uri` triple.
class _Inserted {
  _Inserted({this.data, this.mimeType, this.uri});

  final Uint8List? data;
  final String? mimeType;
  final String? uri;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late QueueManager queueManager;
  late ProviderContainer container;
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();

    queueManager = QueueManager.instance;
    await queueManager.initialize(listenToConnectivity: false);
    queueManager.setConnected(false);

    container = ProviderContainer(
      overrides: [
        userStoreProvider.overrideWith(
          () => _Users(const UserStoreState(localUserUUID: 'me')),
        ),
        queueManagerProvider.overrideWithValue(queueManager),
      ],
    );

    tempDir = Directory.systemTemp.createTempSync('paste_clipboard_test');
  });

  tearDown(() async {
    container.dispose();
    queueManager.dispose();
    await db.clear();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  String writeTemp(String name, [List<int>? bytes]) {
    final file = File('${tempDir.path}/$name');
    file.writeAsBytesSync(bytes ?? [1, 2, 3, 4]);
    return file.path;
  }

  /// The full png signature, so the magic-bytes sniffing agrees with the name.
  final pngBytes = Uint8List.fromList([
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
  ]);

  group('clipboard images', () {
    test('reads an explicit png entry with its own name', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(files: {Formats.png: pngBytes}, fileName: 'screenshot.png'),
      );

      expect(media, isNotNull);
      expect(media!['name'], 'screenshot.png');
      expect(media['mimeType'], 'image/png');
      expect(media['type'], 'IMAGE');
      expect(media['size'], pngBytes.length);
      expect(media['path'], isNull);
    });

    test('falls back to the suggested name and appends the extension', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(files: {Formats.png: pngBytes}, suggestedName: 'pasted'),
      );

      expect(media!['name'], 'image.png');
    });

    test('invents a name when nothing suggests one', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(files: {Formats.gif: pngBytes}),
      );

      expect(media!['name'], 'image.gif');
      expect(media['type'], 'IMAGE');
    });

    test('keeps the fallback mime for an unnamed blob', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(
          files: {Formats.webp: Uint8List.fromList([1, 2, 3])},
          fileName: 'clip.webp',
        ),
      );

      expect(media!['mimeType'], 'image/webp');
    });

    test('a failing file uri read is ignored', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(
          values: {Formats.fileUri: Uri.file('/tmp/unused')},
          errorFormats: {Formats.fileUri},
        ),
      );

      expect(media, isNull);
    });

    test('a generic file without a suggested name gets a timestamped one', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(genericBytes: Uint8List.fromList([1, 2, 3])),
      );

      expect(media, isNotNull);
      expect(media!['name'], startsWith('file_'));
      expect(media['type'], 'FILE');
    });

    test('an empty image falls through to the other formats', () async {
      final path = writeTemp('a.png');

      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(
          files: {Formats.png: Uint8List(0)},
          values: {Formats.fileUri: Uri.file(path)},
        ),
      );

      expect(media!['path'], path);
      expect(media['size'], 4);
    });

    test('a failing image read is ignored', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(files: {Formats.png: pngBytes}, throwOnRead: true),
      );

      expect(media, isNull);
    });

    test('an error callback on the image is ignored', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(files: {Formats.png: pngBytes}, fileError: 'denied'),
      );

      expect(media, isNull);
    });
  });

  group('file uris', () {
    test('reads an image file from disk', () async {
      final path = writeTemp('a.png');

      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(values: {Formats.fileUri: Uri.file(path)}),
      );

      expect(media!['name'], 'a.png');
      expect(media['path'], path);
      expect(media['uri'], path);
      expect(media['size'], 4);
      expect(media['mimeType'], 'image/png');
      expect(media['type'], 'IMAGE');
    });

    test('a missing file keeps a zero size', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(
          values: {Formats.fileUri: Uri.file('${tempDir.path}/gone.pdf')},
        ),
      );

      expect(media!['size'], 0);
      expect(media['mimeType'], 'application/pdf');
      // A non-image file carries no type: the queue infers it later.
      expect(media.containsKey('type'), isFalse);
    });

    test('a uri without a file path falls back to the raw path', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(values: {Formats.fileUri: Uri.parse('content://docs/1')}),
      );

      expect(media!['path'], '/1');
      expect(media['name'], '1');
    });

    test('a non-image path keeps no type', () async {
      final path = writeTemp('notes.txt');

      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(values: {Formats.fileUri: Uri.file(path)}),
      );

      expect(media!['mimeType'], 'text/plain');
      expect(media.containsKey('type'), isFalse);
    });
  });

  group('in-memory files', () {
    test('names an extension-less image from its bytes', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(genericBytes: pngBytes, suggestedName: 'picture'),
      );

      expect(media!['name'], 'image.png');
      expect(media['type'], 'IMAGE');
      expect(media['mimeType'], 'image/png');
      expect(media['path'], isNull);
    });

    test('keeps a named generic file as FILE', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(
          genericBytes: Uint8List.fromList([1, 2]),
          suggestedName: 'notes.pdf',
        ),
      );

      expect(media!['name'], 'notes.pdf');
      expect(media['type'], 'FILE');
      expect(media['mimeType'], 'application/pdf');
    });

    test('ignores plain text that is not a file', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(
          genericBytes: Uint8List.fromList([1, 2]),
          values: {Formats.plainText: 'hello'},
        ),
      );

      expect(media, isNull);
    });

    test('a failing read is ignored', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(
          genericBytes: pngBytes,
          fileName: 'a.png',
          throwOnRead: true,
        ),
      );

      expect(media, isNull);
    });

    test('an error callback is ignored', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(genericBytes: pngBytes, fileError: 'denied'),
      );

      expect(media, isNull);
    });

    test('an item with nothing to offer yields nothing', () async {
      final media = await ChatPasteHelper.extractMediaFromDataReader(
        _FakeItem(),
      );

      expect(media, isNull);
    });
  });

  group('readers', () {
    test('collects the media of every item', () async {
      final path = writeTemp('b.png');

      final media = await ChatPasteHelper.extractMediaFromReader(
        ClipboardReader([
          _FakeItem(files: {Formats.png: pngBytes}, fileName: 'a.png'),
          _FakeItem(values: {Formats.fileUri: Uri.file(path)}),
          _FakeItem(),
        ]),
      );

      expect(media, hasLength(2));
      expect(media.first['name'], 'a.png');
      expect(media.last['name'], 'b.png');
    });

    test('an empty clipboard has no media', () async {
      expect(
        await ChatPasteHelper.extractMediaFromReader(ClipboardReader([])),
        isEmpty,
      );
    });

    test('reads the first plain text', () async {
      final text = await ChatPasteHelper.extractTextFromReader(
        ClipboardReader([
          _FakeItem(),
          _FakeItem(values: {Formats.plainText: 'hello'}),
          _FakeItem(values: {Formats.plainText: 'later'}),
        ]),
      );

      expect(text, 'hello');
    });

    test('falls back to the html text', () async {
      final text = await ChatPasteHelper.extractTextFromReader(
        ClipboardReader([
          _FakeItem(values: {Formats.plainText: ''}),
          _FakeItem(values: {Formats.htmlText: '<b>hi</b>'}),
        ]),
      );

      expect(text, '<b>hi</b>');
    });

    test('returns null when the clipboard holds no text', () async {
      final text = await ChatPasteHelper.extractTextFromReader(
        ClipboardReader([_FakeItem()]),
      );

      expect(text, isNull);
    });

    test('a failing plain text read is ignored', () async {
      final text = await ChatPasteHelper.extractTextFromReader(
        ClipboardReader([
          _FakeItem(
            values: {Formats.plainText: 'ignored'},
            errorFormats: {Formats.plainText},
          ),
        ]),
      );

      expect(text, isNull);
    });

    test('a failing html text read is ignored', () async {
      final text = await ChatPasteHelper.extractTextFromReader(
        ClipboardReader([
          _FakeItem(
            values: {Formats.htmlText: '<b>ignored</b>'},
            errorFormats: {Formats.htmlText},
          ),
        ]),
      );

      expect(text, isNull);
    });
  });

  test('pasteFromClipboard reports no clipboard in tests', () async {
    // `SystemClipboard.instance` is null outside a platform: nothing to read.
    expect(await ChatPasteHelper.pasteFromClipboard(container, 'chat-p'), isFalse);
  });

  group('handleKeyboardInserted', () {
    Future<List<Map<String, dynamic>>> jobs(String chatUUID) =>
        db.job.getPendingJobs(chatUUID: chatUUID);

    /// The file entry the job carries, decoded from the stored payload.
    Future<Map<String, dynamic>> storedFile(String chatUUID) async {
      final job = (await jobs(chatUUID)).single;
      final payload = job['payload'];
      final files = payload is Map
          ? payload['files'] as List
          : (payload as List);
      return Map<String, dynamic>.from(files.single as Map);
    }

    test('queues a gif as GIF', () async {
      await ChatPasteHelper.handleKeyboardInserted(
        container,
        'chat-k',
        _Inserted(data: pngBytes, mimeType: 'image/gif'),
      );

      final file = await storedFile('chat-k');
      expect(file['type'], 'GIF');
      expect(file['name'], startsWith('gif_'));
      expect(file['name'], endsWith('.gif'));
      expect(file['mimeType'], 'image/gif');
      expect(file['size'], pngBytes.length);
      expect(file['uri'], isNotNull);
    });

    test('queues a sticker with the mime extension', () async {
      await ChatPasteHelper.handleKeyboardInserted(
        container,
        'chat-k',
        _Inserted(data: pngBytes, mimeType: 'image/png'),
        subID: 3,
      );

      final file = await storedFile('chat-k');
      expect(file['type'], 'STICKER');
      expect(file['name'], startsWith('sticker_'));
      expect(file['name'], endsWith('.png'));

      final job = (await jobs('chat-k')).single;
      expect(job['sub_id'] ?? job['subID'], 3);
    });

    test('detects a gif from the uri when the mime is generic', () async {
      await ChatPasteHelper.handleKeyboardInserted(
        container,
        'chat-k',
        _Inserted(data: pngBytes, uri: 'https://cdn.test/a.GIF'),
      );

      final file = await storedFile('chat-k');
      expect(file['type'], 'GIF');
      expect(file['path'], 'https://cdn.test/a.GIF');
    });

    test('queues a uri-only payload with a placeholder size', () async {
      await ChatPasteHelper.handleKeyboardInserted(
        container,
        'chat-k',
        _Inserted(mimeType: 'image/webp', uri: 'https://cdn.test/a.webp'),
      );

      final file = await storedFile('chat-k');
      expect(file['type'], 'STICKER');
      expect(file['uri'], 'https://cdn.test/a.webp');
      expect(file['size'], 1);
      expect(file['mimeType'], 'image/webp');
    });

    test('does nothing without bytes or a uri', () async {
      await ChatPasteHelper.handleKeyboardInserted(
        container,
        'chat-k',
        _Inserted(mimeType: 'image/png'),
      );

      expect(await jobs('chat-k'), isEmpty);
    });
  });
}
