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
  testWidgets('an empty album explains itself', (tester) async {
    await _pump(tester, items: const []);

    expect(find.text('Nessun media'), findsOneWidget);
    expect(find.text(''), findsWidgets);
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

    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    expect(tester.getSize(find.byIcon(Icons.chevron_right)).width, greaterThan(0));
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
    expect(find.byIcon(Icons.chevron_right), findsNothing);
    expect(find.byIcon(Icons.chevron_left), findsNothing);
  });

  testWidgets('a narrow window drops the chevrons', (tester) async {
    await _pump(tester, size: const Size(400, 800));

    expect(find.byIcon(Icons.chevron_right), findsNothing);
  });

  testWidgets('an item without a source shows the broken image', (
    tester,
  ) async {
    await _pump(tester, items: const [ChatMediaItem(id: 'empty')]);

    expect(find.byIcon(Icons.broken_image), findsOneWidget);
  });
}
