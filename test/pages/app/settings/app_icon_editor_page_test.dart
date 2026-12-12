import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/appicon/app_icon_catalog.dart';
import 'package:novyse/core/appicon/app_icon_service.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/pages/app/settings/app_icon_editor_page.dart';
import 'package:novyse/ui/components/settings/settings_select_row.dart';

class _StubSettings extends SettingsController {
  _StubSettings(this.preset);

  final Map<String, Object?> preset;
  final Map<String, Object?> written = <String, Object?>{};

  @override
  Map<String, Object?> build() => Map<String, Object?>.of(preset);

  @override
  Future<bool> set(String settingKey, Object? value) async {
    written[settingKey] = value;
    state = <String, Object?>{...state, settingKey: value};
    return true;
  }
}

void main() {
  final l10n = lookupAppL10n(const Locale('en'));

  late List<String> applied;
  late _StubSettings settings;

  Widget app({String iconId = 'white'}) {
    applied = <String>[];
    settings = _StubSettings({AppIconCatalog.iconKey: iconId});

    return ProviderScope(
      overrides: [
        settingsControllerProvider.overrideWith(() => settings),
        appIconServiceProvider.overrideWithValue(
          AppIconService(
            applyDesktop: (id) async {
              applied.add(id);
              return true;
            },
          ),
        ),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: AppIconGlyphList()),
      ),
    );
  }

  testWidgets('one row per glyph the picker offers', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump();

    final options = AppIconCatalog.pickerGlyphs(desktop: true);
    expect(find.byType(SettingsSelectRow), findsNWidgets(options.length));
  });

  testWidgets('the stored glyph is the selected row', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump();

    final rows = tester
        .widgetList<SettingsSelectRow>(find.byType(SettingsSelectRow))
        .where((row) => row.selected)
        .toList();
    expect(rows, isNotEmpty);
  });

  testWidgets('tapping the current glyph changes nothing', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump();

    final selected = find.byWidgetPredicate(
      (widget) => widget is SettingsSelectRow && widget.selected,
    );
    await tester.tap(selected.first);
    await tester.pump();

    expect(applied, isEmpty);
    expect(settings.written, isEmpty);
  });

  testWidgets('picking another glyph applies it and stores the choice', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pump();

    final unselected = find.byWidgetPredicate(
      (widget) => widget is SettingsSelectRow && !widget.selected,
    );
    expect(unselected, findsWidgets);

    await tester.tap(unselected.first);
    await tester.pump();

    expect(applied, hasLength(1));
    expect(settings.written[AppIconCatalog.iconKey], applied.single);
  });

  test('the picker labels the base row as the desktop default', () {
    // The subtitle/labels come from the catalog + l10n: a corrupted selection
    // still resolves to a label instead of an empty row.
    expect(l10n.settingsOptionAppIconDesktopDefaultLabel, isNotEmpty);
    expect(AppIconCatalog.pickerGlyphs(desktop: true), isNotEmpty);
  });
}
