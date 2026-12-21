import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/file/file_storage.dart';
import 'package:novyse/core/storage/file/s3_adapter.dart';
import 'package:novyse/core/storage/file/uri_resolver.dart';

import '../../../helpers/fake_gateway.dart';
import '../../../helpers/fake_http.dart';

class _BytesAdapter implements HttpClientAdapter {
  _BytesAdapter(this.bytes);

  final List<int> bytes;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes(bytes, 200);

  @override
  void close({bool force = false}) {}
}

/// Renders the resolved URI, or `null` while nothing resolves.
Widget _resolver({
  String? ref,
  String? fileUUID,
  String? name,
  bool autoDownload = true,
  Widget? placeholder,
}) {
  return MaterialApp(
    home: Scaffold(
      body: UriResolver(
        ref: ref,
        fileUUID: fileUUID,
        name: name,
        autoDownload: autoDownload,
        placeholder: placeholder,
        builder: (context, uri) => Text(uri ?? 'null'),
      ),
    ),
  );
}

/// Lets real file IO complete inside a widget test.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('uri_resolver_');
    FileStorage.instance.setCustomStoragePath(tmp.path);
    FileStorage.instance.setCurrentUser('me');
  });

  tearDown(() async {
    setApiGatewayForTesting(null);
    S3Adapter.debugInstance = null;
    FileStorage.instance.setCustomStoragePath(null);
    FileStorage.instance.setCurrentUser(null);
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  testWidgets('shows the placeholder while the ref is being resolved', (
    tester,
  ) async {
    await tester.runAsync(
      () => FileStorage.instance.save.byBytes(<int>[1, 2, 3], 'clip.bin'),
    );

    await tester.pumpWidget(
      _resolver(ref: 'clip.bin', placeholder: const Text('loading')),
    );

    expect(find.text('loading'), findsOneWidget);

    await settle(tester);
    expect(find.text('loading'), findsNothing);
  });

  testWidgets('resolves nothing when no ref and no file UUID are given', (
    tester,
  ) async {
    await tester.pumpWidget(_resolver());
    await settle(tester);

    expect(find.text('null'), findsOneWidget);
  });

  testWidgets('passes an http URL through untouched', (tester) async {
    const url = 'https://cdn.example/file.png';
    await tester.pumpWidget(_resolver(ref: url));
    await settle(tester);

    expect(find.text(url), findsOneWidget);
  });

  testWidgets('passes a data URI through untouched', (tester) async {
    const url = 'data:image/png;base64,AAAA';
    await tester.pumpWidget(_resolver(ref: url));
    await settle(tester);

    expect(find.text(url), findsOneWidget);
  });

  testWidgets('passes a file URI through on native', (tester) async {
    final path = '${tmp.path}/local.txt';
    File(path).writeAsStringSync('hello');

    await tester.pumpWidget(_resolver(ref: 'file://$path'));
    await settle(tester);

    expect(find.text('file://$path'), findsOneWidget);
  });

  testWidgets('resolves a stored ref to a local URI', (tester) async {
    await tester.runAsync(
      () => FileStorage.instance.save.byBytes(<int>[5, 6], 'shot.bin'),
    );

    await tester.pumpWidget(_resolver(ref: 'shot.bin'));
    await settle(tester);

    expect(find.text('null'), findsNothing);
    expect(find.textContaining('shot.bin'), findsOneWidget);
  });

  testWidgets('resolves nothing for an unknown ref without a file UUID', (
    tester,
  ) async {
    await tester.pumpWidget(_resolver(ref: 'missing.bin'));
    await settle(tester);

    expect(find.text('null'), findsOneWidget);
  });

  testWidgets('re-resolves when the ref changes', (tester) async {
    await tester.pumpWidget(_resolver(ref: 'https://cdn.example/a.png'));
    await settle(tester);
    expect(find.text('https://cdn.example/a.png'), findsOneWidget);

    await tester.pumpWidget(_resolver(ref: 'https://cdn.example/b.png'));
    await settle(tester);

    expect(find.text('https://cdn.example/b.png'), findsOneWidget);
    expect(find.text('https://cdn.example/a.png'), findsNothing);
  });

  testWidgets('downloads a missing file by UUID', (tester) async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.always(<String, Object?>{
          'downloadURL': 'https://s3.example/f9',
          'name': 'note.txt',
          'mimeType': 'text/plain',
          'size': 2,
        }),
      ),
    );
    S3Adapter.debugInstance = S3Adapter(
      dio: Dio()..httpClientAdapter = _BytesAdapter(<int>[1, 2]),
    );

    await tester.pumpWidget(_resolver(fileUUID: 'f9', name: 'note.txt'));
    await settle(tester);

    expect(find.textContaining('f9.txt'), findsOneWidget);
  });

  testWidgets('does not download when autoDownload is off', (tester) async {
    setApiGatewayForTesting(FakeGateway.offline());

    await tester.pumpWidget(
      _resolver(fileUUID: 'f9', name: 'note.txt', autoDownload: false),
    );
    await settle(tester);

    expect(find.text('null'), findsOneWidget);
  });

  testWidgets('a failed download degrades to null', (tester) async {
    setApiGatewayForTesting(FakeGateway.failure());

    await tester.pumpWidget(_resolver(fileUUID: 'f9'));
    await settle(tester);

    expect(find.text('null'), findsOneWidget);
  });

  testWidgets('storage lookup errors degrade to null', (tester) async {
    // A regular file where the user directory should be makes the storage
    // directory creation fail, so both ref resolution paths throw.
    File('${tmp.path}/me').writeAsStringSync('not a directory');

    await tester.pumpWidget(_resolver(ref: 'bad.bin', fileUUID: 'f9'));
    await settle(tester);

    expect(find.text('null'), findsOneWidget);
  });
}
