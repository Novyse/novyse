import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_actions.dart';
import 'package:novyse/pages/app/settings/app_license_page.dart';
import 'package:novyse/pages/app/settings/legal_document_page.dart';
import 'package:novyse/pages/app/settings/oss_licenses_page.dart';

/// Every catalogue action either pushes a page or reports that it is unknown.
/// The page routes complete only when they are popped, so the assertions look
/// at the pushed route instead of awaiting the returned future.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
  });

  tearDown(() => container.dispose());

  Future<WidgetRef> mount(WidgetTester tester) async {
    late WidgetRef captured;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Consumer(
            builder: (context, ref, _) {
              captured = ref;
              return const Scaffold(body: SizedBox.shrink());
            },
          ),
        ),
      ),
    );
    await tester.pump();
    return captured;
  }

  BuildContext contextOf(WidgetTester tester) =>
      tester.element(find.byType(Scaffold));

  Future<bool> openAndClose(
    WidgetTester tester,
    String actionId,
    Type page,
  ) async {
    final ref = await mount(tester);
    final pending = runSettingsAction(ref, contextOf(tester), actionId);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(page), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    return pending;
  }

  testWidgets('the licences action opens the licences page', (tester) async {
    expect(await openAndClose(tester, 'openLicenses', OssLicensesPage), isTrue);
  });

  testWidgets('the app licence action opens the app licence page', (
    tester,
  ) async {
    expect(
      await openAndClose(tester, 'openAppLicense', AppLicensePage),
      isTrue,
    );
  });

  testWidgets('the privacy action opens the privacy document', (tester) async {
    expect(
      await openAndClose(tester, 'openPrivacyPolicy', LegalDocumentPage),
      isTrue,
    );
  });

  testWidgets('the terms action opens the terms document', (tester) async {
    expect(
      await openAndClose(tester, 'openTermsOfService', LegalDocumentPage),
      isTrue,
    );
  });

  testWidgets('an unknown action is reported as unhandled', (tester) async {
    final ref = await mount(tester);

    final handled = await runSettingsAction(
      ref,
      contextOf(tester),
      'notARealAction',
    );

    expect(handled, isFalse);
  });
}
