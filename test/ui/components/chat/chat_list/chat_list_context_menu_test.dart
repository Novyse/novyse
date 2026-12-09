import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/chat_list/chat_list_context_menu.dart';

final en = AppLocalizationsEn();

Future<void> pumpMenu(
  WidgetTester tester, {
  required bool isPinned,
  required VoidCallback onTogglePin,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showChatListContextMenu(
                context: context,
                anchor: const Offset(40, 40),
                isPinned: isPinned,
                onTogglePin: onTogglePin,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an unpinned chat offers Pin and runs the callback', (
    tester,
  ) async {
    var toggles = 0;
    await pumpMenu(tester, isPinned: false, onTogglePin: () => toggles++);

    expect(find.text(en.pin), findsOneWidget);
    expect(find.text(en.unpin), findsNothing);

    await tester.tap(find.text(en.pin));
    await tester.pumpAndSettle();

    expect(toggles, 1);
    expect(find.text(en.pin), findsNothing);
  });

  testWidgets('a pinned chat offers Unpin', (tester) async {
    var toggles = 0;
    await pumpMenu(tester, isPinned: true, onTogglePin: () => toggles++);

    expect(find.text(en.unpin), findsOneWidget);
    expect(find.text(en.pin), findsNothing);

    await tester.tap(find.text(en.unpin));
    await tester.pumpAndSettle();

    expect(toggles, 1);
  });

  testWidgets('a missing callback still closes the menu', (tester) async {
    await pumpMenu(tester, isPinned: false, onTogglePin: () {});

    await tester.tap(find.text(en.pin));
    await tester.pumpAndSettle();

    expect(find.text(en.pin), findsNothing);
  });
}
