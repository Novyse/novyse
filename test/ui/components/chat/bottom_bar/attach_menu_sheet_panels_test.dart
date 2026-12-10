import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/bottom_bar/attach_menu/attach_menu_sheet.dart';

Future<AppLocalizations> _pump(WidgetTester tester) async {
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
  return AppLocalizations.of(
    tester.element(find.byType(AttachMenuSheetContent)),
  )!;
}

void main() {
  testWidgets('the media panel opens the picker without a sheet route', (
    tester,
  ) async {
    final l10n = await _pump(tester);

    await tester.tap(find.text(l10n.select));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(AttachMenuSheetContent), findsOneWidget);
  });

  testWidgets('the file panel opens the picker and stays mounted', (
    tester,
  ) async {
    final l10n = await _pump(tester);

    await tester.tap(find.text(l10n.attachMenuFile).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.select));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(AttachMenuSheetContent), findsOneWidget);
  });

  testWidgets('showAttachMenuSheet opens the overlay', (tester) async {
    late BuildContext host;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            host = context;
            return const Scaffold(body: SizedBox());
          },
        ),
      ),
    );

    unawaited(showAttachMenuSheet(host, 'chat-1'));
    await tester.pumpAndSettle();

    expect(find.byType(AttachMenuSheetContent), findsOneWidget);
  });
}
