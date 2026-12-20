import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/events/global_event_emitter.dart';
import 'package:novyse/ui/components/chat/message/message_file.dart';

Widget _host({
  String? fileRef,
  String uuid = 'file-1',
  bool isPending = false,
}) => MaterialApp(
  home: Scaffold(
    body: MessageFileAttachment(
      fileRef: fileRef,
      uuid: uuid,
      mimeType: 'application/pdf',
      name: 'report.pdf',
      size: 2048,
      isPending: isPending,
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('download progress events update the attachment row', (
    tester,
  ) async {
    await tester.pumpWidget(_host());
    await tester.pump();

    GlobalEventEmitter.instance.emit('file:download_progress', {
      'uuid': 'file-1',
      'progress': 0.42,
    });
    await tester.pump();

    expect(find.text('42%'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('progress events for other files or bad data are ignored', (
    tester,
  ) async {
    await tester.pumpWidget(_host());
    await tester.pump();

    GlobalEventEmitter.instance.emit('file:download_progress', {
      'uuid': 'other-file',
      'progress': 0.9,
    });
    GlobalEventEmitter.instance.emit('file:download_progress', 'not a map');
    await tester.pump();

    expect(find.textContaining('%'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a resolved file reference replaces the download state', (
    tester,
  ) async {
    await tester.pumpWidget(_host());
    await tester.pump();

    await tester.pumpWidget(_host(fileRef: 'file:///tmp/report.pdf'));
    await tester.pump();

    expect(find.text('report.pdf'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a local attachment does not throw without a handler', (
    tester,
  ) async {
    await tester.pumpWidget(_host(fileRef: 'file:///tmp/report.pdf'));
    await tester.pump();

    await tester.tap(find.byType(MessageFileAttachment));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a remote attachment swallows launch failures', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(fileRef: 'https://invalid.test/report.pdf'),
    );
    await tester.pump();

    await tester.tap(find.byType(MessageFileAttachment));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}
