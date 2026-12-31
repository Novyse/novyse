import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/appbar/viewer_app_bar.dart';
import 'package:novyse/ui/components/chat/media/chat_media_viewer.dart';
import 'package:novyse/ui/components/file_viewer/file_viewer_page.dart';
import 'package:novyse/ui/components/file_viewer/models/viewer_file.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';

void main() {
  testWidgets('back closes the page', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    const Scaffold(appBar: ViewerAppBar(title: 'notes.txt')),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('notes.txt'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(ViewerAppBar), findsNothing);
  });

  testWidgets('a long title does not overflow next to the actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: ViewerAppBar(
            title: 'a very long file name ' * 5,
            actions: [
              FloatingIconButton(icon: const Icon(Icons.add), onPressed: () {}),
            ],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('media and file viewers share bar geometry and background', (
    tester,
  ) async {
    Future<(Rect, Color?)> measure(Widget page) async {
      await tester.pumpWidget(ProviderScope(child: MaterialApp(home: page)));
      await tester.pump();
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      return (tester.getRect(find.byType(ViewerAppBar)), scaffold.backgroundColor);
    }

    final media = await measure(
      const ChatMediaViewerPage(
        chatUUID: 'chat-1',
        items: [ChatMediaItem(id: 'a')],
      ),
    );
    final file = await measure(
      const FileViewerPage(
        file: ViewerFile(
          uri: 'a.zip',
          name: 'a.zip',
          mimeType: 'application/zip',
        ),
      ),
    );

    expect(media, file);
    expect(media.$2, isNull, reason: 'both use the theme background');
  });
}
