import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/bottom_bar/context_menu.dart';

final l10n = lookupAppL10n(const Locale('en'));

TextEditingController _controller(String text) =>
    TextEditingController(text: text);

Widget _app(TextEditingController controller) => MaterialApp(
  localizationsDelegates: localizationsDelegates,
  supportedLocales: supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(body: TextField(controller: controller)),
);

OverlayEntry? _menuEntry;

/// Mounts the composer and opens the context menu attached to its real
/// [EditableTextState], so the toolbar resolves its anchors exactly like it
/// does in the app.
Future<EditableTextState> _openMenu(
  WidgetTester tester,
  TextEditingController controller, {
  VoidCallback? onPaste,
}) async {
  // The toolbar lays its buttons in one row: a narrow surface clips the
  // items that do not fit, so the menu is opened on a wide viewport.
  tester.view.physicalSize = const Size(2400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(_app(controller));
  await tester.tap(find.byType(TextField));
  await tester.pumpAndSettle();

  final state = tester.state<EditableTextState>(find.byType(EditableText));
  final entry = OverlayEntry(
    builder: (_) => ChatContextMenu(
      editableTextState: state,
      controller: controller,
      onPaste: onPaste,
    ),
  );
  Overlay.of(tester.element(find.byType(TextField))).insert(entry);
  _menuEntry = entry;
  addTearDown(() {
    entry.remove();
    _menuEntry = null;
  });
  await tester.pumpAndSettle();
  return state;
}

Future<void> _select(
  WidgetTester tester,
  TextEditingController controller,
  int start,
  int end,
) async {
  controller.selection = TextSelection(baseOffset: start, extentOffset: end);
  // The toolbar reads the selection when it builds: the entry is rebuilt
  // explicitly because nothing else listens to the controller here.
  _menuEntry?.markNeedsBuild();
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  testWidgets('wraps the selected text in bold', (tester) async {
    final controller = _controller('hello world');
    await _openMenu(tester, controller);
    await _select(tester, controller, 0, 5);

    await tester.tap(find.text(l10n.formatBold));
    await tester.pumpAndSettle();

    expect(controller.text, '**hello** world');
    expect(controller.selection.baseOffset, 0);
    expect(controller.selection.extentOffset, '**hello**'.length);
  });

  testWidgets('applies every inline formatting', (tester) async {
    for (final case_ in [
      (l10n.formatItalic, '*', '*'),
      (l10n.formatMonospace, '`', '`'),
      (l10n.formatStrikethrough, '~~', '~~'),
      (l10n.formatUnderline, '<u>', '</u>'),
      (l10n.formatSpoiler, '||', '||'),
    ]) {
      final controller = _controller('hello');
      await _openMenu(tester, controller);
      await _select(tester, controller, 0, 5);

      await tester.tap(find.text(case_.$1));
      await tester.pumpAndSettle();

      expect(controller.text, '${case_.$2}hello${case_.$3}');

      // Drop the menu before the next iteration mounts a new composer.
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('clears every formatting marker', (tester) async {
    final controller = _controller('**hello** ~~there~~');
    await _openMenu(tester, controller);
    await _select(tester, controller, 0, controller.text.length);

    await tester.tap(find.text(l10n.formatRegular));
    await tester.pumpAndSettle();

    expect(controller.text, 'hello there');
  });

  testWidgets('clear formatting keeps unordered markers out of the text', (
    tester,
  ) async {
    final controller = _controller('`a` ||b|| <u>c</u> [d](https://x.y)');
    await _openMenu(tester, controller);
    await _select(tester, controller, 0, controller.text.length);

    await tester.tap(find.text(l10n.formatRegular));
    await tester.pumpAndSettle();

    expect(controller.text, 'a b c d');
  });

  testWidgets('opens the link dialog and wraps the selection', (tester) async {
    final controller = _controller('hello');
    await _openMenu(tester, controller);
    await _select(tester, controller, 0, 5);

    await tester.tap(find.text(l10n.formatLink));
    await tester.pumpAndSettle();

    expect(find.text('URL'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'https://a.b');
    await tester.tap(find.text(l10n.apply));
    await tester.pumpAndSettle();

    expect(controller.text, '[hello](https://a.b)');
  });

  testWidgets('link dialog cancel leaves the text untouched', (tester) async {
    final controller = _controller('hello');
    await _openMenu(tester, controller);
    await _select(tester, controller, 0, 5);

    await tester.tap(find.text(l10n.formatLink));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.cancel));
    await tester.pumpAndSettle();

    expect(controller.text, 'hello');
  });

  testWidgets('link dialog with an empty url leaves the text untouched', (
    tester,
  ) async {
    final controller = _controller('hello');
    await _openMenu(tester, controller);
    await _select(tester, controller, 0, 5);

    await tester.tap(find.text(l10n.formatLink));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.apply));
    await tester.pumpAndSettle();

    expect(controller.text, 'hello');
  });

  testWidgets('desktop formats from a submenu', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final controller = _controller('hello');
    await _openMenu(tester, controller);
    await _select(tester, controller, 0, 5);

    expect(find.text(l10n.formatBold), findsNothing);

    await tester.tap(find.text('${l10n.formatting} ▸'));
    await tester.pumpAndSettle();

    expect(find.text(l10n.formatBold), findsOneWidget);

    await tester.tap(find.text('◂ ${l10n.back}'));
    await tester.pumpAndSettle();

    expect(find.text(l10n.formatBold), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('mobile shows the formatting buttons directly', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final controller = _controller('hello');
    await _openMenu(tester, controller);
    await _select(tester, controller, 0, 5);

    expect(find.text(l10n.formatBold), findsOneWidget);
    expect(find.text('${l10n.formatting} ▸'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('hides formatting without a selection', (tester) async {
    final controller = _controller('hello');
    await _openMenu(tester, controller);
    await _select(tester, controller, 2, 2);

    expect(find.text(l10n.formatBold), findsNothing);
    expect(find.text('${l10n.formatting} ▸'), findsNothing);
  });

  testWidgets('submitting the link dialog wraps the selection', (
    tester,
  ) async {
    final controller = _controller('hello');
    await _openMenu(tester, controller);
    await _select(tester, controller, 0, 5);

    await tester.tap(find.text(l10n.formatLink));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, ' https://a.b ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(controller.text, '[hello](https://a.b)');
  });

  testWidgets('the paste button invokes the onPaste callback', (tester) async {
    var pasted = 0;
    final controller = _controller('hello');
    await _openMenu(tester, controller, onPaste: () => pasted++);
    await _select(tester, controller, 0, 5);

    final pasteLabel = MaterialLocalizations.of(
      tester.element(find.byType(TextField)),
    ).pasteButtonLabel;
    final paste = find.text(pasteLabel);
    expect(paste, findsWidgets);
    await tester.tap(paste.first);
    await tester.pumpAndSettle();

    expect(pasted, 1);
  });

  testWidgets('copies through the default toolbar actions', (tester) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final controller = _controller('hello');
    await _openMenu(tester, controller);
    await _select(tester, controller, 0, 5);

    final copyLabel = MaterialLocalizations.of(
      tester.element(find.byType(TextField)),
    ).copyButtonLabel;
    await tester.tap(find.text(copyLabel));
    await tester.pumpAndSettle();

    final setData = calls.where((c) => c.method == 'Clipboard.setData');
    expect(setData, isNotEmpty);
    expect(
      (setData.last.arguments as Map<Object?, Object?>)['text'],
      'hello',
    );
  });
}
