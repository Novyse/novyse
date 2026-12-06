import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/updater/self_update_capability.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/pages/update_required/update_required_page.dart';

/// Store-specific fallbacks and the install-source chrome. The updater backend
/// does not exist under `flutter test`, so the self-update attempt itself is
/// left to `update_required_desktop_test.dart`.
Widget _app({String? minVersion}) => MaterialApp(
  localizationsDelegates: localizationsDelegates,
  supportedLocales: supportedLocales,
  locale: const Locale('en'),
  home: UpdateRequiredPage(minVersion: minVersion),
);

void main() {
  final l10n = lookupAppL10n(const Locale('en'));

  setUp(() {
    debugOverridePlatform = AppPlatform.desktop;
    debugOverrideInstallSource = AppInstallSource.direct;
  });

  tearDown(() {
    debugOverridePlatform = null;
    debugOverrideInstallSource = null;
    debugOverrideCanSelfUpdate = null;
  });

  testWidgets('a flathub install points at the flathub store', (tester) async {
    debugOverrideCanSelfUpdate = false;
    debugOverrideInstallSource = AppInstallSource.flathub;

    await tester.pumpWidget(_app(minVersion: '1.2.3'));
    await tester.pumpAndSettle();

    expect(find.text(l10n.updateRequiredTitle), findsOneWidget);
    expect(find.textContaining('Flathub'), findsWidgets);
  });

  testWidgets('a snap install points at the snap store', (tester) async {
    debugOverrideCanSelfUpdate = false;
    debugOverrideInstallSource = AppInstallSource.snapStore;

    await tester.pumpWidget(_app(minVersion: '1.2.3'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Snap'), findsWidgets);
  });

  testWidgets('the direct install offers the website fallback', (
    tester,
  ) async {
    debugOverrideCanSelfUpdate = false;

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    // No minimum version: the required-version chip is not rendered.
    expect(find.textContaining('1.2.3'), findsNothing);
    expect(find.text(l10n.updaterOpenWebsite), findsOneWidget);
  });

  testWidgets('the fallback button can be tapped without a platform', (
    tester,
  ) async {
    debugOverrideCanSelfUpdate = false;

    await tester.pumpWidget(_app(minVersion: '1.2.3'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(l10n.updaterOpenWebsite));
    await tester.pumpAndSettle();

    // url_launcher has no platform under `flutter test`: the page stays put.
    expect(find.text(l10n.updateRequiredTitle), findsOneWidget);
  });

  testWidgets('the minimum version is rendered when provided', (tester) async {
    debugOverrideCanSelfUpdate = false;

    await tester.pumpWidget(_app(minVersion: '4.5.6'));
    await tester.pumpAndSettle();

    expect(find.text(l10n.requiredVersion('4.5.6')), findsOneWidget);
  });
}
