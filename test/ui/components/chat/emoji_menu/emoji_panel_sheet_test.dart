import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/chat/emoji_menu/emoji_panel_sheet.dart';

Future<void> _pump(
  WidgetTester tester, {
  double height = 300,
  double? maxDrag,
  ValueChanged<double>? onDragOffset,
  VoidCallback? onDismiss,
  Widget? child,
  Animation<double>? animation,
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
            animation: animation,
            child: child ?? const Text('panel'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('hides itself with a zero height', (tester) async {
    await _pump(tester, height: 0);

    expect(find.text('panel'), findsNothing);
    expect(find.byType(GestureDetector), findsNothing);
  });

  testWidgets('renders the handle above the child', (tester) async {
    await _pump(tester);

    expect(find.text('panel'), findsOneWidget);
    expect(find.byType(GestureDetector), findsOneWidget);
  });

  testWidgets('keeps only the handle on a tiny height', (tester) async {
    await _pump(tester, height: 20);

    expect(find.text('panel'), findsNothing);
    expect(find.byType(GestureDetector), findsOneWidget);
  });

  testWidgets('a small drag reports the offset and snaps back', (tester) async {
    final offsets = <double>[];
    await _pump(tester, onDragOffset: offsets.add);

    await tester.drag(find.byType(GestureDetector), const Offset(0, 20));
    await tester.pumpAndSettle();

    expect(offsets, isNotEmpty);
    expect(offsets.last, 0);
  });

  testWidgets('a long drag dismisses the sheet', (tester) async {
    var dismissed = 0;
    await _pump(tester, onDismiss: () => dismissed++);

    await tester.drag(find.byType(GestureDetector), const Offset(0, 120));
    await tester.pumpAndSettle();

    expect(dismissed, 1);
  });

  testWidgets('clamps the drag to maxDrag and dismisses past a quarter', (
    tester,
  ) async {
    var dismissed = 0;
    final offsets = <double>[];
    await _pump(
      tester,
      maxDrag: 40,
      onDragOffset: offsets.add,
      onDismiss: () => dismissed++,
    );

    await tester.drag(find.byType(GestureDetector), const Offset(0, 30));
    await tester.pumpAndSettle();

    expect(offsets.every((o) => o <= 40), isTrue);
    expect(dismissed, 1);
  });

  testWidgets('wraps the sheet in the slide transition', (tester) async {
    final controller = AnimationController(
      vsync: const TestVSync(),
      duration: const Duration(milliseconds: 100),
    );
    addTearDown(controller.dispose);

    await _pump(tester, animation: controller);

    expect(
      find.descendant(
        of: find.byType(EmojiPanelSheet),
        matching: find.byType(SlideTransition),
      ),
      findsOneWidget,
    );
  });
}
