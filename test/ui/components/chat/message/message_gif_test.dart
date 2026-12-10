import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/chat/message/message_gif.dart';
import 'package:photo_view/photo_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MessageGif Widget Tests', () {
    testWidgets('renders MessageGif with valid URL', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageGif(
              url: 'https://media.giphy.com/media/test/giphy.gif',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(MessageGif), findsOneWidget);
    });

    testWidgets('empty URL renders empty container without crashing', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: MessageGif(url: '')),
        ),
      );
      await tester.pump();

      expect(find.byType(MessageGif), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders nothing for a non-GIF URL', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: MessageGif(url: 'https://x.test/a.png')),
        ),
      );

      expect(find.byType(CachedNetworkImage), findsNothing);
    });

    testWidgets('uses the GIF URL and caps the tile size', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageGif(url: 'https://x.test/a.gif'),
          ),
        ),
      );

      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(image.imageUrl, 'https://x.test/a.gif');

      final size = tester.getSize(find.byType(SizedBox).last);
      expect(size.width, lessThanOrEqualTo(240));
      expect(size.height, lessThanOrEqualTo(320));
    });

    testWidgets('opens the PhotoView viewer on tap', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageGif(url: 'https://x.test/c.gif'),
          ),
        ),
      );

      await tester.tap(
        find
            .descendant(
              of: find.byType(MessageGif),
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(PhotoView), findsOneWidget);
      expect(find.byType(AppBar), findsOneWidget);

      // The placeholder never stops spinning without a network, so the test
      // ends instead of waiting for a settled tree.
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
