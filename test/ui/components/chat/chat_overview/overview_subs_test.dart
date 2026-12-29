import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/ui/components/chat/chat_overview/overview_subs.dart';

final l10n = lookupAppL10n(const Locale('en'));

ChatModel _chat(List<Map<String, dynamic>> subs) => ChatModel(
  uuid: 'chat-1',
  name: 'General',
  subs: subs,
);

Future<void> _pump(
  WidgetTester tester,
  Widget child,
) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders nothing without sub channels', (tester) async {
    await _pump(
      tester,
      OverviewSubSection(chat: _chat(const []), effectiveSub: 0, onSelect: (_) {}),
    );

    expect(find.text(l10n.overviewSubChannels), findsNothing);
  });

  testWidgets('lists every sub channel, marking the active one', (
    tester,
  ) async {
    await _pump(
      tester,
      OverviewSubSection(
        chat: _chat([
          {'id': 0, 'name': 'general', 'type': 'text'},
          {'id': 3, 'name': 'random', 'type': 'voice'},
          {'id': 5, 'name': '', 'type': ''},
        ]),
        effectiveSub: 3,
        onSelect: (_) {},
      ),
    );

    expect(find.text(l10n.overviewSubChannels), findsOneWidget);
    expect(find.text('general'), findsOneWidget);
    expect(find.text('random'), findsOneWidget);
    // Fallback name for an unnamed sub.
    expect(find.text('Sub 5'), findsOneWidget);
    // The active row gets the check mark, the others the chevron.
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsNWidgets(2));
    expect(find.byType(Divider), findsNWidgets(2));
  });

  testWidgets('reports the tapped sub id', (tester) async {
    int? selected;
    await _pump(
      tester,
      OverviewSubSection(
        chat: _chat([
          {'id': 2, 'name': 'notes'},
        ]),
        effectiveSub: 2,
        onSelect: (id) => selected = id,
      ),
    );

    await tester.tap(find.text('notes'));
    await tester.pumpAndSettle();

    expect(selected, 2);
  });

  testWidgets('sub rows render name, type and avatar initial', (tester) async {
    var tapped = false;
    await _pump(
      tester,
      OverviewSubRow(
        sub: const {'id': 1, 'name': 'design', 'type': 'text'},
        isActive: false,
        onTap: () => tapped = true,
      ),
    );

    expect(find.text('design'), findsOneWidget);
    expect(find.text('TEXT'), findsOneWidget);
    // Avatar shows the first letter, upper-cased.
    expect(find.text('D'), findsOneWidget);

    await tester.tap(find.byType(InkWell));
    await tester.pumpAndSettle();
    expect(tapped, isTrue);
  });

  testWidgets('sub rows survive missing names and types', (tester) async {
    await _pump(
      tester,
      OverviewSubRow(
        sub: const {'id': 9},
        isActive: true,
        onTap: () {},
      ),
    );

    expect(find.text('Sub 9'), findsOneWidget);
    expect(find.text('S'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
  });
}
