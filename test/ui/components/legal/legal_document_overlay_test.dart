import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/legal/legal_document_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      'legal_content_privacy': '# Privacy\n\nHello from the cache',
    });
  });

  testWidgets('shows the document in the platform overlay', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showLegalDocument(
                  context,
                  document: LegalDocument.privacy,
                  title: 'Privacy policy',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();

    expect(find.byType(LegalDocumentBody), findsOneWidget);
    expect(find.text('Privacy policy'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('Hello from the cache'), findsOneWidget);
  });
}
