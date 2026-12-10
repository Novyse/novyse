import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/chat/emoji_menu/emoji_panel_sheet.dart';

Future<void> _pump(
  WidgetTester tester, {
  double height = 300,
  double? maxDrag,
  ValueChanged<double>? onDragOffset,
  VoidCallback? onDismiss,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: EmojiPanelSheet(
            height: height,
            maxDrag: maxDrag,
            onDragOffset: onDragOffset,
            onDismiss: onDismiss ?? () {},
            child: const Text('panel'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('a fast flick dismisses the sheet', (tester) async {
    var dismissed = 0;
    await _pump(tester, onDismiss: () => dismissed++);

    await tester.timedDrag(
      find.byType(GestureDetector),
      const Offset(0, 60),
      const Duration(milliseconds: 40),
    );
    await tester.pumpAndSettle();

    expect(dismissed, 1);
  });

  testWidgets('a cancelled drag above the threshold dismisses', (tester) async {
    var dismissed = 0;
    await _pump(tester, maxDrag: 40, onDismiss: () => dismissed++);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(GestureDetector)),
    );
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();
    await gesture.cancel();
    await tester.pumpAndSettle();

    expect(dismissed, 1);
  });

  testWidgets('a cancelled small drag snaps back', (tester) async {
    var dismissed = 0;
    final offsets = <double>[];
    await _pump(
      tester,
      onDragOffset: offsets.add,
      onDismiss: () => dismissed++,
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(GestureDetector)),
    );
    await gesture.moveBy(const Offset(0, 10));
    await tester.pump();
    await gesture.cancel();
    await tester.pumpAndSettle();

    expect(dismissed, 0);
    expect(offsets.last, 0);
  });

  testWidgets('a shrink clamps the current offset', (tester) async {
    final offsets = <double>[];
    await _pump(tester, height: 400, maxDrag: 200, onDragOffset: offsets.add);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(GestureDetector)),
    );
    await gesture.moveBy(const Offset(0, 100));
    await tester.pump();
    await gesture.cancel();
    await tester.pumpAndSettle();

    await _pump(tester, height: 400, maxDrag: 20, onDragOffset: offsets.add);
    await tester.pump();

    expect(offsets.last, 20);
  });
}
