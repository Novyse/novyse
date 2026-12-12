import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/chat/message/message_video.dart';

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(800, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(body: Center(child: child)),
      ),
    ),
  );
      await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
}

double? _aspect(WidgetTester tester) {
  final finder = find.descendant(
    of: find.byType(MessageVideo),
    matching: find.byType(AspectRatio),
  );
  if (finder.evaluate().isEmpty) return null;
  return tester.widget<AspectRatio>(finder.first).aspectRatio;
}

void main() {
  testWidgets('no source falls back to the placeholder box', (tester) async {
    await _pump(tester, const MessageVideo(fileRef: null, uuid: ''));

    expect(_aspect(tester), closeTo(16 / 9, 0.001));
    expect(find.byType(CircularProgressIndicator), findsWidgets);
  });

  testWidgets('the duration is shown as minutes and seconds', (tester) async {
    await _pump(
      tester,
      const MessageVideo(fileRef: 'missing.mp4', uuid: '', duration: 65),
    );

    expect(find.text('1:05'), findsOneWidget);
  });

  testWidgets('a sub-minute duration keeps two digits', (tester) async {
    await _pump(
      tester,
      const MessageVideo(fileRef: 'missing.mp4', uuid: '', duration: 7),
    );

    expect(find.text('0:07'), findsOneWidget);
  });

  testWidgets('a pending upload overlays a spinner', (tester) async {
    await _pump(
      tester,
      const MessageVideo(fileRef: 'missing.mp4', uuid: '', isPending: true),
    );

    expect(find.byType(CircularProgressIndicator), findsWidgets);
  });

  testWidgets('single videos use the metadata aspect ratio', (tester) async {
    await _pump(
      tester,
      const MessageVideo(
        fileRef: null,
        uuid: '',
        width: 1000,
        height: 500,
      ),
    );

    expect(_aspect(tester), closeTo(2, 0.001));
  });

  testWidgets('an explicit aspect ratio wins over the metadata', (
    tester,
  ) async {
    await _pump(
      tester,
      const MessageVideo(
        fileRef: null,
        uuid: '',
        width: 1000,
        height: 500,
        aspectRatio: 0.75,
      ),
    );

    expect(_aspect(tester), closeTo(0.75, 0.001));
  });

  testWidgets('grid videos clamp extreme ratios', (tester) async {
    await _pump(
      tester,
      const MessageVideo(
        fileRef: null,
        uuid: '',
        isSingle: false,
        width: 4000,
        height: 1000,
      ),
    );

    expect(_aspect(tester), closeTo(2.0, 0.001));
  });

  testWidgets('a tall grid video clamps the other way', (tester) async {
    await _pump(
      tester,
      const MessageVideo(
        fileRef: null,
        uuid: '',
        isSingle: false,
        width: 500,
        height: 2000,
      ),
    );

    expect(_aspect(tester), closeTo(0.5, 0.001));
  });

  testWidgets('changing the file resets the player state', (tester) async {
    await _pump(tester, const MessageVideo(fileRef: null, uuid: 'one'));
    expect(find.byType(MessageVideo), findsOneWidget);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: MessageVideo(
                fileRef: 'missing.mp4',
                uuid: 'two',
                duration: 10,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('0:10'), findsOneWidget);
  });
}
