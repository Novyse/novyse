import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_file.dart';
import 'package:novyse/core/chat/message_share_service.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/status/status_store.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:path/path.dart' as p;

const _shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
const _pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

final _en = AppLocalizationsEn();

/// Arguments of every share-sheet call the mock received.
final List<String> _sharedCalls = <String>[];

MessageModel _message({
  String? content,
  List<Map<String, dynamic>> files = const <Map<String, dynamic>>[],
}) {
  return MessageModel(
    id: 1,
    chatUUID: 'chat',
    userUUID: 'user',
    createdAt: DateTime(2026, 12, 11),
    content: content,
    files: files,
  );
}

Map<String, dynamic> _file(String path, {String name = 'att.txt'}) =>
    <String, dynamic>{
      'uuid': '',
      'name': name,
      'size': 2,
      'mimeType': 'text/plain',
      'uri': path,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('share_service_');
    _sharedCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          _pathProviderChannel,
          (call) async =>
              call.method == 'getTemporaryDirectory' ? tmp.path : null,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, (call) async {
          _sharedCalls.add(call.arguments.toString());
          return '';
        });
  });

  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProviderChannel, null);
  });

  /// Mounts a localized host and hands back the live [BuildContext] and
  /// [WidgetRef], the same pair a share action receives from a widget.
  Future<({BuildContext context, WidgetRef ref})> pumpHost(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    late BuildContext context;
    late WidgetRef ref;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: Builder(
              builder: (ctx) {
                context = ctx;
                return Consumer(
                  builder: (_, widgetRef, _) {
                    ref = widgetRef;
                    return const SizedBox.shrink();
                  },
                );
              },
            ),
          ),
        ),
      ),
    );

    return (context: context, ref: ref);
  }

  ProviderContainer newContainer() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    return container;
  }

  group('copyUriToShareTemp', () {
    test('copies a file URI into the share directory', () async {
      final source = File(p.join(tmp.path, 'voice.m4a'))
        ..writeAsBytesSync(<int>[1, 2, 3]);

      final out = await MessageShareService.copyUriToShareTemp(
        source.uri.toString(),
        'voice.m4a',
      );

      expect(out, isNotNull);
      expect(out!.xfile.name, endsWith('voice.m4a'));
      expect(out.xfile.path, contains('novyse_share'));
      expect(out.tempFile, isNotNull);
      expect(File(out.xfile.path).readAsBytesSync(), <int>[1, 2, 3]);

      await MessageShareService.cleanupTemp(<File>[out.tempFile!]);
      expect(File(out.xfile.path).existsSync(), isFalse);
    });

    test('copies an absolute path', () async {
      final source = File(p.join(tmp.path, 'doc.pdf'))
        ..writeAsStringSync('pdf');

      final out = await MessageShareService.copyUriToShareTemp(
        source.path,
        'doc.pdf',
      );

      expect(out, isNotNull);
      expect(out!.xfile.name, endsWith('doc.pdf'));
      expect(File(out.xfile.path).readAsStringSync(), 'pdf');

      await MessageShareService.cleanupTemp(<File>[out.tempFile!]);
    });

    test('generates a name when the file has none', () async {
      final source = File(p.join(tmp.path, 'anon.bin'))
        ..writeAsBytesSync(<int>[9]);

      final out = await MessageShareService.copyUriToShareTemp(
        source.path,
        '',
      );

      expect(out, isNotNull);
      expect(out!.xfile.name, contains('shared_'));
      expect(File(out.xfile.path).existsSync(), isTrue);

      await MessageShareService.cleanupTemp(<File>[out.tempFile!]);
    });

    test('rejects a remote URI', () async {
      expect(
        await MessageShareService.copyUriToShareTemp(
          'https://cdn.example/file.png',
          'file.png',
        ),
        isNull,
      );
    });

    test('rejects a source that does not exist', () async {
      expect(
        await MessageShareService.copyUriToShareTemp(
          p.join(tmp.path, 'ghost.txt'),
          'ghost.txt',
        ),
        isNull,
      );
    });

    test('cleanupTemp ignores files that are already gone', () async {
      await MessageShareService.cleanupTemp(<File>[
        File(p.join(tmp.path, 'never.txt')),
      ]);
    });
  });

  testWidgets('originOf reports the widget rect', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(key: Key('anchor'), width: 40, height: 20),
          ),
        ),
      ),
    );

    final rect = MessageShareService.originOf(
      tester.element(find.byKey(const Key('anchor'))),
    );

    expect(rect, isNotNull);
    expect(rect!.width, 40);
    expect(rect.height, 20);
  });

  testWidgets('resolveOne uses a local attachment path directly', (
    tester,
  ) async {
    final source = File(p.join(tmp.path, 'direct.txt'))
      ..writeAsStringSync('hey');

    final host = await pumpHost(tester, newContainer());

    final out = await tester.runAsync(
      () => MessageShareService.resolveOne(
        host.ref,
        MessageFile.fromMap(_file(source.path, name: 'direct.txt')),
      ),
    );

    expect(out, isNotNull);
    expect(out!.tempFile, isNull);
    expect(out.xfile.path, source.path);
  });

  testWidgets('resolveFiles collects playable files', (tester) async {
    final source = File(p.join(tmp.path, 'att.txt'))..writeAsStringSync('hi');

    final host = await pumpHost(tester, newContainer());

    final out = await tester.runAsync(
      () => MessageShareService.resolveFiles(host.ref, <MessageModel>[
        _message(files: <Map<String, dynamic>>[_file(source.path)]),
      ]),
    );

    expect(out!.files, hasLength(1));
    expect(out.files.single.name, 'att.txt');
    expect(out.filesMissing, isFalse);
  });

  testWidgets('resolveFiles flags attachments that cannot be resolved', (
    tester,
  ) async {
    final host = await pumpHost(tester, newContainer());

    final out = await tester.runAsync(
      () => MessageShareService.resolveFiles(host.ref, <MessageModel>[
        _message(
          files: <Map<String, dynamic>>[
            <String, dynamic>{
              'uuid': '',
              'name': 'ghost.txt',
              'size': 0,
              'mimeType': 'text/plain',
              'uri': p.join(tmp.path, 'ghost.txt'),
            },
          ],
        ),
      ]),
    );

    expect(out!.files, isEmpty);
    expect(out.filesMissing, isTrue);
  });

  group('shareMessages', () {
    testWidgets('an empty selection does nothing', (tester) async {
      final host = await pumpHost(tester, newContainer());

      await MessageShareService.shareMessages(
        host.context,
        host.ref,
        <MessageModel>[],
      );

      expect(_sharedCalls, isEmpty);
    });

    testWidgets('reports when there is nothing to share', (tester) async {
      final container = newContainer();
      final host = await pumpHost(tester, container);

      await MessageShareService.shareMessages(host.context, host.ref, [
        _message(content: '   '),
      ]);

      expect(
        container.read(statusProvider).primaryStatus?.content.first,
        _en.shareFilesNotAvailable,
      );
      expect(_sharedCalls, isEmpty);
    });

    testWidgets('shares the joined text through the sheet', (tester) async {
      final container = newContainer();
      final host = await pumpHost(tester, container);

      await tester.runAsync(
        () => MessageShareService.shareMessages(host.context, host.ref, [
          _message(content: 'first'),
          _message(content: 'second'),
        ]),
      );

      expect(_sharedCalls, hasLength(1));
      expect(_sharedCalls.single, contains('first\n\nsecond'));
      expect(container.read(statusProvider).primaryStatus, isNull);
    });

    testWidgets('reports a failing share sheet', (tester) async {
      final container = newContainer();
      final host = await pumpHost(tester, container);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            _shareChannel,
            (call) async => throw PlatformException(code: 'boom'),
          );

      await tester.runAsync(
        () => MessageShareService.shareMessages(host.context, host.ref, [
          _message(content: 'hello'),
        ]),
      );

      expect(
        container.read(statusProvider).primaryStatus?.content.first,
        _en.shareFailed,
      );
    });

    testWidgets('warns that Linux cannot share files', (tester) async {
      if (currentOS != AppOS.linux) return;

      final container = newContainer();
      final host = await pumpHost(tester, container);
      final source = File(p.join(tmp.path, 'linux.txt'))
        ..writeAsStringSync('x');

      await tester.runAsync(
        () => MessageShareService.shareMessages(host.context, host.ref, [
          _message(
            content: 'caption',
            files: <Map<String, dynamic>>[_file(source.path)],
          ),
        ]),
      );

      expect(_sharedCalls, hasLength(1));
      expect(_sharedCalls.single, isNot(contains('linux.txt')));
      expect(
        container.read(statusProvider).primaryStatus?.content.first,
        _en.shareLinuxFilesUnsupported,
      );
    });
  });
}
