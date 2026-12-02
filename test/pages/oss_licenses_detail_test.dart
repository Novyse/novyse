import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/oss_licenses.dart';
import 'package:novyse/pages/app/settings/oss_licenses_page.dart';
import 'package:novyse/ui/components/settings/settings_navigation_row.dart';

final l10n = lookupAppL10n(const Locale('it'));

Widget _wrap(Widget child) => ProviderScope(
  child: MaterialApp(
    localizationsDelegates: localizationsDelegates,
    supportedLocales: supportedLocales,
    locale: const Locale('it'),
    home: child,
  ),
);

Package _package({
  String name = 'custom_pkg',
  String description = 'A custom package',
  List<String> authors = const ['Ada', 'Grace'],
  String? homepage,
  String? repository,
  String? version = '1.2.3',
  String? license = 'MIT License',
}) => Package(
  name: name,
  description: description,
  authors: authors,
  isMarkdown: false,
  isSdk: false,
  dependencies: const [],
  devDependencies: const [],
  homepage: homepage,
  repository: repository,
  version: version,
  license: license,
);

void main() {
  testWidgets('the list opens the detail page of a package', (tester) async {
    await tester.pumpWidget(_wrap(const OssLicensesPage()));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsItemOpenSourceTitle), findsOneWidget);

    final row = find.text('dio').first;
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(find.byType(PackageLicenseDetailPage), findsOneWidget);
    expect(find.text(l10n.settingsItemAppLicenseTitle), findsOneWidget);
  });

  testWidgets('search filters and can be closed', (tester) async {
    await tester.pumpWidget(_wrap(const OssLicensesPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(l10n.searchChats));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'zzzz-not-a-package');
    await tester.pumpAndSettle();

    expect(find.text(l10n.searchNoResults), findsOneWidget);

    await tester.tap(find.byTooltip(l10n.cancel));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(find.text('dio').first, findsOneWidget);
  });

  testWidgets('search matches the description too', (tester) async {
    await tester.pumpWidget(_wrap(const OssLicensesPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(l10n.searchChats));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'dart');
    await tester.pumpAndSettle();

    expect(find.byType(SettingsNavigationRow), findsWidgets);
  });

  testWidgets('the detail page shows description, authors and links', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        PackageLicenseDetailPage(
          package: _package(
            homepage: 'https://example.test/home',
            repository: 'https://example.test/repo',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('custom_pkg'), findsOneWidget);
    expect(find.text('v1.2.3'), findsOneWidget);
    expect(find.text('A custom package'), findsOneWidget);
    expect(find.text('Ada, Grace'), findsOneWidget);
    expect(find.text('Homepage'), findsOneWidget);
    expect(find.text('Repository'), findsOneWidget);
    expect(find.text('MIT License'), findsOneWidget);
  });

  testWidgets('the detail page falls back when the license is missing', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        PackageLicenseDetailPage(
          package: _package(
            description: '   ',
            authors: const [],
            license: null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No license text provided.'), findsOneWidget);
    expect(find.text('Homepage'), findsNothing);
    expect(find.text('Repository'), findsNothing);
  });

  testWidgets('the repository link is hidden when it matches the homepage', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        PackageLicenseDetailPage(
          package: _package(
            homepage: 'https://example.test',
            repository: 'https://example.test',
            version: null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Homepage'), findsOneWidget);
    expect(find.text('Repository'), findsNothing);
    expect(find.text('v1.2.3'), findsNothing);
  });
}
