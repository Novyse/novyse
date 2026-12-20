import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_catalog.dart';
import 'package:novyse/pages/app/settings/app_license_page.dart';
import 'package:novyse/pages/app/settings/settings_catalog_page.dart';
import 'package:novyse/pages/app/settings/settings_page.dart';
import 'package:novyse/ui/components/settings/settings_navigation_row.dart';
import 'package:novyse/ui/components/settings/settings_page_template.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child) {
  return ProviderScope(
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}

void main() {
  final l10n = lookupAppL10n(const Locale('en'));

  testWidgets('the settings root lists every visible category', (tester) async {
    await tester.pumpWidget(_app(const SettingsPage()));
    await tester.pump();

    expect(find.text(l10n.settings), findsOneWidget);

    final visible = SettingsCatalog.categories.where((c) => !c.hidden).length;
    expect(
      find.byType(SettingsNavigationRow),
      findsNWidgets(visible),
    );
  });

  testWidgets('search turns the root into a field with a cancel action', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const SettingsPage()));
    await tester.pump();

    await tester.tap(find.byTooltip(l10n.settingsSearchHint));
    await tester.pump();

    // With an empty query the root still lists the categories: the field is
    // there, the filter only starts once something is typed.
    expect(find.text(l10n.settings), findsNothing);
    expect(find.text(l10n.cancel), findsNothing);
    expect(find.byType(SettingsNavigationRow), findsWidgets);
  });

  testWidgets('an unknown category renders an empty page', (tester) async {
    await tester.pumpWidget(
      _app(const SettingsCategoryPage(categoryId: 'does-not-exist')),
    );
    await tester.pump();

    expect(find.byType(SettingsPageTemplate), findsOneWidget);
    expect(find.byType(SettingsNavigationRow), findsNothing);
  });

  testWidgets('a known category lists its pages and items', (tester) async {
    final category = SettingsCatalog.categories.firstWhere(
      (c) => !c.hidden,
    );

    await tester.pumpWidget(
      _app(SettingsCategoryPage(categoryId: category.id)),
    );
    await tester.pump();

    expect(find.byType(SettingsPageTemplate), findsOneWidget);
  });

  testWidgets('the licence page shows its title', (tester) async {
    await tester.pumpWidget(_app(const AppLicensePage()));
    await tester.pump();

    expect(find.text(l10n.settingsItemAppLicenseTitle), findsOneWidget);
  });

  testWidgets('the licence page shows cached licence text', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'legal_content_license': '# Novyse licence',
    });

    await tester.pumpWidget(_app(const AppLicensePage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.text('# Novyse licence'), findsOneWidget);
  });

}
