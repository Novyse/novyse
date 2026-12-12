import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/config/global.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/profile/profile_qr_code_modal.dart';

void main() {

  Widget app() => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showProfileQrCodeModal(
            context,
            username: 'alice',
            seedKey: 'seed',
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );

  testWidgets('shows the handle, the link and the QR painter', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('@alice'), findsOneWidget);
    expect(find.text('@ALICE'), findsOneWidget);
    expect(find.text('$appUrl/profile/alice'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('the link is selectable text inside a tappable row', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(
      find.ancestor(
        of: find.text('$appUrl/profile/alice'),
        matching: find.byType(InkWell),
      ),
      findsOneWidget,
    );
  });
}
