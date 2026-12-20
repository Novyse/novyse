import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/color_picker/color_picker.dart';

final l10n = lookupAppL10n(const Locale('en'));

Widget _app(Widget child) => MaterialApp(
  localizationsDelegates: localizationsDelegates,
  supportedLocales: supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(body: child),
);

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(child));
  await tester.pumpAndSettle();
}

Future<void> _repump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(_app(child));
  await tester.pumpAndSettle();
}

String _hexText(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!.text;

Finder _gradientBar() => find.descendant(
  of: find.byType(ColorPicker),
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is GestureDetector &&
        widget.onTapUp != null &&
        widget.onHorizontalDragStart == null &&
        widget.onPanStart == null,
  ),
);

Finder _markerLane() => find.descendant(
  of: find.byType(ColorPicker),
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is GestureDetector &&
        widget.onHorizontalDragStart != null &&
        widget.onHorizontalDragUpdate != null &&
        widget.onVerticalDragStart == null,
  ),
);

void main() {
  testWidgets('didUpdateWidget refreshes colour and angle', (tester) async {
    await _pump(
      tester,
      const ColorPicker(
        initialColor: Color(0xFFFF0000),
        initialAngle: 10,
      ),
    );
    expect(_hexText(tester), 'FF0000');

    await _repump(
      tester,
      const ColorPicker(
        initialColor: Color(0xFF0000FF),
        initialAngle: 180,
      ),
    );

    expect(_hexText(tester), '0000FF');
  });

  testWidgets('didUpdateWidget refreshes gradient stops and modes', (
    tester,
  ) async {
    await _pump(
      tester,
      const ColorPicker(
        mode: ColorPickerMode.gradient,
        initialGradientColors: [Color(0xFFFF0000), Color(0xFF0000FF)],
      ),
    );

    await _repump(
      tester,
      const ColorPicker(
        mode: ColorPickerMode.gradient,
        gradientColors: 3,
      ),
    );
    expect(find.text('3'), findsOneWidget);

    await _repump(
      tester,
      const ColorPicker(
        mode: ColorPickerMode.gradient,
        initialGradientColors: [
          Color(0xFFFF0000),
          Color(0xFF00FF00),
          Color(0xFF0000FF),
        ],
      ),
    );
    expect(find.text('3'), findsOneWidget);

    await _repump(
      tester,
      const ColorPicker(
        mode: ColorPickerMode.color,
        allowModeSwitch: false,
      ),
    );
    expect(find.text(l10n.colorPickerModeColor), findsNothing);
  });

  testWidgets('switching back to color adopts the selected stop', (
    tester,
  ) async {
    Color? picked;
    await _pump(
      tester,
      ColorPicker(
        allowModeSwitch: true,
        onColorChanged: (color) => picked = color,
      ),
    );

    await tester.tap(find.text(l10n.colorPickerModeGradient));
    await tester.pumpAndSettle();

    final wheel = tester.widget<ColorWheel>(find.byType(ColorWheel));
    wheel.onChanged(const HSVColor.fromAHSV(1, 10, 0.5, 0.5));
    await tester.pump();
    wheel.onDragging?.call(true);
    await tester.pump();
    wheel.onDragging?.call(false);
    await tester.pump();

    await tester.tap(find.text(l10n.colorPickerModeColor));
    await tester.pumpAndSettle();

    expect(picked, isNotNull);
    expect(find.text(l10n.colorPickerModeGradient), findsOneWidget);
  });

  testWidgets('hex submit resyncs the field', (tester) async {
    await _pump(
      tester,
      const ColorPicker(initialColor: Color(0xFF123456)),
    );

    await tester.enterText(find.byType(TextField), '12');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(_hexText(tester), '123456');
  });

  testWidgets('gradient bar adds, selects and moves stops', (tester) async {
    final gradients = <LinearGradient>[];
    await _pump(
      tester,
      ColorPicker(
        mode: ColorPickerMode.gradient,
        onGradientChanged: gradients.add,
        gradientPreviewText: 'Preview',
      ),
    );

    final bar = _gradientBar();
    expect(bar, findsWidgets);
    await tester.tapAt(tester.getCenter(bar.first));
    await tester.pumpAndSettle();
    expect(find.text('3'), findsOneWidget);
    expect(gradients.last.colors, hasLength(3));

    final lane = _markerLane();
    expect(lane, findsOneWidget);
    final laneRect = tester.getRect(lane);
    final barWidth = laneRect.width - 64;
    final firstMarker = laneRect.topLeft + const Offset(32, 16);

    await tester.tapAt(firstMarker);
    await tester.pumpAndSettle();

    await tester.timedDragFrom(
      firstMarker,
      Offset(barWidth * 0.2, 0),
      const Duration(milliseconds: 200),
    );
    await tester.pumpAndSettle();

    expect(gradients, isNotEmpty);
    final gestures = tester.widgetList<GestureDetector>(lane);
    gestures.first.onHorizontalDragCancel?.call();
  });

  testWidgets('gradient slider and dial update the angle', (tester) async {
    final angles = <double>[];
    await _pump(
      tester,
      ColorPicker(
        mode: ColorPickerMode.gradient,
        showGradientAngle: true,
        onAngleChanged: angles.add,
      ),
    );

    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChanged!(180);
    await tester.pump();
    expect(angles.last, 180);

    final dial = find.descendant(
      of: find.byType(ColorPicker),
      matching: find.byWidgetPredicate(
        (widget) => widget is GestureDetector && widget.onPanStart != null,
      ),
    );
    expect(dial, findsOneWidget);
    final rect = tester.getRect(dial);
    final gesture = await tester.startGesture(
      rect.center,
      kind: PointerDeviceKind.touch,
    );
    await gesture.moveTo(rect.bottomLeft);
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(angles.length, greaterThan(1));
  });

  testWidgets('dragging the wheel changes hue and saturation', (tester) async {
    final colors = <Color>[];
    await _pump(
      tester,
      ColorPicker(
        initialColor: const Color(0xFFFF0000),
        onColorChanged: colors.add,
      ),
    );

    final wheelRect = tester.getRect(find.byType(ColorWheel));
    final center = wheelRect.center;
    final radius = wheelRect.width / 2;

    await tester.dragFrom(center + Offset(radius * 0.93, 0), const Offset(-20, 0));
    await tester.pump();
    expect(colors, isNotEmpty);

    final before = colors.length;
    await tester.dragFrom(center, const Offset(0, 30));
    await tester.pump();
    expect(colors.length, greaterThan(before));

    await tester.dragFrom(
      wheelRect.topLeft + const Offset(2, 2),
      const Offset(20, 20),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
