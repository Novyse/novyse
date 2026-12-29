import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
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

  testWidgets('wheel scrolling moves the horizontal file list', (tester) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _pump(
      tester,
      files: List.generate(10, (i) => _file('doc_$i.txt')),
    );

    final listener = find
        .descendant(
          of: find.byType(FilesBar),
          matching: find.byWidgetPredicate(
            (w) => w is Listener && w.onPointerSignal != null,
          ),
        )
        .first;
    final center = tester.getCenter(listener);

    await tester.sendEventToBinding(
      PointerScrollEvent(position: center, scrollDelta: Offset.zero),
    );
    await tester.pump();
    await tester.sendEventToBinding(
      PointerScrollEvent(position: center, scrollDelta: const Offset(0, 120)),
    );
    await tester.pump();

    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(FilesBar),
        matching: find.byType(Scrollable),
      ),
    );
    expect(scrollable.position.pixels, greaterThan(0));
  });

  testWidgets('wheel scrolling is a no-op when files fit', (tester) async {
    await _pump(tester, files: [_file('only.txt')]);

    final listener = find
        .descendant(
          of: find.byType(FilesBar),
          matching: find.byWidgetPredicate(
            (w) => w is Listener && w.onPointerSignal != null,
          ),
        )
        .first;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(listener),
        scrollDelta: const Offset(0, 120),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('marks invalid draft files from the draft state', (tester) async {
    final container = await _pump(
      tester,
      files: [_file('bad.txt')],
    );
    container
        .read(chatDraftProvider('chat-1').notifier)
        .setInvalidFiles([
          {'index': 0, 'error': 'tooLarge'},
        ]);
    await tester.pump();

    final chips = tester.widgetList<DraftFileChip>(
      find.byType(DraftFileChip),
    );
    expect(chips.single.isInvalid, isTrue);
  });
}
