import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/ui/components/color_picker/color_picker.dart';
import 'package:novyse/ui/components/settings/settings_base_row.dart';
import 'package:novyse/ui/components/settings/settings_color_row.dart';

Widget host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(body: Center(child: SizedBox(width: 400, child: child))),
);

void main() {
  testWidgets('shows not-set text when value is null', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SettingsColorRow(
            title: 'Name color',
            notSetLabel: 'Not set',
          ),
        ),
      ),
    );

    expect(find.text('Not set'), findsOneWidget);
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('hides not-set text and shows clear when a value is set', (
    tester,
  ) async {
    var cleared = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsColorRow(
            title: 'Name color',
            value: const LinearGradient(
              colors: [Color(0xFFFF0000), Color(0xFF0000FF)],
            ),
            notSetLabel: 'Not set',
            clearTooltip: 'Remove',
            onCleared: () => cleared = true,
          ),
        ),
      ),
    );

    expect(find.text('Not set'), findsNothing);
    expect(find.byType(IconButton), findsOneWidget);

    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(cleared, isTrue);
  });

  testWidgets('is inert without onChanged', (tester) async {
    await tester.pumpWidget(
      host(const SettingsColorRow(title: 'Card', notSetLabel: 'None')),
    );

    expect(find.byType(InkWell), findsNothing);
    expect(find.text('None'), findsOneWidget);
  });

  testWidgets('is tappable with onChanged', (tester) async {
    await tester.pumpWidget(
      host(
        SettingsColorRow(
          title: 'Card',
          notSetLabel: 'None',
          onChanged: (_, _) {},
        ),
      ),
    );

    expect(find.byType(InkWell), findsOneWidget);
  });

  testWidgets('hides the clear button without onCleared', (tester) async {
    await tester.pumpWidget(
      host(
        SettingsColorRow(
          title: 'Banner',
          notSetLabel: 'None',
          value: const LinearGradient(
            colors: [Color(0xFF00FF00), Color(0xFF00FF00)],
          ),
          onChanged: (_, _) {},
        ),
      ),
    );

    expect(find.byType(SettingsClearButton), findsNothing);
    expect(find.byType(Container), findsWidgets);
  });

  testWidgets('paints the swatch with the gradient and the app radius', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        SettingsColorRow(
          title: 'Name color',
          notSetLabel: 'Not set',
          value: const LinearGradient(
            colors: [Color(0xFFFF0000), Color(0xFF0000FF)],
          ),
          onChanged: (_, _) {},
        ),
      ),
    );

    final swatch = tester
        .widgetList<Container>(find.byType(Container))
        .firstWhere((c) => c.decoration is BoxDecoration);
    final decoration = swatch.decoration! as BoxDecoration;

    expect(decoration.gradient, isNotNull);
    expect(decoration.border, isNotNull);
    expect(decoration.borderRadius, BorderRadius.circular(AppRadius.xsm));
  });

  testWidgets('opens the color picker sheet when tapped', (tester) async {
    await tester.pumpWidget(
      host(
        SettingsColorRow(
          title: 'Card',
          notSetLabel: 'None',
          onChanged: (_, _) {},
        ),
      ),
    );

    await tester.tap(find.text('Card'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(ColorPicker), findsOneWidget);

    Navigator.of(tester.element(find.byType(ColorPicker))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(ColorPicker), findsNothing);
  });
}
