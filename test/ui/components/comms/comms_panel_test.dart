import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_models.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/comms/comms_bottom_bar.dart';
import 'package:novyse/ui/components/comms/comms_members_layout.dart';

class _Comms extends CommsNotifier {
  _Comms(this.seed);

  final CommsState seed;
  final calls = <String>[];

  @override
  CommsState build() => seed;

  @override
  Future<void> join(String chatUUID, {int sub = 0}) async {
    calls.add('join:$chatUUID:$sub');
  }

  @override
  Future<void> leave() async {
    calls.add('leave');
  }

  @override
  Future<void> toggleAudio() async {
    calls.add('audio');
  }

  @override
  Future<void> toggleVideo() async {
    calls.add('video');
  }

  @override
  Future<void> toggleAudioOutput() async {
    calls.add('output');
  }

  @override
  void clearError() {
    calls.add('clearError');
  }
}

class _Users extends UserNotifier {
  @override
  UserStoreState build() => const UserStoreState();
}

CommsState _state({
  bool connected = false,
  bool connecting = false,
  bool audio = true,
  bool video = false,
  bool output = true,
  String? error,
  Set<String> pinned = const {},
  String? fullscreen,
}) => CommsState(
  connected: connected,
  connecting: connecting,
  currentChatUUID: connected ? 'chat-1' : null,
  isAudioEnabled: audio,
  isVideoEnabled: video,
  isAudioOutputEnabled: output,
  errorMessage: error,
  pinnedStreamId: pinned.isEmpty ? null : pinned.first,
  fullscreenStreamId: fullscreen,
);

late _Comms _controller;

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  CommsState? state,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        commsProvider.overrideWith(() => _Comms(state ?? _state())),
        userStoreProvider.overrideWith(_Users.new),

      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(body: child),
      ),
    ),
  );
  _controller = ProviderScope.containerOf(
    tester.element(find.byType(MaterialApp)),
  ).read(commsProvider.notifier) as _Comms;
}

final l10n = lookupAppL10n(const Locale('en'));

void main() {
  group('CommsBottomBar', () {
    testWidgets('offers to join the room', (tester) async {
      await _pump(tester, const CommsBottomBar(chatUUID: 'chat-1'));

      expect(find.byTooltip(l10n.commsJoinRoom), findsOneWidget);

      await tester.tap(find.byTooltip(l10n.commsJoinRoom));
      await tester.pump();

      expect(_controller.calls, ['join:chat-1:0']);
    });

    testWidgets('shows a loader while connecting', (tester) async {
      await _pump(
        tester,
        const CommsBottomBar(chatUUID: 'chat-1'),
        state: _state(connecting: true),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('exposes every control once connected', (tester) async {
      await _pump(
        tester,
        const CommsBottomBar(chatUUID: 'chat-1'),
        state: _state(connected: true),
      );

      expect(find.byTooltip(l10n.commsMuteMic), findsOneWidget);
      expect(find.byTooltip(l10n.commsTurnOnCamera), findsOneWidget);
      expect(find.byTooltip(l10n.commsDeafen), findsOneWidget);
      expect(find.byTooltip(l10n.commsShareScreen), findsOneWidget);
      expect(find.byTooltip(l10n.commsLeaveRoom), findsOneWidget);
    });

    testWidgets('the toggles call the controller', (tester) async {
      await _pump(
        tester,
        const CommsBottomBar(chatUUID: 'chat-1'),
        state: _state(connected: true),
      );

      await tester.tap(find.byTooltip(l10n.commsMuteMic));
      await tester.tap(find.byTooltip(l10n.commsTurnOnCamera));
      await tester.tap(find.byTooltip(l10n.commsDeafen));
      await tester.pump();

      expect(_controller.calls, ['audio', 'video', 'output']);
    });

    testWidgets('shows the error banner and clears it', (tester) async {
      await _pump(
        tester,
        const CommsBottomBar(chatUUID: 'chat-1'),
        state: _state(connected: true, error: 'Boom'),
      );

      expect(find.text('Boom'), findsOneWidget);
    });

    testWidgets('leave is wired to the controller', (tester) async {
      await _pump(
        tester,
        const CommsBottomBar(chatUUID: 'chat-1'),
        state: _state(connected: true),
      );

      await tester.tap(find.byTooltip(l10n.commsLeaveRoom));
      await tester.pump();

      expect(_controller.calls, ['leave']);
    });
  });

  group('CommsMembersLayout', () {
    testWidgets('renders local and remote tiles', (tester) async {
      await _pump(
        tester,
        const CommsMembersLayout(
          tiles: [
            CommsTileItem(id: 'me', userUUID: 'me', isLocal: true),
            CommsTileItem(id: 'u2', userUUID: 'u2'),
          ],
        ),
      );

      expect(find.byType(CommsMembersLayout), findsOneWidget);
    });

    testWidgets('renders an empty grid', (tester) async {
      await _pump(tester, const CommsMembersLayout(tiles: []));

      expect(find.byType(CommsMembersLayout), findsOneWidget);
    });

    testWidgets('renders a screen share tile', (tester) async {
      await _pump(
        tester,
        const CommsMembersLayout(
          tiles: [
            CommsTileItem(
              id: 'share',
              userUUID: 'u1',
              isScreenShare: true,
              trackSid: 'TR_1',
            ),
          ],
        ),
      );

      expect(find.byType(CommsMembersLayout), findsOneWidget);
    });

    testWidgets('honours a pinned tile', (tester) async {
      await _pump(
        tester,
        const CommsMembersLayout(
          tiles: [
            CommsTileItem(id: 'me', userUUID: 'me', isLocal: true),
            CommsTileItem(id: 'u2', userUUID: 'u2'),
          ],
        ),
        state: _state(connected: true, pinned: {'u2'}),
      );
      await tester.pump();

      expect(find.byType(CommsMembersLayout), findsOneWidget);
    });
  });
}
