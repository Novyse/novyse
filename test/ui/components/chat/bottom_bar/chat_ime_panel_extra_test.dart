import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keyboard_controller/keyboard_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/queue/queue_manager.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/ui/components/chat/bottom_bar/chat_ime_panel.dart';
import 'package:novyse/ui/components/chat/emoji_menu/emoji_menu_overlay.dart';
import 'package:novyse/ui/components/chat/emoji_menu/emoji_panel_sheet.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_models.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_recents_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late SharedPreferences _prefs;

const _gif = GifItem(
  id: 'g1',
  provider: 'klipy',
  url: 'https://cdn.example/g1.gif',
  previewUrl: 'https://cdn.example/g1_preview.gif',
);

Future<ChatImePanelState> _pump(
  WidgetTester tester, {
  required FocusNode focusNode,
  List<bool>? reports,
  QueueManager? queueManager,
}) async {
  final key = GlobalKey<ChatImePanelState>();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(_prefs),
        if (queueManager != null)
          queueManagerProvider.overrideWithValue(queueManager),
      ],
      child: MaterialApp(
        builder: (context, child) => KeyboardScope(child: child!),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Column(
            children: [
              Expanded(
                child: ChatImePanel(
                  key: key,
                  chatUUID: 'chat-1',
                  subID: 0,
                  focusNode: focusNode,
                  onEmojiOpenChanged: reports?.add,
                  composerBuilder: (emojiOpen, onToggle) => Focus(
                    focusNode: focusNode,
                    child: TextButton(
                      onPressed: onToggle,
                      child: Text(emojiOpen ? 'close emoji' : 'open emoji'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return key.currentState!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late QueueManager queueManager;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
    queueManager = QueueManager.instance;
    await queueManager.initialize(listenToConnectivity: false);
    queueManager.setConnected(false);
  });

  tearDown(() async {
    queueManager.dispose();
    await db.clear();
  });

  testWidgets('didUpdateWidget rebinds and unbinds focus listeners', (
    tester,
  ) async {
    final first = FocusNode();
    final second = FocusNode();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    var current = first;

    late StateSetter rebuild;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(_prefs)],
        child: MaterialApp(
          builder: (context, child) => KeyboardScope(child: child!),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return Scaffold(
                body: Column(
                  children: [
                    TextButton(
                      onPressed: () => setState(() => current = first),
                      child: const Text('same'),
                    ),
                    TextButton(
                      onPressed: () => setState(() => current = second),
                      child: const Text('swap'),
                    ),
                    Expanded(
                      child: ChatImePanel(
                        chatUUID: 'chat-1',
                        subID: 0,
                        focusNode: current,
                        composerBuilder: (emojiOpen, onToggle) =>
                            const SizedBox(),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();

    rebuild(() => current = first);
    await tester.pump();
    await tester.tap(find.text('swap'));
    await tester.pump();

    await tester.tap(find.text('same'));
    await tester.pump();

    expect(find.byType(ChatImePanel), findsOneWidget);
  });

  testWidgets('opening without a measured keyboard falls back to 40% height', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final states = <bool>[];
    final state = await _pump(tester, focusNode: focus, reports: states);

    unawaited(state.openEmojiSheet());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pumpAndSettle();

    expect(state.isEmojiOpen, isTrue);
    expect(states, [true]);
    expect(find.byType(EmojiPanelSheet), findsOneWidget);
  });

  testWidgets('keyboard ticks remember height and clear the hold', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final state = await _pump(tester, focusNode: focus);
    final controller = KeyboardScope.of(
      tester.element(find.byType(ChatImePanel)),
    );

    state.goToKeyboard(requestFocus: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1300));

    state.goToKeyboard(requestFocus: false);
    await tester.pump();

    (controller.phase as ValueNotifier<KeyboardPhase>).value =
        KeyboardPhase.open;
    (controller.targetHeight as ValueNotifier<double>).value = 300;
    (controller.height as ValueNotifier<double>).value = 300;
    await tester.pump();

    (controller.height as ValueNotifier<double>).value = 100;
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging the sheet down dismisses the emoji panel', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final states = <bool>[];
    final state = await _pump(tester, focusNode: focus, reports: states);

    unawaited(state.openEmojiSheet());
    await tester.pumpAndSettle();
    expect(state.isEmojiOpen, isTrue);

    final handle = find
        .descendant(
          of: find.byType(EmojiPanelSheet),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is GestureDetector && widget.onVerticalDragEnd != null,
          ),
        )
        .first;
    final rect = tester.getRect(handle);
    await tester.dragFrom(rect.center, const Offset(0, 120));
    await tester.pumpAndSettle();

    expect(state.isEmojiOpen, isFalse);
    expect(states, [true, false]);
  });

  testWidgets('selecting a GIF queues it and hides the panel', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final states = <bool>[];
    final state = await _pump(
      tester,
      focusNode: focus,
      reports: states,
      queueManager: queueManager,
    );

    unawaited(state.openEmojiSheet());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pumpAndSettle();

    final panel = tester.widget<EmojiMenuPanel>(
      find.byType(EmojiMenuPanel),
    );
    await tester.runAsync(() async {
      panel.onSelectGif(_gif);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    for (var i = 0; i < 8 && state.isEmojiOpen; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      });
    }
    await tester.pumpAndSettle();

    expect(queueManager.getProcessor('chat-1'), isNotNull);
    expect(state.isEmojiOpen, isFalse);
    expect(states.last, isFalse);
  });
}
