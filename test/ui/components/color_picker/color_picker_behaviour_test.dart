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

void main() {
  testWidgets('the hex field reports the typed colour', (tester) async {
    Color? picked;
    await _pump(tester, ColorPicker(onColorChanged: (c) => picked = c));

    await tester.enterText(find.byType(TextField), '00FF00');
    await tester.pump();

    expect(picked, const Color(0xFF00FF00));
  });

  testWidgets('a full black keeps saturation from the current colour', (
    tester,
  ) async {
    Color? picked;
    await _pump(
      tester,
      ColorPicker(initialColor: const Color(0xFFFF0000), onColorChanged: (c) => picked = c),
    );

    await tester.enterText(find.byType(TextField), '000000');
    await tester.pump();

    // Black has no hue of its own: the hue survives, value is zero.
    final hsv = HSVColor.fromColor(picked!);
    expect(hsv.value, 0);
    expect(hsv.hue, closeTo(0, 1));
  });

  testWidgets('the mode switch emits a two-stop gradient', (tester) async {
    LinearGradient? gradient;
    await _pump(
      tester,
      ColorPicker(
        allowModeSwitch: true,
        onGradientChanged: (g) => gradient = g,
      ),
    );

    expect(find.text(l10n.colorPickerModeGradient), findsOneWidget);
    await tester.tap(find.text(l10n.colorPickerModeGradient));
    await tester.pumpAndSettle();

    expect(gradient, isNotNull);
    expect(gradient!.colors, hasLength(2));
    expect(gradient!.stops, [0.0, 1.0]);
    expect(find.text(l10n.colorPickerColors), findsOneWidget);
  });

  testWidgets('adding a colour splits the largest gap', (tester) async {
    final gradients = <LinearGradient>[];
    await _pump(
      tester,
      ColorPicker(
        mode: ColorPickerMode.gradient,
        onGradientChanged: gradients.add,
      ),
    );

    await tester.tap(find.byTooltip(l10n.colorPickerAddColor));
    await tester.pumpAndSettle();

    expect(gradients.last.colors, hasLength(3));
    expect(gradients.last.stops![1], closeTo(0.5, 0.001));

    await tester.tap(find.byTooltip(l10n.colorPickerAddColor));
    await tester.pumpAndSettle();

    expect(gradients.last.colors, hasLength(4));
  });

  testWidgets('removing is gated until a third colour exists', (tester) async {
    await _pump(tester, const ColorPicker(mode: ColorPickerMode.gradient));

    IconButton remove() => tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip(l10n.colorPickerRemoveColor),
        matching: find.byType(IconButton),
      ),
    );

    expect(remove().onPressed, isNull);

    await tester.tap(find.byTooltip(l10n.colorPickerAddColor));
    await tester.pumpAndSettle();
    expect(remove().onPressed, isNotNull);

    await tester.tap(find.byTooltip(l10n.colorPickerRemoveColor));
    await tester.pumpAndSettle();
    expect(remove().onPressed, isNull);
  });

  testWidgets('initial gradient colours and positions are used as given', (
    tester,
  ) async {
    const red = Color(0xFFFF0000);
    const green = Color(0xFF00FF00);
    const blue = Color(0xFF0000FF);

    await _pump(
      tester,
      const ColorPicker(
        mode: ColorPickerMode.gradient,
        initialGradientColors: [red, green, blue],
        initialGradientPositions: [0.0, 0.3, 1.0],
        gradientPreviewText: 'Preview',
      ),
    );

    expect(find.text('Preview'), findsOneWidget);
    expect(find.byTooltip(l10n.colorPickerAddColor), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('the painted colour swatch follows the initial colour', (
    tester,
  ) async {
    await _pump(
      tester,
      const ColorPicker(initialColor: Color(0xFF123456)),
    );

    final container = tester.widget<Container>(
      find.descendant(
        of: find.byType(ColorPicker),
        matching: find.byType(Container),
      ).first,
    );

    expect((container.decoration! as BoxDecoration).color, const Color(0xFF123456));
  });
}
