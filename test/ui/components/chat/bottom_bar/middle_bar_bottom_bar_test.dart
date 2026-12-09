import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_editor_live/markdown_editor_live.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/app_localizations_en.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat_draft_store.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/middle_bar_bottom_bar.dart';
import 'package:novyse/ui/components/chat/bottom_bar/recording/voice_recorder_controller.dart';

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

void main() {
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

  testWidgets('typing mirrors the text into the chat draft', (tester) async {
    await pumpBar(tester);

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(TextField)),
    );
    expect(container.read(chatDraftProvider('chat-1')).newMessageText, 'hello');
  });

  testWidgets('submitting the field sends the message', (tester) async {
    final harness = await pumpBar(tester);

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(harness.snapshot.send, 1);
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
