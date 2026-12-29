import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/queue/queue_manager.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/sounds/sound_player.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/message_send_handler.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

MessageModel _message({String content = 'hello'}) => MessageModel(
  id: 9,
  chatUUID: 'chat-1',
  subID: 0,
  userUUID: 'me',
  content: content,
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  late AppDatabase db;
  late QueueManager queueManager;
  late ProviderContainer container;
  late MessageSendHandler handler;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();

    queueManager = QueueManager.instance;
    await queueManager.initialize(listenToConnectivity: false);
    queueManager.setConnected(false);
    SoundPlayer.instance.setMuted(true);
  });

  tearDown(() async {
    SoundPlayer.instance.setMuted(false);
    queueManager.dispose();
    await db.clear();
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [queueManagerProvider.overrideWithValue(queueManager)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                handler = MessageSendHandler(
                  ref: ref,
                  context: context,
                  chatUUID: 'chat-1',
                );
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold)),
    );
  }

  void write(String text) {
    container.read(chatTextControllerProvider('chat-1')).value =
        TextEditingValue(text: text);
  }

  testWidgets('a text message is queued and the draft cleared', (tester) async {
    await pump(tester);
    write('hello there');

    await tester.runAsync(handler.handleSendMessage);

    expect(queueManager.getProcessor('chat-1'), isNotNull);
    expect(container.read(chatDraftProvider('chat-1')).files, isEmpty);
    expect(container.read(chatTextControllerProvider('chat-1')).text, isEmpty);
  });

  testWidgets('files and replies travel with the queued message', (
    tester,
  ) async {
    await pump(tester);
    write('with attachment');
    final draft = container.read(chatDraftProvider('chat-1').notifier);
    draft.setFiles([
      {'name': 'a.txt', 'size': 3},
    ]);
    draft.setReplyingTo([
      ChatReplyItem(message: _message(), rangeStart: 1, rangeEnd: 2),
    ]);
    await tester.pump();

    await tester.runAsync(handler.handleSendMessage);

    expect(queueManager.getProcessor('chat-1'), isNotNull);
    expect(container.read(chatDraftProvider('chat-1')).files, isEmpty);
    expect(container.read(chatDraftProvider('chat-1')).replyingTo, isEmpty);
  });

  testWidgets('an unchanged edit just leaves edit mode', (tester) async {
    await pump(tester);
    final draft = container.read(chatDraftProvider('chat-1').notifier);
    draft.setEditingMessage(_message(content: 'hello'));
    write('hello');
    await tester.pump();

    await tester.runAsync(handler.handleEditMessage);

    expect(container.read(chatDraftProvider('chat-1')).editingMessage, isNull);
    expect(container.read(chatTextControllerProvider('chat-1')).text, isEmpty);
    expect(queueManager.getProcessor('chat-1'), isNull);
  });

  testWidgets('an edit queues a job and leaves edit mode', (tester) async {
    await pump(tester);
    final draft = container.read(chatDraftProvider('chat-1').notifier);
    draft.setEditingMessage(_message(content: 'hello'));
    write('hello again');
    await tester.pump();

    await tester.runAsync(handler.handleEditMessage);

    expect(container.read(chatDraftProvider('chat-1')).editingMessage, isNull);
    expect(queueManager.getProcessor('chat-1'), isNotNull);
  });

  testWidgets('an edit with a new file queues a job', (tester) async {
    await pump(tester);
    final draft = container.read(chatDraftProvider('chat-1').notifier);
    draft.setEditingMessage(_message(content: 'hello'));
    draft.setFiles([
      {'name': 'new.txt', 'size': 1, 'mimeType': 'text/plain'},
    ]);
    write('hello');
    await tester.pump();

    await tester.runAsync(handler.handleEditMessage);

    expect(queueManager.getProcessor('chat-1'), isNotNull);
  });
}
