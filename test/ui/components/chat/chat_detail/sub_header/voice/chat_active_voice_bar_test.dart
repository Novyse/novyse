import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/chat_audio_service.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/chat_detail/sub_header/voice/chat_active_voice_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/sub_header/voice/voice_bar_play_button.dart';
import 'package:novyse/ui/components/slider/app_progress_slider.dart';

Future<void> _pump(
  WidgetTester tester, {
  String? currentChatUUID = 'chat-1',
  int? currentSub = 0,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ChatActiveVoiceBar(
            currentChatUUID: currentChatUUID,
            currentSub: currentSub,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setUp(() => ChatAudioService.instance.resetForTesting());
  tearDown(() => ChatAudioService.instance.resetForTesting());

  testWidgets('hides itself without an active item', (tester) async {
    await _pump(tester);

    expect(find.byType(VoiceBarPlayButton), findsNothing);
    expect(find.byType(Material), findsWidgets);
  });

  testWidgets('hides itself when the uri is not playable', (tester) async {
    ChatAudioService.instance.setActiveItemForTesting('a1', uri: 'not-a-uri');

    await _pump(tester);

    expect(find.byType(VoiceBarPlayButton), findsNothing);
  });

  testWidgets('renders the controls for a playable item', (tester) async {
    ChatAudioService.instance.setActiveItemForTesting(
      'a1',
      uri: 'https://cdn.example/a.m4a',
      isPlaying: true,
      position: const Duration(seconds: 12),
      duration: const Duration(seconds: 60),
      senderUUID: null,
    );

    await _pump(tester);

    expect(find.byType(VoiceBarPlayButton), findsOneWidget);
    expect(find.byType(AppProgressSlider), findsOneWidget);
  });

  testWidgets('shows the source chat when it is a different one', (
    tester,
  ) async {
    ChatAudioService.instance.setActiveItemForTesting(
      'a1',
      uri: 'https://cdn.example/a.m4a',
      chatUUID: 'other-chat',
      subID: 2,
    );

    await _pump(tester);

    expect(find.textContaining('other-chat'), findsOneWidget);
  });

  testWidgets('hides the provenance inside the same chat', (tester) async {
    ChatAudioService.instance.setActiveItemForTesting(
      'a1',
      uri: 'https://cdn.example/a.m4a',
      chatUUID: 'chat-1',
      subID: 0,
    );

    await _pump(tester);

    expect(find.textContaining('chat-1'), findsNothing);
  });
}
