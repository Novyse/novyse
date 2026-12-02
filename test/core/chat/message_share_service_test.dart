import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_file.dart';
import 'package:novyse/core/chat/message_share_service.dart';
import 'package:novyse/core/stores/message_store.dart';
import 'package:path/path.dart' as p;

class _FakeRef implements WidgetRef {
  _FakeRef(this.container);

  final ProviderContainer container;

  @override
  T read<T>(ProviderListenable<T> provider) => container.read(provider);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeContext implements BuildContext {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

MessageModel _message({
  int id = 1,
  String? content,
  List<Map<String, dynamic>> files = const [],
}) => MessageModel(
  id: id,
  chatUUID: 'chat-1',
  subID: 0,
  userUUID: 'u1',
  content: content,
  files: files,
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late Directory shareRoot;

  setUpAll(() {
    tmp = Directory.systemTemp.createTempSync('novyse_share_src');
    shareRoot = Directory.systemTemp.createTempSync('novyse_share_tmp');
  });

  tearDownAll(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    if (shareRoot.existsSync()) shareRoot.deleteSync(recursive: true);
  });

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => call.method == 'getTemporaryDirectory'
              ? shareRoot.path
              : null,
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
  });

  group('joinTexts', () {
    test('skips empty bodies and trims the rest', () {
      expect(
        MessageShareService.joinTexts([
          _message(id: 1, content: '  one  '),
          _message(id: 2),
          _message(id: 3, content: '   '),
          _message(id: 4, content: 'two'),
        ]),
        'one\n\ntwo',
      );
    });

    test('returns an empty string when nothing has text', () {
      expect(MessageShareService.joinTexts([_message()]), '');
    });
  });

  group('originOf', () {
    testWidgets('anchors the popover to the context box', (tester) async {
      late BuildContext captured;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                captured = context;
                return const SizedBox(width: 120, height: 40);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final rect = MessageShareService.originOf(captured);

      expect(rect, isNotNull);
      expect(rect!.width, 120);
      expect(rect.height, 40);
    });

    test('returns null for a detached context', () {
      expect(MessageShareService.originOf(_FakeContext()), isNull);
    });
  });

  group('resolveFiles', () {
    test('resolves a file that already exists on disk', () async {
      final source = File(p.join(tmp.path, 'note.txt'))
        ..writeAsStringSync('hello');
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final resolved = await MessageShareService.resolveFiles(_FakeRef(container), [
        _message(
          content: 'look',
          files: [
            {
              'uuid': 'f1',
              'name': 'note.txt',
              'mimeType': 'text/plain',
              'uri': 'file://${source.path}',
            },
          ],
        ),
      ]);

      expect(resolved.filesMissing, isFalse);
      expect(resolved.files, hasLength(1));
      expect(resolved.files.single.path, source.path);
      expect(resolved.tempFiles, isEmpty);
    });

    test('reports a file that cannot be resolved', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final resolved = await MessageShareService.resolveFiles(_FakeRef(container), [
        _message(
          files: [
            {
              'uuid': 'missing',
              'name': 'gone.bin',
              'mimeType': 'application/octet-stream',
              'uri': 'file:///definitely/not/here.bin',
            },
          ],
        ),
      ]);

      expect(resolved.files, isEmpty);
      expect(resolved.filesMissing, isTrue);
    });

    test('ignores messages without attachments', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final resolved = await MessageShareService.resolveFiles(_FakeRef(container), [
        _message(content: 'text only'),
      ]);

      expect(resolved.files, isEmpty);
      expect(resolved.tempFiles, isEmpty);
      expect(resolved.filesMissing, isFalse);
    });
  });

  group('copyUriToShareTemp', () {
    test('copies a file:// uri into the share folder', () async {
      final source = File(p.join(tmp.path, 'voice.m4a'))
        ..writeAsBytesSync([1, 2, 3]);

      final out = await MessageShareService.copyUriToShareTemp(
        'file://${source.path}',
        'voice.m4a',
      );

      expect(out, isNotNull);
      expect(File(out!.xfile.path).existsSync(), isTrue);
      expect(out.tempFile, isNotNull);
      expect(p.basename(out.xfile.path), endsWith('voice.m4a'));

      await MessageShareService.cleanupTemp([out.tempFile!]);
      expect(out.tempFile!.existsSync(), isFalse);
    });

    test('accepts a bare absolute path', () async {
      final source = File(p.join(tmp.path, 'plain.bin'))
        ..writeAsBytesSync([4]);

      final out = await MessageShareService.copyUriToShareTemp(
        source.path,
        'plain.bin',
      );

      expect(out, isNotNull);
      await MessageShareService.cleanupTemp([out!.tempFile!]);
    });

    test('generates a name when the file name is empty', () async {
      final source = File(p.join(tmp.path, 'anon.bin'))
        ..writeAsBytesSync([5]);

      final out = await MessageShareService.copyUriToShareTemp(
        source.path,
        '',
      );

      expect(out, isNotNull);
      expect(p.basename(out!.xfile.path), contains('shared_'));
      await MessageShareService.cleanupTemp([out.tempFile!]);
    });

    test('refuses a remote uri', () async {
      expect(
        await MessageShareService.copyUriToShareTemp(
          'https://example.test/file.bin',
          'file.bin',
        ),
        isNull,
      );
    });

    test('returns null when the source file is missing', () async {
      expect(
        await MessageShareService.copyUriToShareTemp(
          'file:///definitely/not/here.bin',
          'file.bin',
        ),
        isNull,
      );
    });
  });

  group('cleanupTemp', () {
    test('ignores files that are already gone', () async {
      final file = File(p.join(tmp.path, 'already-gone.bin'));

      await MessageShareService.cleanupTemp([file]);

      expect(file.existsSync(), isFalse);
    });

    test('copies a file resolved through MessageFile', () {
      final file = MessageFile.fromMap({
        'uuid': 'f1',
        'name': 'clip.mp4',
        'mimeType': 'video/mp4',
        'size': 10,
        'uri': 'file:///tmp/clip.mp4',
      });

      expect(file.playableUri, 'file:///tmp/clip.mp4');
      expect(file.isVideo, isTrue);
    });
  });
}
