import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/ui/components/chat/chat_overview/overview_content.dart';
import 'package:novyse/ui/components/chat/chat_overview/overview_rows.dart';
import 'package:novyse/ui/components/chat/chat_overview/overview_tab.dart';

final en = AppLocalizationsEn();

MessageModel message({
  int id = 1,
  String? content,
  List<Map<String, dynamic>> files = const [],
}) => MessageModel(
  id: id,
  chatUUID: 'chat-1',
  userUUID: 'alice',
  content: content,
  files: files,
  createdAt: DateTime(2026, 1, 1),
);

Future<void> pumpTab(
  WidgetTester tester,
  OverviewTab tab,
  List<MessageModel> messages,
) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: OverviewTabContent(
          tab: tab,
          messages: messages,
          chatUUID: 'chat-1',
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('the links tab is empty without a link', (tester) async {
    await pumpTab(tester, OverviewTab.links, [message(content: 'hello')]);

    expect(find.text(en.overviewNoLinks), findsOneWidget);
    expect(find.byType(OverviewLinkRow), findsNothing);
  });

  testWidgets('the links tab lists one row per unique url', (tester) async {
    await pumpTab(tester, OverviewTab.links, [
      message(content: 'see https://example.com/a'),
      message(id: 2, content: 'again https://example.com/a'),
      message(id: 3, content: 'and https://other.test/b'),
    ]);

    expect(find.byType(OverviewLinkRow), findsNWidgets(2));
  });

  testWidgets('the gifs tab is empty without gifs', (tester) async {
    await pumpTab(tester, OverviewTab.gifs, [message(content: 'plain')]);

    expect(find.text(en.overviewNoGifs), findsOneWidget);
  });

  testWidgets('the media tab ignores documents', (tester) async {
    await pumpTab(tester, OverviewTab.media, [
      message(
        files: [
          {'uuid': 'f1', 'name': 'doc.pdf', 'mimeType': 'application/pdf'},
        ],
      ),
    ]);

    expect(find.text(en.overviewNoMedia), findsOneWidget);
    expect(find.byType(OverviewFileRow), findsNothing);
  });

  testWidgets('the media tab lists images', (tester) async {
    await pumpTab(tester, OverviewTab.media, [
      message(
        files: [
          {'uuid': 'f1', 'name': 'photo.png', 'mimeType': 'image/png'},
        ],
      ),
    ]);

    expect(find.byType(OverviewFileRow), findsOneWidget);
    expect(find.text('photo.png'), findsOneWidget);
  });

  testWidgets('the music tab keeps audio only', (tester) async {
    await pumpTab(tester, OverviewTab.music, [
      message(
        files: [
          {'uuid': 'f1', 'name': 'song.mp3', 'mimeType': 'audio/mpeg'},
          {'uuid': 'f2', 'name': 'photo.png', 'mimeType': 'image/png'},
        ],
      ),
    ]);

    expect(find.byType(OverviewFileRow), findsOneWidget);
    expect(find.text('song.mp3'), findsOneWidget);
  });

  testWidgets('the voice tab keeps voice messages', (tester) async {
    await pumpTab(tester, OverviewTab.voice, [
      message(
        files: [
          {
            'uuid': 'f1',
            'name': 'novyse_vocal_1.m4a',
            'mimeType': 'audio/aac',
            'type': 'VOICE',
          },
        ],
      ),
    ]);

    expect(find.byType(OverviewFileRow), findsOneWidget);
  });

  testWidgets('the files tab lists every attachment', (tester) async {
    await pumpTab(tester, OverviewTab.files, [
      message(
        files: [
          {'uuid': 'f1', 'name': 'doc.pdf', 'mimeType': 'application/pdf'},
          {'uuid': 'f2', 'name': 'photo.png', 'mimeType': 'image/png'},
        ],
      ),
    ]);

    expect(find.byType(OverviewFileRow), findsNWidgets(2));
  });

  testWidgets('every media kind has its own empty state', (tester) async {
    await pumpTab(tester, OverviewTab.music, const []);
    expect(find.text(en.overviewNoMusic), findsOneWidget);

    await pumpTab(tester, OverviewTab.voice, const []);
    expect(find.text(en.overviewNoVoice), findsOneWidget);

    await pumpTab(tester, OverviewTab.files, const []);
    expect(find.text(en.overviewNoFiles), findsOneWidget);
  });
}
