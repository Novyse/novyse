import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/emoji_menu/emoji/emoji_recents_store.dart';
import 'package:novyse/ui/components/chat/emoji_menu/emoji/emoji_section_list.dart';

class _Recents extends EmojiRecentsStore {
  @override
  List<String> build() => const [];
}

Future<void> _pump(WidgetTester tester, ValueChanged<String> onSelect) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [emojiRecentsProvider.overrideWith(_Recents.new)],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            height: 600,
            width: 400,
            child: EmojiSectionList(onSelect: onSelect),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('renders the search field and the emoji sections', (
    tester,
  ) async {
    await _pump(tester, (_) {});

    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(find.byType(InkWell), findsWidgets);
  });

  testWidgets('forwards a tapped emoji', (tester) async {
    final picked = <String>[];
    await _pump(tester, picked.add);

    await tester.tap(find.byType(InkWell).first);
    await tester.pump();

    expect(picked, hasLength(1));
    expect(picked.single, isNotEmpty);
  });

  testWidgets('filters on the search query', (tester) async {
    await _pump(tester, (_) {});

    await tester.enterText(find.byType(TextField), 'smile');
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.clear), findsOneWidget);
  });

  testWidgets('shows the empty state for a query without results', (
    tester,
  ) async {
    await _pump(tester, (_) {});

    await tester.enterText(find.byType(TextField), 'zzzzqqqq');
    await tester.pumpAndSettle();

    expect(find.byType(CustomScrollView), findsNothing);
  });
}
