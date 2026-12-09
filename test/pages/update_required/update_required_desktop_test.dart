import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/updater/self_update_capability.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/pages/update_required/update_required_page.dart';
import 'package:novyse/ui/components/button/app_button.dart';

/// Complements `update_required_page_test.dart`: the desktop branch is chosen
/// with the platform override, so the updater chrome, install guidance and the
/// self-update gate all render here.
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

  testWidgets('the desktop branch shows the manual fallback', (tester) async {
    debugOverrideCanSelfUpdate = false;

    await tester.pumpWidget(_app(minVersion: '1.2.3'));
    await tester.pumpAndSettle();

    // A direct desktop install downloads from the website.
    expect(find.text(l10n.updaterOpenWebsite), findsOneWidget);
    expect(find.text(l10n.updaterUpdateNow), findsNothing);
    expect(find.text(l10n.updaterRetry), findsNothing);
    expect(find.byType(AppButton), findsOneWidget);
  });

  testWidgets('a self-updating install offers Update Now', (tester) async {
    debugOverrideCanSelfUpdate = true;

    await tester.pumpWidget(_app(minVersion: '1.2.3'));
    await tester.pumpAndSettle();

    expect(find.text(l10n.updaterUpdateNow), findsOneWidget);
    expect(find.text(l10n.updaterOpenWebsite), findsOneWidget);
  });

  testWidgets('a store-managed install names the store', (tester) async {
    debugOverrideCanSelfUpdate = false;
    debugOverrideInstallSource = AppInstallSource.snapStore;

    await tester.pumpWidget(_app(minVersion: '1.2.3'));
    await tester.pumpAndSettle();

    // The label comes from the managing store, not from the OS.
    expect(find.textContaining('Snap'), findsWidgets);
  });

  testWidgets('starting an update shows the working state', (tester) async {
    debugOverrideCanSelfUpdate = true;

    await tester.pumpWidget(_app(minVersion: '1.2.3'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text(l10n.updaterUpdateNow));
    await tester.tap(find.text(l10n.updaterUpdateNow));
    // The backend does not exist under `flutter test`, so the phase is only
    // observed while it is working: an indeterminate bar and the status line.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text(l10n.updaterChecking), findsOneWidget);
    expect(find.text(l10n.updaterUpdateNow), findsNothing);
  });

  testWidgets('the desktop page still shows the versions', (tester) async {
    debugOverrideCanSelfUpdate = false;

    await tester.pumpWidget(_app(minVersion: '4.5.6'));
    await tester.pumpAndSettle();

    expect(find.text(l10n.updateRequiredTitle), findsOneWidget);
    expect(find.text(l10n.requiredVersion('4.5.6')), findsOneWidget);
  });
}
