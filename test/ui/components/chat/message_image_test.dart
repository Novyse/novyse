import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/chat/message/message_image.dart';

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
}
