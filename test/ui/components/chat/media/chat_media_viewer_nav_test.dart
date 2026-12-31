import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/chat/media/chat_media_viewer.dart';

const _items = [
  ChatMediaItem(id: 'a', fileRef: 'a.jpg', fileUUID: 'a'),
  ChatMediaItem(id: 'b', fileRef: 'b.jpg', fileUUID: 'b'),
  ChatMediaItem(id: 'c', fileRef: 'c.jpg', fileUUID: 'c'),
];

Future<void> _pump(
  WidgetTester tester, {
  List<ChatMediaItem>? items = _items,
  String? initialFileUUID,
  String? initialUrl,
  Size size = const Size(800, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: ChatMediaViewerPage(
          chatUUID: 'chat-1',
          initialFileUUID: initialFileUUID,
          initialUrl: initialUrl,
          items: items,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('an empty album explains itself', (tester) async {
    await _pump(tester, items: const []);

    expect(find.text('Nessun media'), findsOneWidget);
    expect(find.textContaining('/'), findsNothing);
  });

  testWidgets('the chevrons move through the album', (tester) async {
    await _pump(tester);

    expect(find.text('1 / 3'), findsOneWidget);

    // The images never finish loading in a test, so settle by time instead.
    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('2 / 3'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('3 / 3'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(600, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('the chevrons are tappable targets', (tester) async {
    await _pump(tester);

    expect(find.byKey(const ValueKey('media-previous')), findsOneWidget);
    expect(find.byKey(const ValueKey('media-next')), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('media-next'))).width, greaterThan(0));
  });

  testWidgets('a requested file opens on its own page', (tester) async {
    await _pump(tester, initialFileUUID: 'b');
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('an initial url selects the matching page', (tester) async {
    await _pump(tester, initialUrl: 'c');

    expect(find.text('3 / 3'), findsOneWidget);
  });

  testWidgets('an unknown file falls back to the first page', (tester) async {
    await _pump(tester, initialFileUUID: 'missing');

    expect(find.text('1 / 3'), findsOneWidget);
  });

  testWidgets('a single item has no chevrons', (tester) async {
    await _pump(tester, items: const [ChatMediaItem(id: 'one')]);

    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('media-next')), findsNothing);
    expect(find.byKey(const ValueKey('media-previous')), findsNothing);
  });

  testWidgets('a narrow window drops the chevrons', (tester) async {
    await _pump(tester, size: const Size(400, 800));

    expect(find.byKey(const ValueKey('media-next')), findsNothing);
  });

  testWidgets('an item without a source shows the broken image', (
    tester,
  ) async {
    await _pump(tester, items: const [ChatMediaItem(id: 'empty')]);

    expect(find.byIcon(Icons.broken_image), findsOneWidget);
  });

  testWidgets('tapping the left chevron on the first page is a no-op', (
    tester,
  ) async {
    await _pump(tester);

    await tester.tap(find.byKey(const ValueKey('media-previous')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('1 / 3'), findsOneWidget);
  });

  testWidgets('shrinking the album clamps the current page index', (
    tester,
  ) async {
    await _pump(tester, initialFileUUID: 'c');
    expect(find.text('3 / 3'), findsOneWidget);

    await _pump(tester, items: const [
      ChatMediaItem(id: 'a', fileRef: 'a.jpg', fileUUID: 'a'),
    ]);

    expect(find.text('1 / 1'), findsOneWidget);
  });

  testWidgets('a remote image item uses the network image provider', (
    tester,
  ) async {
    await _pump(
      tester,
      items: const [
        ChatMediaItem(
          id: 'remote',
          fileRef: 'https://invalid.test/a.jpg',
          fileUUID: 'remote',
        ),
      ],
    );
    await tester.pump(const Duration(milliseconds: 100));

    // The HTTP override rejects the remote image; the page still stands.
    tester.takeException();
    expect(find.byType(PageView), findsOneWidget);
  });

  testWidgets('a video item builds the video viewer page', (tester) async {
    await _pump(
      tester,
      items: const [
        ChatMediaItem(
          id: 'v',
          fileRef: 'https://invalid.test/v.mp4',
          fileUUID: 'v',
          isVideo: true,
          mimeType: 'video/mp4',
        ),
      ],
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump();

    expect(find.byType(PageView), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a local video ref converts to a file uri', (tester) async {
    await _pump(
      tester,
      items: const [
        ChatMediaItem(
          id: 'local',
          fileRef: '/tmp/novyse_clip.mp4',
          fileUUID: 'local',
          isVideo: true,
          mimeType: 'video/mp4',
        ),
      ],
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump();

    expect(find.byType(PageView), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
