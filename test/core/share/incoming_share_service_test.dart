import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/share/incoming_share_service.dart';
import 'package:novyse/core/share/incoming_share_store.dart';
import 'package:path/path.dart' as p;
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

Future<WidgetRef> _ref(
  WidgetTester tester,
  ProviderContainer container,
) async {
  late WidgetRef captured;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, _) {
            captured = ref;
            return const SizedBox.shrink();
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return captured;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late Directory cache;

  setUpAll(() {
    tmp = Directory.systemTemp.createTempSync('incoming_src');
    cache = Directory.systemTemp.createTempSync('incoming_cache');
  });

  tearDownAll(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    if (cache.existsSync()) cache.deleteSync(recursive: true);
  });

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async =>
              call.method == 'getTemporaryDirectory' ? cache.path : null,
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
  });

  group('normalize', () {
    test('collects text and urls, trimming the blanks', () async {
      final out = await IncomingShareService.normalize([
        SharedMediaFile(path: '  hello  ', type: SharedMediaType.text),
        SharedMediaFile(path: '   ', type: SharedMediaType.text),
        SharedMediaFile(
          path: 'https://example.test',
          type: SharedMediaType.url,
          message: ' look ',
        ),
      ]);

      expect(out.text, 'hello\n\nhttps://example.test\n\nlook');
      expect(out.files, isEmpty);
    });

    test('copies shared media and keeps the message', () async {
      final source = File(p.join(tmp.path, 'photo.png'))
        ..writeAsBytesSync([1, 2, 3]);

      final out = await IncomingShareService.normalize([
        SharedMediaFile(
          path: source.path,
          type: SharedMediaType.image,
          mimeType: 'image/png',
          message: 'caption',
        ),
      ]);

      expect(out.text, 'caption');
      expect(out.files, hasLength(1));
      expect(out.files.single.name, 'photo.png');
      expect(out.files.single.mimeType, 'image/png');
      expect(out.files.single.size, 3);
      expect(File(out.files.single.path).existsSync(), isTrue);
    });

    test('skips a shared file that is missing', () async {
      final out = await IncomingShareService.normalize([
        SharedMediaFile(
          path: p.join(tmp.path, 'nope.png'),
          type: SharedMediaType.file,
        ),
      ]);

      expect(out.files, isEmpty);
      expect(out.text, '');
    });

    test('returns an empty result for no media', () async {
      final out = await IncomingShareService.normalize(const []);

      expect(out.text, '');
      expect(out.files, isEmpty);
    });
  });

  group('copyToDraftCache', () {
    test('copies a file:// path', () async {
      final source = File(p.join(tmp.path, 'clip.mp4'))
        ..writeAsBytesSync([9, 9]);

      final out = await IncomingShareService.copyToDraftCache(
        SharedMediaFile(
          path: 'file://${source.path}',
          type: SharedMediaType.video,
        ),
      );

      expect(out, isNotNull);
      expect(out!.mimeType, 'video/mp4');
      expect(out.size, 2);
      expect(File(out.path).existsSync(), isTrue);
    });

    test('refuses content:// uris', () async {
      final out = await IncomingShareService.copyToDraftCache(
        SharedMediaFile(
          path: 'content://media/external/images/1',
          type: SharedMediaType.image,
        ),
      );

      expect(out, isNull);
    });

    test('reports an unreadable source', () async {
      final out = await IncomingShareService.copyToDraftCache(
        SharedMediaFile(
          path: p.join(tmp.path, 'absent.pdf'),
          type: SharedMediaType.file,
        ),
      );

      expect(out, isNull);
    });
  });

  group('pending share', () {
    testWidgets('stores and consumes once', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ref = await _ref(tester, container);

      IncomingShareService.storePending(
        ref,
        text: ' shared text ',
        files: const [
          IncomingShareFile(
            name: 'a.txt',
            path: '/tmp/a.txt',
            size: 1,
            mimeType: 'text/plain',
          ),
        ],
      );

      expect(container.read(incomingShareProvider).isNotEmpty, isTrue);

      final consumed = IncomingShareService.consumePending(ref);
      expect(consumed.text, ' shared text ');
      expect(consumed.files, hasLength(1));
      expect(container.read(incomingShareProvider).isEmpty, isTrue);
    });

    testWidgets('ignores an empty share', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ref = await _ref(tester, container);

      IncomingShareService.storePending(ref, text: '  ', files: const []);

      expect(container.read(incomingShareProvider).isEmpty, isTrue);
    });

    test('converts pending files into draft maps', () {
      final maps = IncomingShareService.toDraftFiles(const [
        IncomingShareFile(
          name: 'a.png',
          path: '/tmp/a.png',
          size: 12,
          mimeType: 'image/png',
        ),
      ]);

      expect(maps.single['name'], 'a.png');
      expect(maps.single['uri'], '/tmp/a.png');
      expect(maps.single['size'], 12);
      expect(maps.single['mimeType'], 'image/png');
    });
  });
}
