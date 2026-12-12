import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keyboard_controller/keyboard_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/bottom_bar/chat_ime_panel.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_recents_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences _prefs;

Future<ChatImePanelState> _pump(
  WidgetTester tester, {
  required FocusNode focusNode,
  List<bool>? reports,
}) async {
  final key = GlobalKey<ChatImePanelState>();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(_prefs)],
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

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'chat.ime_keyboard_height': 280.0,
    });
    _prefs = await SharedPreferences.getInstance();
  });

  testWidgets('toggling twice swaps the sheet for the keyboard', (
    tester,
  ) async {
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    final reports = <bool>[];
    final state = await _pump(
      tester,
      focusNode: focusNode,
      reports: reports,
    );

    await tester.tap(find.text('open emoji'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(state.isEmojiOpen, isTrue);

    await tester.tap(find.text('close emoji'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(state.isEmojiOpen, isFalse);
    expect(reports, [true, false]);
    expect(find.text('open emoji'), findsOneWidget);
  });

  testWidgets('hiding the accessory panel reports the closed state once', (
    tester,
  ) async {
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    final reports = <bool>[];
    final state = await _pump(tester, focusNode: focusNode, reports: reports);

    await tester.tap(find.text('open emoji'));
    await tester.pump(const Duration(milliseconds: 300));
    await state.hideAccessoryPanel();
    await tester.pump(const Duration(milliseconds: 300));

    expect(state.isEmojiOpen, isFalse);
    expect(reports, [true, false]);
  });

  testWidgets('hiding a closed panel stays silent', (tester) async {
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    final reports = <bool>[];
    final state = await _pump(tester, focusNode: focusNode, reports: reports);

    await state.hideAccessoryPanel(animated: false);
    await tester.pump();

    expect(state.isEmojiOpen, isFalse);
    expect(reports, isEmpty);
  });

  testWidgets('going back to the keyboard can skip the focus request', (
    tester,
  ) async {
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    final state = await _pump(tester, focusNode: focusNode);

    await tester.tap(find.text('open emoji'));
    await tester.pump(const Duration(milliseconds: 300));
    focusNode.unfocus();

    state.goToKeyboard(requestFocus: false);
    await tester.pump(const Duration(milliseconds: 300));

    expect(state.isEmojiOpen, isFalse);
    expect(focusNode.hasFocus, isFalse);
  });
}
