import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_editor_live/markdown_editor_live.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/ui/components/chat/bottom_bar/context_menu.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/middle_bar_bottom_bar.dart';
import 'package:novyse/ui/components/chat/bottom_bar/recording/voice_recorder_controller.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';

final en = AppLocalizationsEn();

typedef BarCalls = ({int send, int pause, int draft, int emoji});

class Harness {
  Harness(this.controller);

  final MarkdownEditingController controller;
  final calls = <String, int>{'send': 0, 'pause': 0, 'draft': 0, 'emoji': 0};

  BarCalls get snapshot => (
    send: calls['send']!,
    pause: calls['pause']!,
    draft: calls['draft']!,
    emoji: calls['emoji']!,
  );
}

Future<Harness> pumpBar(
  WidgetTester tester, {
  bool isRecording = false,
  VoiceRecorderState recorderState = const VoiceRecorderState(),
  double width = 520,
}) async {
  final controller = MarkdownEditingController();
  addTearDown(controller.dispose);
  final harness = Harness(controller);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: MiddleBarBottomBar(
                chatUUID: 'chat-1',
                textController: controller,
                isRecording: isRecording,
                recorderState: recorderState,
                onSendMessage: () =>
                    harness.calls['send'] = (harness.calls['send'] ?? 0) + 1,
                onTogglePause: () =>
                    harness.calls['pause'] = (harness.calls['pause'] ?? 0) + 1,
                onStopAndDraft: () =>
                    harness.calls['draft'] = (harness.calls['draft'] ?? 0) + 1,
                onToggleEmoji: () =>
                    harness.calls['emoji'] = (harness.calls['emoji'] ?? 0) + 1,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return harness;
}

Future<void> _loadSegoeUi() async {
  final regular = File(r'C:\Windows\Fonts\segoeui.ttf');
  if (!regular.existsSync()) {
    return;
  }
  final loader = FontLoader('Segoe UI');
  loader.addFont(
    Future<ByteData>.value(ByteData.sublistView(regular.readAsBytesSync())),
  );
  await loader.load();
}

({int count, double boxDy, double dy}) _inkOffset({
  required ByteData bytes,
  required ui.Image image,
  required Color color,
  required double pillCenterY,
  required Offset origin,
  required int left,
  required int right,
  required int top,
  required int bottom,
  required double dpr,
}) {
  final cr = (color.r * 255).round();
  final cg = (color.g * 255).round();
  final cb = (color.b * 255).round();
  var minY = image.height;
  var maxY = -1;
  var count = 0;
  var weightedY = 0.0;
  for (var y = top; y < bottom; y++) {
    for (var x = left; x < right; x++) {
      final i = (y * image.width + x) * 4;
      final dist =
          (bytes.getUint8(i) - cr).abs() +
          (bytes.getUint8(i + 1) - cg).abs() +
          (bytes.getUint8(i + 2) - cb).abs();
      if (bytes.getUint8(i + 3) < 200 || dist > 80) continue;
      count++;
      weightedY += y + 0.5;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
  }
  final centerPx = (pillCenterY - origin.dy) * dpr;
  return (
    count: count,
    boxDy: count == 0
        ? double.nan
        : ((((minY + maxY + 1) / 2) - centerPx) / dpr),
    dy: count == 0 ? double.nan : ((weightedY / count) - centerPx) / dpr,
  );
}

void main() {
  testWidgets('pasting text uses the clipboard through the context menu', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          return {'text': 'pasted'};
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final harness = await pumpBar(tester);
    await tester.enterText(find.byType(TextField), 'hello');
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    expect(clipboard?.text, 'pasted');
    await tester.longPress(find.byType(TextField));
    await tester.pumpAndSettle();

    harness.controller.selection = const TextSelection(
      baseOffset: -1,
      extentOffset: -1,
    );
    final menu = tester.widget<ChatContextMenu>(find.byType(ChatContextMenu));
    await tester.runAsync(() async {
      menu.onPaste!();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();

    expect(harness.controller.text, 'hellopasted');
  });

  testWidgets('renders the composer with its hint and emoji button', (
    tester,
  ) async {
    final harness = await pumpBar(tester);

    expect(find.byType(TextField), findsOneWidget);
    expect(find.text(en.typeMessageHint), findsOneWidget);
    expect(find.byTooltip(en.emojiTooltip), findsOneWidget);

    await tester.tap(find.byTooltip(en.emojiTooltip));
    expect(harness.snapshot.emoji, 1);
  });

  testWidgets('composer hint is vertically centered in the pill', (
    tester,
  ) async {
    await pumpBar(tester);

    final pill = tester.getRect(find.byType(FloatingPill));
    final field = tester.getRect(find.byType(TextField));
    final hint = tester.getRect(find.text(en.typeMessageHint));
    final emoji = tester.getRect(find.byTooltip(en.emojiTooltip));

    expect(pill.height, closeTo(FloatingConsts.barOuterSize, 0.5));
    expect(field.center.dy, closeTo(pill.center.dy, 0.5));
    expect(hint.center.dy, closeTo(pill.center.dy, 0.5));
    expect(hint.center.dy, closeTo(emoji.center.dy, 0.5));

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();
    final typedField = tester.getRect(find.byType(TextField));
    expect(typedField.center.dy, closeTo(pill.center.dy, 0.5));
  });

  testWidgets('composer hint stays centered on Windows with the app theme', (
    tester,
  ) async {
    if (!Platform.isWindows ||
        !File(r'C:\Windows\Fonts\segoeui.ttf').existsSync()) {
      return;
    }
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.runAsync(_loadSegoeUi);

    final controller = MarkdownEditingController();
    addTearDown(controller.dispose);
    final boundaryKey = GlobalKey();
    final theme = AppTheme.build(
      brightness: Brightness.dark,
      palette: AppPalette.novyse,
      surface: SurfaceTreatment.standard,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: theme.copyWith(
            textTheme: theme.textTheme.apply(fontFamily: 'Segoe UI'),
          ),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('it'),
          home: Scaffold(
            body: Center(
              child: RepaintBoundary(
                key: boundaryKey,
                child: SizedBox(
                  width: 520,
                  child: MiddleBarBottomBar(
                    chatUUID: 'chat-1',
                    textController: controller,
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
      ),
    );
    await tester.pump();

    final pill = tester.getRect(find.byType(FloatingPill));
    final hintFinder = find.text('Scrivi un messaggio...');
    final hint = tester.getRect(hintFinder);
    final emoji = tester.getRect(find.byTooltip('Emoji'));
    final hintColor = tester.widget<Text>(hintFinder).style!.color!;
    final origin = tester.getTopLeft(find.byKey(boundaryKey));
    const dpr = 4.0;

    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    late ui.Image image;
    late ByteData bytes;
    await tester.runAsync(() async {
      image = await boundary.toImage(pixelRatio: dpr);
      bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    });

    final hintInk = _inkOffset(
      bytes: bytes,
      image: image,
      color: hintColor,
      pillCenterY: pill.center.dy,
      origin: origin,
      left: ((hint.left - origin.dx) * dpr).round(),
      right: ((hint.left - origin.dx) * dpr).round() + (220 * dpr).round(),
      top: ((pill.top - origin.dy) * dpr).round(),
      bottom: ((pill.bottom - origin.dy) * dpr).round(),
      dpr: dpr,
    );
    final emojiInk = _inkOffset(
      bytes: bytes,
      image: image,
      color: hintColor,
      pillCenterY: pill.center.dy,
      origin: origin,
      left: ((emoji.left - origin.dx) * dpr).round(),
      right: ((emoji.right - origin.dx) * dpr).round(),
      top: ((emoji.top - origin.dy) * dpr).round(),
      bottom: ((emoji.bottom - origin.dy) * dpr).round(),
      dpr: dpr,
    );

    expect(hintInk.count, greaterThan(20));
    expect(hintInk.boxDy.abs(), lessThan(0.75));
    expect(hintInk.dy, closeTo(emojiInk.dy, 0.75));

    await tester.enterText(find.byType(TextField), 'Messaggio pigro');
    await tester.pump();
    late ui.Image typedImage;
    late ByteData typedBytes;
    await tester.runAsync(() async {
      typedImage = await boundary.toImage(pixelRatio: dpr);
      typedBytes = (await typedImage.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
    });
    final typedInk = _inkOffset(
      bytes: typedBytes,
      image: typedImage,
      color: theme.colorScheme.onSurface,
      pillCenterY: pill.center.dy,
      origin: origin,
      left: ((hint.left - origin.dx) * dpr).round(),
      right: ((hint.left - origin.dx) * dpr).round() + (220 * dpr).round(),
      top: ((pill.top - origin.dy) * dpr).round(),
      bottom: ((pill.bottom - origin.dy) * dpr).round(),
      dpr: dpr,
    );
    expect(typedInk.count, greaterThan(20));
    expect(typedInk.dy.abs(), lessThan(0.75));
  });

  testWidgets('composer grows and keeps manual line breaks', (tester) async {
    final harness = await pumpBar(tester);
    final singleLineHeight = tester.getSize(find.byType(FloatingPill)).height;

    await tester.enterText(find.byType(TextField), 'prima riga\nseconda riga');
    await tester.pump();

    expect(harness.controller.text, 'prima riga\nseconda riga');
    expect(
      tester.getSize(find.byType(FloatingPill)).height,
      greaterThan(singleLineHeight + 8),
    );
  });

  testWidgets('typing mirrors the text into the chat draft', (tester) async {
    await pumpBar(tester);

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(TextField)),
    );
    expect(container.read(chatDraftProvider('chat-1')).newMessageText, 'hello');
  });

  testWidgets('the newline action keeps the draft instead of sending', (
    tester,
  ) async {
    final harness = await pumpBar(tester);

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.testTextInput.receiveAction(TextInputAction.newline);
    await tester.pump();

    expect(harness.snapshot.send, 0);
    expect(harness.controller.text, 'hello');
  });

  testWidgets('the recording bar shows a long duration with milliseconds', (
    tester,
  ) async {
    await pumpBar(
      tester,
      isRecording: true,
      recorderState: const VoiceRecorderState(
        isRecording: true,
        duration: Duration(minutes: 1, seconds: 5, milliseconds: 42),
      ),
    );

    expect(find.text('1:05.042'), findsOneWidget);
    expect(find.byTooltip(en.pauseTooltip), findsOneWidget);
    expect(find.byTooltip(en.addToDraftTooltip), findsOneWidget);
  });

  testWidgets('a narrow recording bar drops the milliseconds', (tester) async {
    await pumpBar(
      tester,
      isRecording: true,
      width: 200,
      recorderState: const VoiceRecorderState(
        isRecording: true,
        duration: Duration(minutes: 2, seconds: 9),
      ),
    );

    expect(find.text('2:09'), findsOneWidget);
    expect(find.text('2:09.000'), findsNothing);
  });

  testWidgets('a paused recorder offers to resume', (tester) async {
    final harness = await pumpBar(
      tester,
      isRecording: true,
      recorderState: const VoiceRecorderState(
        isRecording: true,
        isPaused: true,
        duration: Duration(seconds: 3),
        waveform: [0.1, 0.4, 0.2],
      ),
    );

    expect(find.byTooltip(en.resumeTooltip), findsOneWidget);

    await tester.tap(find.byTooltip(en.resumeTooltip));
    await tester.tap(find.byTooltip(en.addToDraftTooltip));

    expect(harness.snapshot.pause, 1);
    expect(harness.snapshot.draft, 1);
  });
}
