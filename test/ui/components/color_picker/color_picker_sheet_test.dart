import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/color_picker/color_picker.dart';
import 'package:novyse/ui/components/color_picker/color_picker_sheet.dart';

final en = AppLocalizationsEn();

Future<void> pumpSheet(
  WidgetTester tester, {
  ColorPickerMode mode = ColorPickerMode.color,
  ValueChanged<Color>? onColorChanged,
  ValueChanged<double>? onAngleChanged,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showColorPickerSheet(
                context: context,
                mode: mode,
                allowModeSwitch: true,
                showGradientAngle: true,
                onColorChanged: onColorChanged,
                onAngleChanged: onAngleChanged,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('opens the picker in the overlay with its title', (tester) async {
    await pumpSheet(tester);

    expect(find.text(en.colorPickerTitle), findsOneWidget);
    expect(find.byType(ColorPicker), findsOneWidget);
  });

  testWidgets('forwards the requested mode and options', (tester) async {
    await pumpSheet(tester, mode: ColorPickerMode.gradient);

    final picker = tester.widget<ColorPicker>(find.byType(ColorPicker));
    expect(picker.mode, ColorPickerMode.gradient);
    expect(picker.allowModeSwitch, isTrue);
    expect(picker.showGradientAngle, isTrue);
  });

  testWidgets('forwards color and angle callbacks to the picker', (
    tester,
  ) async {
    Color? color;
    double? angle;
    await pumpSheet(
      tester,
      onColorChanged: (value) => color = value,
      onAngleChanged: (value) => angle = value,
    );

    final picker = tester.widget<ColorPicker>(find.byType(ColorPicker));
    picker.onColorChanged?.call(const Color(0xFF112233));
    picker.onAngleChanged?.call(45);

    expect(color, const Color(0xFF112233));
    expect(angle, 45);
  });
}
