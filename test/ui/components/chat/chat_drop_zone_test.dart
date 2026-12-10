import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/chat_drop_zone.dart';

Widget host(Widget child) => ProviderScope(
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: Scaffold(
      body: ChatDropZone(chatUUID: 'chat-1', child: child),
    ),
  ),
);

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets('renders the wrapped child with no overlay', (tester) async {
    await tester.pumpWidget(host(const Text('conversation')));

    expect(find.text('conversation'), findsOneWidget);
    expect(find.text(l10n.dropFilesHint), findsNothing);
  });

  testWidgets('mounts and unmounts cleanly', (tester) async {
    await tester.pumpWidget(host(const Text('conversation')));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps the child inside a stack so the overlay can cover it', (
    tester,
  ) async {
    await tester.pumpWidget(host(const Text('conversation')));

    expect(
      find.descendant(
        of: find.byType(ChatDropZone),
        matching: find.byType(Stack),
      ),
      findsOneWidget,
    );
  });
}
