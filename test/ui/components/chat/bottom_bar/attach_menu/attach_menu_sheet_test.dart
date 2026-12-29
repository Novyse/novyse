import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/bottom_bar/attach_menu/attach_menu_item.dart';
import 'package:novyse/ui/components/chat/bottom_bar/attach_menu/attach_menu_sheet.dart';
import 'package:novyse/ui/components/switch/segmented_switch.dart';

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    const ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: AttachMenuSheetContent(chatUUID: 'chat-1'),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('lists every attach action', (tester) async {
    expect(AttachMenuSheetContent.menuItems, [
      AttachMenuAction.media,
      AttachMenuAction.camera,
      AttachMenuAction.file,
      AttachMenuAction.recording,
      AttachMenuAction.location,
      AttachMenuAction.todo,
      AttachMenuAction.poll,
    ]);
  });

  testWidgets('builds the side rail on desktop', (tester) async {
    await _pump(tester);

    expect(find.byType(SegmentedSwitch<AttachMenuAction>), findsOneWidget);
    expect(
      find.text(
        AppLocalizations.of(
          tester.element(find.byType(AttachMenuSheetContent)),
        )!.attachMenuMedia,
      ),
      findsWidgets,
    );
  });

  testWidgets('switches to the file panel', (tester) async {
    await _pump(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(AttachMenuSheetContent)),
    )!;

    await tester.tap(find.text(l10n.attachMenuFile).first);
    await tester.pumpAndSettle();

    expect(find.byType(SegmentedSwitch<AttachMenuAction>), findsOneWidget);
  });

  testWidgets('tapping the media card swallows the picker error', (
    tester,
  ) async {
    await _pump(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(AttachMenuSheetContent)),
    )!;

    await tester.tap(find.text(l10n.attachMenuMedia).last);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
