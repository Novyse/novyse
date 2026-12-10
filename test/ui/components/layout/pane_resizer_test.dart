import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/layout/pane_resizer.dart';

Future<void> _pump(
  WidgetTester tester, {
  required ValueChanged<double> onDrag,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Row(
          children: [
            const Expanded(child: SizedBox()),
            PaneResizer(onDrag: onDrag),
            const Expanded(child: SizedBox()),
          ],
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('keeps the strip and pill sizes', (tester) async {
    await _pump(tester, onDrag: (_) {});

    expect(
      tester.getSize(find.byType(PaneResizer)).width,
      PaneResizer.stripWidth,
    );
    expect(
      tester.getSize(find.byType(AnimatedContainer)).height,
      PaneResizer.pillHeight,
    );
    expect(
      tester.getSize(find.byType(AnimatedContainer)).width,
      PaneResizer.pillWidth,
    );
  });

  testWidgets('forwards the horizontal drag deltas', (tester) async {
    final deltas = <double>[];
    await _pump(tester, onDrag: deltas.add);

    await tester.drag(find.byType(PaneResizer), const Offset(30, 0));
    await tester.pumpAndSettle();

    expect(deltas, isNotEmpty);
    expect(deltas.fold<double>(0, (sum, d) => sum + d), closeTo(30, 1));
  });

  testWidgets('highlights the pill on hover and leaves it on exit', (
    tester,
  ) async {
    await _pump(tester, onDrag: (_) {});

    Color colorOf() {
      final container = tester.widget<AnimatedContainer>(
        find.byType(AnimatedContainer),
      );
      return (container.decoration! as BoxDecoration).color!;
    }

    final idle = colorOf();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(
      location: tester.getCenter(find.byType(PaneResizer)),
    );
    addTearDown(gesture.removePointer);
    await tester.pumpAndSettle();

    final hovered = colorOf();
    expect(hovered, isNot(idle));

    await gesture.moveTo(Offset.zero);
    await tester.pumpAndSettle();

    expect(colorOf(), idle);
  });
}
