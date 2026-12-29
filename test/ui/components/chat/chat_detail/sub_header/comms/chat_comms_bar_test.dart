import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/chat_detail/sub_header/comms/chat_comms_bar.dart';

class _Comms extends CommsNotifier {
  _Comms(this.seed);

  final CommsState seed;

  @override
  CommsState build() => seed;
}

class _StubUsers extends UserNotifier {
  @override
  UserStoreState build() => const UserStoreState();
}

void main() {
  final l10n = lookupAppL10n(const Locale('en'));

  Widget app(CommsState state) => ProviderScope(
    overrides: [
      commsProvider.overrideWith(() => _Comms(state)),
      userStoreProvider.overrideWith(_StubUsers.new),
      // The bar resolves the chat name from the store: no chat means it falls
      // back to the room's uuid, which is what these assertions expect.
      chatProvider('chat-1').overrideWithValue(null),
    ],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: ChatCommsBar()),
    ),
  );

  testWidgets('is invisible while the room is not connected', (tester) async {
    await tester.pumpWidget(app(const CommsState()));

    expect(find.byType(ChatCommsBar), findsOneWidget);
    expect(find.text('chat-1'), findsNothing);
  });

  testWidgets('shows the room and the participant count while connected', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        const CommsState(
          connected: true,
          currentChatUUID: 'chat-1',
          currentSub: 0,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('chat-1'), findsOneWidget);
    expect(find.text(l10n.notifCommsParticipants(1)), findsOneWidget);
  });

  testWidgets('a sub room shows the participant count too', (tester) async {
    await tester.pumpWidget(
      app(
        const CommsState(
          connected: true,
          currentChatUUID: 'chat-1',
          currentSub: 3,
        ),
      ),
    );
    await tester.pump();

    expect(find.text(l10n.notifCommsParticipants(1)), findsOneWidget);
  });
}
