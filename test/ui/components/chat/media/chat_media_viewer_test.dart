import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/ui/components/chat/media/chat_media_viewer.dart';

MessageModel _message({
  required int id,
  required DateTime createdAt,
  List<Map<String, dynamic>> files = const [],
}) => MessageModel(
  id: id,
  chatUUID: 'chat-1',
  userUUID: 'me',
  createdAt: createdAt,
  files: files,
);

Future<void> _pump(
  WidgetTester tester, {
  List<ChatMediaItem>? items,
  String? initialFileUUID,
  String? initialUrl,
  Size size = const Size(400, 800),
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
  group('collectChatMedia', () {
    test('walks the messages in chronological order', () {
      final items = collectChatMedia([
        _message(
          id: 2,
          createdAt: DateTime(2026, 1, 2),
          files: [
            {
              'uuid': 'img-2',
              'name': 'b.png',
              'mimeType': 'image/png',
              'ref': 'img-2.png',
            },
          ],
        ),
        _message(
          id: 1,
          createdAt: DateTime(2026, 1, 1),
          files: [
            {
              'uuid': 'img-1',
              'name': 'a.png',
              'mimeType': 'image/png',
              'uri': '/tmp/a.png',
            },
          ],
        ),
      ]);

      expect(items.map((e) => e.id), ['img-1', 'img-2']);
      // The direct uri wins over the storage ref.
      expect(items.first.fileRef, '/tmp/a.png');
      expect(items.last.fileRef, 'img-2.png');
      expect(items.every((e) => !e.isVideo), isTrue);
    });

    test('flags videos and keeps their mime type', () {
      final items = collectChatMedia([
        _message(
          id: 1,
          createdAt: DateTime(2026, 1, 1),
          files: [
            {
              'uuid': 'vid-1',
              'name': 'clip.mp4',
              'mimeType': 'video/mp4',
              'ref': 'vid-1.mp4',
            },
          ],
        ),
      ]);

      expect(items.single.isVideo, isTrue);
      expect(items.single.mimeType, 'video/mp4');
      expect(items.single.fileUUID, 'vid-1');
    });

    test('skips documents and audio', () {
      final items = collectChatMedia([
        _message(
          id: 1,
          createdAt: DateTime(2026, 1, 1),
          files: [
            {'uuid': 'd', 'name': 'a.pdf', 'mimeType': 'application/pdf'},
            {'uuid': 'a', 'name': 'b.mp3', 'mimeType': 'audio/mpeg'},
          ],
        ),
      ]);

      expect(items, isEmpty);
    });

    test('is empty without messages', () {
      expect(collectChatMedia(const []), isEmpty);
    });
  });

  group('ChatMediaViewerPage', () {
    testWidgets('shows the empty state without media', (tester) async {
      await _pump(tester);

      expect(find.text('Nessun media'), findsOneWidget);
      expect(find.textContaining('/'), findsNothing);
    });

    testWidgets('counts the items and starts on the first', (tester) async {
      await _pump(
        tester,
        items: const [ChatMediaItem(id: 'a'), ChatMediaItem(id: 'b')],
      );

      expect(find.text('1 / 2'), findsOneWidget);
    });

    testWidgets('starts on the initial file', (tester) async {
      await _pump(
        tester,
        items: const [
          ChatMediaItem(id: 'a'),
          ChatMediaItem(id: 'b'),
          ChatMediaItem(id: 'c'),
        ],
        initialFileUUID: 'c',
      );

      expect(find.text('3 / 3'), findsOneWidget);
    });

    testWidgets('falls back to the first item for an unknown id', (
      tester,
    ) async {
      await _pump(
        tester,
        items: const [ChatMediaItem(id: 'a'), ChatMediaItem(id: 'b')],
        initialFileUUID: 'missing',
      );

      expect(find.text('1 / 2'), findsOneWidget);
    });

    testWidgets('an empty reference renders the broken image placeholder', (
      tester,
    ) async {
      await _pump(tester, items: const [ChatMediaItem(id: 'a')]);

      expect(find.byIcon(Icons.broken_image), findsOneWidget);
    });

    testWidgets('a wide window offers the side arrows', (tester) async {
      await _pump(
        tester,
        size: const Size(1000, 800),
        items: const [ChatMediaItem(id: 'a'), ChatMediaItem(id: 'b')],
      );

      expect(find.byKey(const ValueKey('media-next')), findsOneWidget);
      expect(find.byKey(const ValueKey('media-previous')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('media-next')));
      await tester.pumpAndSettle();

      expect(find.text('2 / 2'), findsOneWidget);
    });

    testWidgets('the arrows are hidden on a narrow window', (tester) async {
      await _pump(
        tester,
        items: const [ChatMediaItem(id: 'a'), ChatMediaItem(id: 'b')],
      );

      expect(find.byKey(const ValueKey('media-next')), findsNothing);
    });

    testWidgets('the right arrow key moves forward', (tester) async {
      await _pump(
        tester,
        items: const [ChatMediaItem(id: 'a'), ChatMediaItem(id: 'b')],
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();

      expect(find.text('2 / 2'), findsOneWidget);
    });

    testWidgets('the left arrow key stops at the first item', (tester) async {
      await _pump(
        tester,
        items: const [ChatMediaItem(id: 'a'), ChatMediaItem(id: 'b')],
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();

      expect(find.text('1 / 2'), findsOneWidget);
    });

    testWidgets('escape closes the viewer', (tester) async {
      await _pump(tester, items: const [ChatMediaItem(id: 'a')]);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byType(ChatMediaViewerPage), findsOneWidget);
    });

    testWidgets('swiping the page updates the counter', (tester) async {
      await _pump(
        tester,
        items: const [ChatMediaItem(id: 'a'), ChatMediaItem(id: 'b')],
      );

      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pumpAndSettle();

      expect(find.text('2 / 2'), findsOneWidget);
    });
  });
}
