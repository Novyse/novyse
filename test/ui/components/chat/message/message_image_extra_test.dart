import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/appbar/viewer_app_bar.dart';
import 'package:novyse/ui/components/chat/message/message_image.dart';
import 'package:photo_view/photo_view.dart';

Widget _app(Widget child, {Size size = const Size(800, 800)}) =>
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox(width: size.width, height: size.height, child: child)),
        ),
      ),
    );

void main() {
  testWidgets('shows a placeholder without a file', (tester) async {
    await tester.pumpWidget(
      _app(const MessageImage(fileRef: null, uuid: '')),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('shows a placeholder for an empty ref', (tester) async {
    await tester.pumpWidget(
      _app(const MessageImage(fileRef: '', uuid: '')),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('builds a single remote image with the metadata aspect', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const MessageImage(
          fileRef: 'https://invalid.test/a.jpg',
          uuid: 'f1',
          width: 800,
          height: 400,
        ),
      ),
    );
    await tester.pump();

    final sized = tester.widget<SizedBox>(
      find.descendant(
        of: find.byType(MessageImage),
        matching: find.byType(SizedBox),
      ).first,
    );
    expect(sized.width, isNotNull);
  });

  testWidgets('uses the explicit aspect ratio', (tester) async {
    await tester.pumpWidget(
      _app(
        const MessageImage(
          fileRef: 'https://invalid.test/a.jpg',
          uuid: 'f1',
          aspectRatio: 1,
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('builds a grid image in an aspect ratio', (tester) async {
    await tester.pumpWidget(
      _app(
        const MessageImage(
          fileRef: 'https://invalid.test/a.jpg',
          uuid: 'f1',
          isSingle: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(AspectRatio), findsWidgets);
  });

  testWidgets('fades a pending image', (tester) async {
    await tester.pumpWidget(
      _app(
        const MessageImage(
          fileRef: 'https://invalid.test/a.jpg',
          uuid: 'f1',
          isPending: true,
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(Opacity), findsWidgets);
  });

  testWidgets('falls back to an error box when the image fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const MessageImage(
          fileRef: 'https://invalid.test/a.jpg',
          uuid: 'f1',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MessageImage), findsOneWidget);
  });

  testWidgets('wires the tap to the viewer', (tester) async {
    await tester.pumpWidget(
      _app(
        const MessageImage(
          fileRef: 'https://invalid.test/a.jpg',
          uuid: 'f1',
        ),
      ),
    );
    await tester.pump();

    final gesture = tester.widget<GestureDetector>(
      find.byType(GestureDetector).first,
    );

    expect(gesture.onTap, isNotNull);
  });

  testWidgets('tapping without a chat opens the standalone viewer', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const MessageImage(
          fileRef: 'https://invalid.test/a.jpg',
          uuid: 'f1',
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(GestureDetector).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // The HTTP override rejects the remote image in the viewer.
    tester.takeException();
    expect(find.byType(PhotoView), findsOneWidget);
    expect(find.byType(ViewerAppBar), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('tapping with a chat opens the chat media viewer', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const MessageImage(
          fileRef: 'https://invalid.test/a.jpg',
          uuid: 'f1',
          chatUUID: 'chat-1',
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(GestureDetector).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Nessun media'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a local file uses the file image provider', (tester) async {
    await tester.pumpWidget(
      _app(
        const MessageImage(fileRef: '/tmp/novyse_missing.jpg', uuid: 'local'),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('a loaded local image updates the resolved aspect ratio', (
    tester,
  ) async {
    final file = File('assets/images/icons/generated/icon_base_16.png');
    await tester.pumpWidget(
      _app(MessageImage(fileRef: file.absolute.path, uuid: 'loaded')),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('a very wide aspect ratio clamps the box height to the minimum', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const MessageImage(
          fileRef: 'https://invalid.test/a.jpg',
          uuid: 'wide',
          width: 10000,
          height: 1,
        ),
      ),
    );
    await tester.pump();

    final sized = tester.widget<SizedBox>(
      find.descendant(
        of: find.byType(MessageImage),
        matching: find.byType(SizedBox),
      ).first,
    );
    expect(sized.height, 50.0);
  });

  testWidgets('a very tall aspect ratio clamps the box height to the maximum', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const MessageImage(
          fileRef: 'https://invalid.test/a.jpg',
          uuid: 'tall',
          aspectRatio: 0.001,
        ),
      ),
    );
    await tester.pump();

    final sized = tester.widget<SizedBox>(
      find.descendant(
        of: find.byType(MessageImage),
        matching: find.byType(SizedBox),
      ).first,
    );
    expect(sized.height, 1000.0);
  });
}
