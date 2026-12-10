import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/chat_audio_service.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/chat_detail/sub_header/sub_header_aux_bars.dart';
import 'package:novyse/ui/components/chat/chat_detail/sub_header/voice/chat_active_voice_bar.dart';

Future<void> _pump(WidgetTester tester, {bool framed = false}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SubHeaderAuxBars(framed: framed)),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setUp(() => ChatAudioService.instance.resetForTesting());
  tearDown(() => ChatAudioService.instance.resetForTesting());

  testWidgets('is empty without voice and comms', (tester) async {
    await _pump(tester);

    expect(find.byType(ChatActiveVoiceBar), findsNothing);
  });

  testWidgets('is empty when framed and inactive', (tester) async {
    await _pump(tester, framed: true);

    expect(find.byType(ChatActiveVoiceBar), findsNothing);
  });

  testWidgets('shows the voice bar while audio is active', (tester) async {
    ChatAudioService.instance.setActiveItemForTesting(
      'a1',
      uri: 'https://cdn.example/a.m4a',
      chatUUID: 'chat-1',
    );

    await _pump(tester);

    expect(find.byType(ChatActiveVoiceBar), findsOneWidget);
  });

  testWidgets('frames the column when asked', (tester) async {
    ChatAudioService.instance.setActiveItemForTesting(
      'a1',
      uri: 'https://cdn.example/a.m4a',
      chatUUID: 'chat-1',
    );

    await _pump(tester, framed: true);

    final bars = find.byType(ChatActiveVoiceBar);
    expect(bars, findsOneWidget);
    expect(
      find.ancestor(of: bars, matching: find.byType(Padding)).first,
      findsOneWidget,
    );
  });
}
