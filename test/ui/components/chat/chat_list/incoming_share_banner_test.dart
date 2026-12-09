import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/share/incoming_share_store.dart';
import 'package:novyse/ui/components/chat/chat_list/incoming_share_banner.dart';

final en = AppLocalizationsEn();

Future<ProviderContainer> pumpBanner(
  WidgetTester tester, {
  String text = '',
  List<IncomingShareFile> files = const [],
}) async {
  final container = ProviderContainer();
  addTearDown(container.dispose);

  if (text.isNotEmpty || files.isNotEmpty) {
    container
        .read(incomingShareProvider.notifier)
        .setPending(text: text, files: files);
  }

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: Scaffold(body: IncomingShareBanner()),
      ),
    ),
  );
  await tester.pump();
  return container;
}

IncomingShareFile file(String name) => IncomingShareFile(
  name: name,
  path: '/tmp/$name',
  size: 1024,
  mimeType: 'image/png',
);

void main() {
  testWidgets('collapses without a pending share', (tester) async {
    await pumpBanner(tester);

    expect(find.text(en.incomingShareTitle), findsNothing);
    expect(find.byType(SizedBox), findsWidgets);
  });

  testWidgets('previews the first line of the shared text', (tester) async {
    await pumpBanner(tester, text: 'Hello there\nsecond line');

    expect(find.text(en.incomingShareTitle), findsOneWidget);
    expect(find.text('Hello there'), findsOneWidget);
    expect(find.text('second line'), findsNothing);
    expect(find.text(en.incomingShareHint), findsOneWidget);
  });

  testWidgets('counts the shared files when there is no text', (tester) async {
    await pumpBanner(tester, files: [file('a.png'), file('b.png')]);

    expect(find.text(en.incomingShareFiles(2)), findsOneWidget);
  });

  testWidgets('shows both the preview and the file count', (tester) async {
    await pumpBanner(tester, text: 'look at this', files: [file('a.png')]);

    expect(
      find.text('look at this • ${en.incomingShareFiles(1)}'),
      findsOneWidget,
    );
  });

  testWidgets('discarding the share clears the banner', (tester) async {
    final container = await pumpBanner(tester, text: 'Hello');

    await tester.tap(find.byTooltip(en.incomingShareDiscard));
    await tester.pump();

    expect(container.read(incomingShareProvider).isEmpty, isTrue);
    expect(find.text(en.incomingShareTitle), findsNothing);
  });
}
