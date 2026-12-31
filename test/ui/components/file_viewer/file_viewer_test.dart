import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/message/message_file.dart';
import 'package:novyse/ui/components/file_viewer/file_viewer.dart';
import 'package:novyse/ui/components/file_viewer/file_viewer_page.dart';
import 'package:novyse/ui/components/file_viewer/file_viewer_registry.dart';
import 'package:novyse/ui/components/file_viewer/models/viewer_file.dart';
import 'package:novyse/ui/components/file_viewer/viewers/txt/txt_file_viewer.dart';

ViewerFile _file({
  String uri = 'file:///tmp/notes.txt',
  String name = 'notes.txt',
  String mimeType = 'text/plain',
  int? size,
}) => ViewerFile(uri: uri, name: name, mimeType: mimeType, size: size);

Widget _host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(body: child),
);

/// Lets real file reads complete, then rebuilds.
Future<void> _settleIo(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
}

void main() {
  late Directory dir;
  late String txtUri;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('file_viewer_test');
    final txt = File('${dir.path}/notes.txt')
      ..writeAsStringSync('first line\nsecond line');
    txtUri = txt.uri.toString();
  });

  tearDown(() => dir.deleteSync(recursive: true));

  group('findFileViewerType', () {
    test('supports plain text, ignoring MIME parameters', () {
      expect(findFileViewerType(_file()), isNotNull);
      expect(
        findFileViewerType(_file(mimeType: 'text/plain; charset=utf-8')),
        isNotNull,
      );
    });

    test('falls back to the file name when the MIME type is generic', () {
      expect(
        findFileViewerType(_file(mimeType: 'application/octet-stream')),
        isNotNull,
      );
    });

    test('rejects unsupported types and oversized files', () {
      expect(
        findFileViewerType(_file(name: 'a.zip', mimeType: 'application/zip')),
        isNull,
      );
      expect(findFileViewerType(_file(size: 50 * 1024 * 1024)), isNull);
    });
  });

  testWidgets('shows the content of a text file', (tester) async {
    await tester.pumpWidget(_host(FileViewer(file: _file(uri: txtUri))));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await _settleIo(tester);

    expect(find.byType(TxtFileViewer), findsOneWidget);
    expect(find.text('first line\nsecond line'), findsOneWidget);
  });

  testWidgets('shows a message when the file is missing', (tester) async {
    final missing = File('${dir.path}/missing.txt').uri.toString();
    await tester.pumpWidget(_host(FileViewer(file: _file(uri: missing))));
    await _settleIo(tester);

    expect(find.text('Unable to preview this file'), findsOneWidget);
  });

  testWidgets('shows a message when no viewer supports the file', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(FileViewer(file: _file(name: 'a.zip', mimeType: 'application/zip'))),
    );

    expect(find.text('Unable to preview this file'), findsOneWidget);
  });

  testWidgets('the external open action runs its callback', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      _host(
        FileViewerPage(
          file: _file(uri: txtUri),
          onOpenExternally: () => opened++,
        ),
      ),
    );

    await tester.tap(find.byTooltip('Open with another app'));
    expect(opened, 1);
    await _settleIo(tester);
  });

  testWidgets('tapping a text attachment in chat opens the viewer', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        MessageFileAttachment(
          fileRef: txtUri,
          uuid: 'file-1',
          mimeType: 'text/plain',
          name: 'notes.txt',
          size: 22,
        ),
      ),
    );
    await _settleIo(tester);

    await tester.tap(find.byType(MessageFileAttachment));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await _settleIo(tester);

    expect(find.byType(FileViewerPage), findsOneWidget);
    expect(find.text('first line\nsecond line'), findsOneWidget);
  });
}
