import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat_draft_store.dart';
import 'package:novyse/ui/components/chat/bottom_bar/actions/draft_file_chip.dart';
import 'package:novyse/ui/components/chat/bottom_bar/actions/files_bar.dart';

Map<String, dynamic> _file(String name, {int size = 1024}) => {
  'name': name,
  'path': '/tmp/$name',
  'uri': '/tmp/$name',
  'size': size,
  'mimeType': 'text/plain',
};

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  List<Map<String, dynamic>> files = const [],
}) async {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  if (files.isNotEmpty) {
    container.read(chatDraftProvider('chat-1').notifier).setFiles(files);
  }

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: FilesBar(chatUUID: 'chat-1'),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return container;
}

void main() {
  testWidgets('stays hidden without files', (tester) async {
    await _pump(tester);

    expect(find.byType(DraftFileChip), findsNothing);
    expect(find.byKey(const Key('clear_all_files')), findsNothing);
  });

  testWidgets('lists one chip per draft file', (tester) async {
    await _pump(tester, files: [_file('a.txt'), _file('b.png')]);

    expect(find.byType(DraftFileChip), findsNWidgets(2));
    expect(find.text('a.txt'), findsOneWidget);
    expect(find.text('b.png'), findsOneWidget);
  });

  testWidgets('clear all drops every file', (tester) async {
    final container = await _pump(
      tester,
      files: [_file('a.txt'), _file('b.txt')],
    );

    await tester.tap(find.byKey(const Key('clear_all_files')));
    await tester.pump();

    expect(container.read(chatDraftProvider('chat-1')).files, isEmpty);
    expect(find.byType(DraftFileChip), findsNothing);
  });

  testWidgets('remove drops only the tapped file', (tester) async {
    final container = await _pump(
      tester,
      files: [_file('a.txt'), _file('b.txt')],
    );

    await tester.tap(find.byKey(const Key('remove_file_0')));
    await tester.pump();

    final remaining = container.read(chatDraftProvider('chat-1')).files;
    expect(remaining, hasLength(1));
    expect((remaining.single as Map)['name'], 'b.txt');
    expect(find.byType(DraftFileChip), findsOneWidget);
  });
}
