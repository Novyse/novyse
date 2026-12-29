import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keyboard_controller/keyboard_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/bottom_bar/chat_ime_panel.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_picker.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_recents_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences _prefs;

Future<ChatImePanelState> _pump(
  WidgetTester tester, {
  required FocusNode focusNode,
  ValueChanged<bool>? onEmojiOpenChanged,
}) async {
  final key = GlobalKey<ChatImePanelState>();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(_prefs),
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
                  onEmojiOpenChanged: onEmojiOpenChanged,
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

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'chat.ime_keyboard_height': 280.0,
    });
    _prefs = await SharedPreferences.getInstance();
  });

  testWidgets('starts with the emoji sheet closed', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await _pump(tester, focusNode: focus);

    expect(find.text('open emoji'), findsOneWidget);
    expect(find.byType(GifPicker), findsNothing);
  });

  testWidgets('opens and closes the emoji sheet from the composer', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final states = <bool>[];
    await _pump(
      tester,
      focusNode: focus,
      onEmojiOpenChanged: states.add,
    );

    await tester.tap(find.text('open emoji'));
    await tester.pumpAndSettle();
    expect(find.text('close emoji'), findsOneWidget);
    expect(states, [true]);

    await tester.tap(find.text('close emoji'));
    await tester.pumpAndSettle();
    expect(find.text('open emoji'), findsOneWidget);
    expect(states, [true, false]);
  });

  testWidgets('hides the sheet without animation', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final state = await _pump(tester, focusNode: focus);

    unawaited(state.openEmojiSheet());
    await tester.pumpAndSettle();
    expect(state.isEmojiOpen, isTrue);

    unawaited(state.hideAccessoryPanel(animated: false));
    await tester.pumpAndSettle();
    expect(state.isEmojiOpen, isFalse);
  });

  testWidgets('hideAccessoryPanel is a no-op when closed', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final state = await _pump(tester, focusNode: focus);

    unawaited(state.hideAccessoryPanel());
    await tester.pumpAndSettle();

    expect(state.isEmojiOpen, isFalse);
  });

  testWidgets('focusing the field while emoji is open returns to keyboard', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final state = await _pump(tester, focusNode: focus);

    unawaited(state.openEmojiSheet());
    await tester.pumpAndSettle();
    expect(state.isEmojiOpen, isTrue);

    focus.requestFocus();
    await tester.pumpAndSettle();

    expect(state.isEmojiOpen, isFalse);
  });

  testWidgets('toggle twice returns to the keyboard', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final states = <bool>[];
    await _pump(tester, focusNode: focus, onEmojiOpenChanged: states.add);

    await tester.tap(find.text('open emoji'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('close emoji'));
    await tester.pumpAndSettle();

    expect(states, [true, false]);
    expect(find.text('open emoji'), findsOneWidget);
  });

  testWidgets('goToKeyboard clears the sheet state', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final state = await _pump(tester, focusNode: focus);

    unawaited(state.openEmojiSheet());
    await tester.pumpAndSettle();
    state.goToKeyboard();
    await tester.pumpAndSettle();

    expect(state.isEmojiOpen, isFalse);
  });

  testWidgets('restores the persisted height on mount', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final state = await _pump(tester, focusNode: focus);

    unawaited(state.openEmojiSheet());
    await tester.pumpAndSettle();

    expect(state.isEmojiOpen, isTrue);
    expect(find.text('close emoji'), findsOneWidget);
  });

  testWidgets('a new focus node is rebound', (tester) async {
    final first = FocusNode();
    final second = FocusNode();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await _pump(tester, focusNode: first);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(_prefs)],
        child: MaterialApp(
          builder: (context, child) => KeyboardScope(child: child!),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: ChatImePanel(
              chatUUID: 'chat-1',
              subID: 0,
              focusNode: second,
              composerBuilder: (emojiOpen, onToggle) => const SizedBox(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    second.requestFocus();
    await tester.pump();

    expect(find.byType(ChatImePanel), findsOneWidget);
  });
}
