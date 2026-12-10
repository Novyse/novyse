import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/chat_overview/overview_actions.dart';

const Widget _host = ProviderScope(
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: Locale('en'),
    home: Scaffold(
      body: SizedBox(
        width: 400,
        child: OverviewActionsCard(chatUUID: 'chat-1', subID: 0),
      ),
    ),
  ),
);

Widget host() => _host;

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets('renders the three rows', (tester) async {
    await tester.pumpWidget(host());

    expect(find.text(l10n.overviewSettings), findsOneWidget);
    expect(find.text(l10n.favoriteMessages), findsOneWidget);
    expect(find.text(l10n.overviewLeave), findsOneWidget);
  });

  testWidgets('settings is a work-in-progress placeholder', (tester) async {
    await tester.pumpWidget(host());

    await tester.tap(find.text(l10n.overviewSettings));
    await tester.pump();

    expect(find.text(l10n.overviewWip), findsOneWidget);
  });

  testWidgets('leave asks for confirmation and then reports the wip', (
    tester,
  ) async {
    await tester.pumpWidget(host());

    await tester.tap(find.text(l10n.overviewLeave));
    await tester.pumpAndSettle();

    expect(find.text(l10n.overviewLeaveConfirmTitle), findsOneWidget);
    expect(find.text(l10n.overviewLeaveConfirmMessage), findsOneWidget);

    await tester.tap(find.text(l10n.overviewLeave).last);
    await tester.pumpAndSettle();

    expect(find.text(l10n.overviewLeaveConfirmTitle), findsNothing);
    expect(find.text(l10n.overviewWip), findsOneWidget);
  });

  testWidgets('cancelling leave closes the dialog without a snackbar', (
    tester,
  ) async {
    await tester.pumpWidget(host());

    await tester.tap(find.text(l10n.overviewLeave));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.cancel));
    await tester.pumpAndSettle();

    expect(find.text(l10n.overviewLeaveConfirmTitle), findsNothing);
    expect(find.text(l10n.overviewWip), findsNothing);
  });
}
