import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/appbar/viewer_app_bar.dart';
import 'package:novyse/ui/components/chat/message/message_gif.dart';
import 'package:novyse/ui/components/huge_icon.dart';
import 'package:photo_view/photo_view.dart';

class _FakeImageProvider extends ImageProvider<_FakeImageProvider> {
  _FakeImageProvider(this.image);

  final ui.Image image;

  @override
  Future<_FakeImageProvider> obtainKey(ImageConfiguration configuration) async =>
      this;

  @override
  ImageStreamCompleter loadImage(
    _FakeImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      Future<ImageInfo>.value(ImageInfo(image: image)),
    );
  }
}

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
      expect(find.byType(ViewerAppBar), findsOneWidget);

      // The placeholder never stops spinning without a network, so the test
      // ends instead of waiting for a settled tree.
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a loaded image updates the aspect and caps a tall ratio', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: MessageGif(url: 'https://x.test/a.gif')),
        ),
      );
      await tester.pump();

      late ui.Image image;
      await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        canvas.drawColor(const Color(0xFF00FF00), BlendMode.src);
        image = await recorder.endRecording().toImage(10, 40);
      });

      final cached = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      final context = tester.element(find.byType(MessageGif));
      final built = cached.imageBuilder!(context, _FakeImageProvider(image));
      expect(built, isNotNull);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      final size = tester.getSize(find.byType(SizedBox).last);
      expect(size.height, lessThanOrEqualTo(320));
      image.dispose();
    });

    testWidgets('error and loading placeholders render their states', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: MessageGif(url: 'https://invalid.test/c.gif')),
        ),
      );
      await tester.pump();

      final cached = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      final context = tester.element(find.byType(MessageGif));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: cached.errorWidget!(context, 'url', Exception('boom')),
          ),
        ),
      );
      expect(find.byType(AppHugeIcon), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: MessageGif(url: 'https://invalid.test/c.gif')),
        ),
      );
      await tester.pump();
      await tester.tap(find.byType(ClipRRect));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final photoView = tester.widget<PhotoView>(find.byType(PhotoView));
      final loading = photoView.loadingBuilder!(
        tester.element(find.byType(PhotoView)),
        const ImageChunkEvent(cumulativeBytesLoaded: 5, expectedTotalBytes: 10),
      );
      expect(loading, isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
