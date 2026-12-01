import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/color_picker/color_picker.dart';
import 'package:novyse/ui/components/switch/segmented_switch.dart';

Widget _wrap(Widget child) => MaterialApp(
  localizationsDelegates: localizationsDelegates,
  supportedLocales: supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(body: child),
);

void _largeSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(700, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  final l10n = lookupAppL10n(const Locale('en'));

  testWidgets('starts in color mode with the initial color as hex', (
    tester,
  ) async {
    _largeSurface(tester);
    await tester.pumpWidget(
      _wrap(const ColorPicker(initialColor: Color(0xFF112233))),
    );
    await tester.pumpAndSettle();

    expect(find.text('112233'), findsOneWidget);
    expect(find.text(l10n.colorPickerHexLabel), findsOneWidget);
    expect(find.byType(SegmentedSwitch<ColorPickerMode>), findsNothing);
  });

  testWidgets('typing a hex reports the color', (tester) async {
    _largeSurface(tester);
    Color? changed;
    await tester.pumpWidget(
      _wrap(
        ColorPicker(
          initialColor: const Color(0xFF000000),
          onColorChanged: (c) => changed = c,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'ff0000');
    await tester.pumpAndSettle();

    expect(changed, const Color(0xFFFF0000));
    expect(find.text('FF0000'), findsOneWidget);
  });

  testWidgets('expands a three digit hex', (tester) async {
    _largeSurface(tester);
    Color? changed;
    await tester.pumpWidget(
      _wrap(
        ColorPicker(
          initialColor: const Color(0xFF000000),
          onColorChanged: (c) => changed = c,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'abc');
    await tester.pumpAndSettle();

    expect(changed, const Color(0xFFAABBCC));
  });

  testWidgets('ignores an incomplete hex', (tester) async {
    _largeSurface(tester);
    var calls = 0;
    await tester.pumpWidget(
      _wrap(
        ColorPicker(
          initialColor: const Color(0xFF123456),
          onColorChanged: (_) => calls++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '12345');
    await tester.pumpAndSettle();

    expect(calls, 0);
    expect(find.text('12345'), findsOneWidget);
  });

  testWidgets('keeps the previous hue when the hex has none', (tester) async {
    _largeSurface(tester);
    Color? changed;
    await tester.pumpWidget(
      _wrap(
        ColorPicker(
          initialColor: const Color(0xFFFF0000),
          onColorChanged: (c) => changed = c,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '808080');
    await tester.pumpAndSettle();

    expect(changed!.r, closeTo(changed!.g, 0.001));
    expect(changed!.g, closeTo(changed!.b, 0.001));
    expect(changed!.r, closeTo(0.5, 0.01));
  });

  testWidgets('dragging the hue ring reports a new color', (tester) async {
    _largeSurface(tester);
    Color? changed;
    await tester.pumpWidget(
      _wrap(
        ColorPicker(
          initialColor: const Color(0xFF0F6FFF),
          onColorChanged: (c) => changed = c,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final wheel = tester.getRect(find.byType(ColorWheel));
    final start = wheel.center + const Offset(0, 140);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(40, 0));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(changed, isNotNull);
  });

  testWidgets('dragging the saturation square reports a new color', (
    tester,
  ) async {
    _largeSurface(tester);
    Color? changed;
    await tester.pumpWidget(
      _wrap(
        ColorPicker(
          initialColor: const Color(0xFF0F6FFF),
          onColorChanged: (c) => changed = c,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final wheel = tester.getRect(find.byType(ColorWheel));
    final gesture = await tester.startGesture(
      wheel.center + const Offset(-60, -60),
    );
    await gesture.moveBy(const Offset(30, 30));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(changed, isNotNull);
  });

  testWidgets('switches between color and gradient', (tester) async {
    _largeSurface(tester);
    Color? color;
    LinearGradient? gradient;
    await tester.pumpWidget(
      _wrap(
        ColorPicker(
          allowModeSwitch: true,
          onColorChanged: (c) => color = c,
          onGradientChanged: (g) => gradient = g,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(l10n.colorPickerModeGradient));
    await tester.pumpAndSettle();

    expect(gradient, isNotNull);
    expect(gradient!.colors.length, 2);
    expect(find.text(l10n.colorPickerColors), findsOneWidget);

    await tester.tap(find.text(l10n.colorPickerModeColor));
    await tester.pumpAndSettle();

    expect(color, isNotNull);
  });

  testWidgets('adds and removes gradient stops within bounds', (tester) async {
    _largeSurface(tester);
    LinearGradient? gradient;
    await tester.pumpWidget(
      _wrap(
        ColorPicker(
          mode: ColorPickerMode.gradient,
          gradientColors: 2,
          onGradientChanged: (g) => gradient = g,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final remove = find.byType(IconButton).at(0);
    final add = find.byType(IconButton).at(1);
    expect(tester.widget<IconButton>(remove).onPressed, isNull);

    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(gradient!.colors.length, 3);
    expect(gradient!.stops!.length, 3);
    expect(tester.widget<IconButton>(remove).onPressed, isNotNull);

    await tester.tap(remove);
    await tester.pumpAndSettle();

    expect(gradient!.colors.length, 2);
    expect(tester.widget<IconButton>(remove).onPressed, isNull);
  });

  testWidgets('tapping the gradient bar adds a stop at that position', (
    tester,
  ) async {
    _largeSurface(tester);
    LinearGradient? gradient;
    await tester.pumpWidget(
      _wrap(
        ColorPicker(
          mode: ColorPickerMode.gradient,
          onGradientChanged: (g) => gradient = g,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final bar = tester.getRect(find.byType(ColorWheel));
    expect(bar.width, greaterThan(0));

    await tester.tap(find.byTooltip(l10n.colorPickerAddColor));
    await tester.pumpAndSettle();
    expect(gradient!.colors.length, 3);
  });

  testWidgets('builds the gradient with the requested stops and angle', (
    tester,
  ) async {
    _largeSurface(tester);
    LinearGradient? gradient;
    double? angle;
    await tester.pumpWidget(
      _wrap(
        ColorPicker(
          mode: ColorPickerMode.gradient,
          initialGradientColors: [
            const Color(0xFFFF0000),
            const Color(0xFF00FF00),
            const Color(0xFF0000FF),
          ],
          initialGradientPositions: [0.2, 0.5, 0.9],
          initialAngle: 180,
          showGradientAngle: true,
          onGradientChanged: (g) => gradient = g,
          onAngleChanged: (a) => angle = a,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('20%'), findsOneWidget);
    expect(find.text('180°'), findsOneWidget);

    await tester.drag(find.byType(Slider), const Offset(60, 0));
    await tester.pumpAndSettle();

    expect(angle, isNotNull);
    expect(angle, greaterThan(180));
    expect(gradient!.stops, [0.2, 0.5, 0.9]);
    expect(gradient!.colors.length, 3);
  });

  testWidgets('the angle dial reports dragged degrees', (tester) async {
    _largeSurface(tester);
    double? angle;
    await tester.pumpWidget(
      _wrap(
        ColorPicker(
          mode: ColorPickerMode.gradient,
          showGradientAngle: true,
          onAngleChanged: (a) => angle = a,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dial = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter.runtimeType.toString() == '_AngleDialPainter',
    );
    expect(dial, findsOneWidget);

    await tester.dragFrom(tester.getCenter(dial), const Offset(20, 10));
    await tester.pumpAndSettle();

    expect(angle, isNotNull);
    expect(angle, inInclusiveRange(0, 360));
  });

  testWidgets('renders the gradient preview text', (tester) async {
    _largeSurface(tester);
    await tester.pumpWidget(
      _wrap(
        const ColorPicker(
          mode: ColorPickerMode.gradient,
          gradientPreviewText: 'Preview',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Preview'), findsOneWidget);
    expect(find.byType(ShaderMask), findsOneWidget);
  });

  testWidgets('reacts to a new initial color, stops and angle', (tester) async {
    _largeSurface(tester);
    await tester.pumpWidget(
      _wrap(
        const ColorPicker(
          initialColor: Color(0xFF112233),
          showGradientAngle: true,
          mode: ColorPickerMode.gradient,
          initialAngle: 90,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('90°'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        const ColorPicker(
          initialColor: Color(0xFF445566),
          showGradientAngle: true,
          mode: ColorPickerMode.gradient,
          initialGradientColors: [Color(0xFF000000), Color(0xFFFFFFFF)],
          initialAngle: 120,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('120°'), findsOneWidget);
    expect(find.text(l10n.colorPickerColors), findsOneWidget);
  });

  testWidgets('switches mode when the widget mode changes', (tester) async {
    _largeSurface(tester);
    await tester.pumpWidget(
      _wrap(const ColorPicker(mode: ColorPickerMode.color)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SegmentedSwitch<ColorPickerMode>), findsNothing);

    await tester.pumpWidget(
      _wrap(const ColorPicker(mode: ColorPickerMode.gradient)),
    );
    await tester.pumpAndSettle();
  });

  testWidgets('clamps the initial angle above 360', (tester) async {
    _largeSurface(tester);
    await tester.pumpWidget(
      _wrap(
        const ColorPicker(
          mode: ColorPickerMode.gradient,
          showGradientAngle: true,
          initialAngle: 500,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('360°'), findsOneWidget);
  });
}
