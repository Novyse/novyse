import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/chat_list_app_menu.dart';

final en = AppLocalizationsEn();

Future<void> pumpMenu(WidgetTester tester, VoidCallback onNewChat) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 44,
            height: 44,
            child: ChatListAppMenu(onNewChat: onNewChat),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('renders a single overflow button', (tester) async {
    await pumpMenu(tester, () {});

    expect(find.byType(IconButton), findsOneWidget);
    expect(find.byTooltip(en.more), findsOneWidget);
  });

  testWidgets('opens the menu above the button', (tester) async {
    await pumpMenu(tester, () {});

    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();

    expect(find.text(en.newChat), findsOneWidget);
  });

  testWidgets('the new chat row closes the menu and runs the action', (
    tester,
  ) async {
    var taps = 0;
    await pumpMenu(tester, () => taps++);

    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.newChat));
    await tester.pumpAndSettle();

    expect(taps, 1);
    expect(find.text(en.newChat), findsNothing);
  });

  testWidgets('tapping outside closes the menu without running the action', (
    tester,
  ) async {
    var taps = 0;
    await pumpMenu(tester, () => taps++);

    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    expect(taps, 0);
    expect(find.text(en.newChat), findsNothing);
  });
}
