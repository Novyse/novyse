import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_editor_live/markdown_editor_live.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/middle_bar_bottom_bar.dart';
import 'package:novyse/ui/components/chat/bottom_bar/recording/voice_recorder_controller.dart';

final en = AppLocalizationsEn();

Future<MarkdownEditingController> _pumpBar(
  WidgetTester tester, {
  FocusNode? focusNode,
}) async {
  final controller = MarkdownEditingController();
  addTearDown(controller.dispose);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 520,
              child: MiddleBarBottomBar(
                chatUUID: 'chat-1',
                textController: controller,
                focusNode: focusNode,
                isRecording: false,
                recorderState: const VoiceRecorderState(),
                onSendMessage: () {},
                onTogglePause: () {},
                onStopAndDraft: () {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return controller;
}

Future<void> _mockClipboard(WidgetTester tester, String? text) async {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.getData') {
      return text == null ? null : <String, dynamic>{'text': text};
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
}

void main() {
  testWidgets('a new focus node is rebound and the old one released', (
    tester,
  ) async {
    final first = FocusNode();
    final second = FocusNode();
    addTearDown(first.dispose);
    addTearDown(second.dispose);

    await _pumpBar(tester, focusNode: first);
    expect(first.onKeyEvent, isNotNull);

    await _pumpBar(tester, focusNode: second);
    expect(first.onKeyEvent, isNull);
    expect(second.onKeyEvent, isNotNull);
  });

  testWidgets('paste replaces the selected text and updates the draft', (
    tester,
  ) async {
    await _mockClipboard(tester, 'PASTED');
    final controller = await _pumpBar(tester);
    controller.value = const TextEditingValue(
      text: 'hello',
      selection: TextSelection(baseOffset: 1, extentOffset: 3),
    );
    await tester.pump();

    final element = tester.element(find.byType(TextField));
    await tester.runAsync(() async {
      final pending = Actions.maybeInvoke(
        element,
        const PasteTextIntent(SelectionChangedCause.keyboard),
      );
      if (pending is Future) await pending;
    });
    await tester.pump();

    expect(controller.text, 'hPASTEDlo');
    final container = ProviderScope.containerOf(element);
    expect(
      container.read(chatDraftProvider('chat-1')).newMessageText,
      'hPASTEDlo',
    );
  });

  testWidgets('paste appends when the selection is not valid', (
    tester,
  ) async {
    await _mockClipboard(tester, 'PASTED');
    final controller = await _pumpBar(tester);
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();
    controller.value = const TextEditingValue(
      text: 'hello',
      selection: TextSelection.collapsed(offset: -1),
    );

    final element = tester.element(find.byType(TextField));
    await tester.runAsync(() async {
      final pending = Actions.maybeInvoke(
        element,
        const PasteTextIntent(SelectionChangedCause.keyboard),
      );
      if (pending is Future) await pending;
    });
    await tester.pump();

    expect(controller.text, 'helloPASTED');
  });

  testWidgets('an empty clipboard leaves the text unchanged', (tester) async {
    await _mockClipboard(tester, null);
    final controller = await _pumpBar(tester);
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();

    final element = tester.element(find.byType(TextField));
    final handled = await tester.runAsync(() async {
      final pending = Actions.maybeInvoke(
        element,
        const PasteTextIntent(SelectionChangedCause.keyboard),
      );
      return pending is Future ? await pending : pending;
    });
    await tester.pump();

    expect(handled, isFalse);
    expect(controller.text, 'hello');
  });

  testWidgets('rebuilding with the same focus node updates the layout', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await _pumpBar(tester, focusNode: node);
    await _pumpBar(tester, focusNode: node);

    expect(node.onKeyEvent, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('min-height render box supports intrinsics and dry layout', (
    tester,
  ) async {
    await _pumpBar(tester);

    RenderObject? findBox(Element element) {
      if (element.widget.runtimeType.toString() == '_MinHeightCenterBox') {
        return element.renderObject;
      }
      RenderObject? found;
      element.visitChildren((child) {
        found ??= findBox(child);
      });
      return found;
    }

    final box = findBox(
      tester.element(find.byType(MiddleBarBottomBar)),
    )! as dynamic;
    box.minHeight = 40.0;
    box.minHeight = 40.0;
    box.minHeight = 80.0;

    expect(box.computeMinIntrinsicHeight(200.0), isA<double>());
    expect(box.computeMaxIntrinsicHeight(200.0), isA<double>());
    expect(
      box.computeDryLayout(const BoxConstraints(maxWidth: 200)) as Size,
      isA<Size>(),
    );
  });

  testWidgets('content insertion configuration is wired', (tester) async {
    await _pumpBar(tester);

    final field = tester.widget<TextField>(find.byType(TextField));
    final config = field.contentInsertionConfiguration;
    expect(config, isNotNull);
    config!.onContentInserted(
      const KeyboardInsertedContent(mimeType: 'image/png', uri: ''),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
  });

  testWidgets('the Windows text nudge still renders the composer', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final controller = await _pumpBar(tester);
    await tester.enterText(find.byType(TextField), 'ciao');
    await tester.pump();

    expect(controller.text, 'ciao');
    expect(find.byTooltip(en.emojiTooltip), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
