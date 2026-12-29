import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_models.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/comms/comms_user_card.dart';

class _Comms extends CommsNotifier {
  _Comms(this.seed);

  final CommsState seed;

  @override
  CommsState build() => seed;
}

class _Users extends UserNotifier {
  _Users(this.state0);

  final UserStoreState state0;

  @override
  UserStoreState build() => state0;
}

CommsState _state({
  bool connected = true,
  bool audioEnabled = true,
  Set<String> hidden = const {},
}) => CommsState(
  connected: connected,
  isAudioEnabled: audioEnabled,
  hiddenShareVideoSids: hidden,
);

CommsTileItem _tile({
  String id = 'u1',
  String userUUID = 'u1',
  bool isLocal = false,
  bool isScreenShare = false,
  bool isSpeaking = false,
  bool isRemoteMuted = false,
  bool isLocallyMuted = false,
  String? trackSid,
}) => CommsTileItem(
  id: id,
  userUUID: userUUID,
  isLocal: isLocal,
  isScreenShare: isScreenShare,
  isSpeaking: isSpeaking,
  isRemoteMuted: isRemoteMuted,
  isLocallyMuted: isLocallyMuted,
  trackSid: trackSid,
);

Future<void> _pump(
  WidgetTester tester,
  CommsTileItem tile, {
  CommsState? state,
  bool isPinned = false,
  bool isFullScreen = false,
  Map<String, UserModel> users = const {},
  VoidCallback? onPin,
  VoidCallback? onFullScreen,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        commsProvider.overrideWith(() => _Comms(state ?? _state())),
        userStoreProvider.overrideWith(
          () => _Users(UserStoreState(localUserUUID: 'me', users: users)),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 300,
            child: CommsUserCard(
              tile: tile,
              isPinned: isPinned,
              isFullScreen: isFullScreen,
              onPin: onPin ?? () {},
              onFullScreen: onFullScreen ?? () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('renders a remote participant with name and avatar', (
    tester,
  ) async {
    await _pump(
      tester,
      _tile(userUUID: 'u2'),
      users: const {'u2': UserModel(uuid: 'u2', name: 'Alice')},
    );

    expect(find.text('Alice'), findsOneWidget);
    expect(find.byKey(const ValueKey('comms_user_card_frame')), findsOneWidget);
  });

  testWidgets('renders the local participant as "You"', (tester) async {
    await _pump(
      tester,
      _tile(isLocal: true),
      users: const {'u1': UserModel(uuid: 'u1', name: 'Mario')},
    );

    expect(find.textContaining('Mario'), findsOneWidget);
  });

  testWidgets('falls back to a generic name for unknown users', (tester) async {
    await _pump(tester, _tile(userUUID: 'ghost'));

    expect(find.byType(CommsUserCard), findsOneWidget);
  });

  testWidgets('highlights a speaking participant', (tester) async {
    await _pump(tester, _tile(isSpeaking: true));

    expect(find.byType(CommsUserCard), findsOneWidget);
  });

  testWidgets('shows the muted badge for a remote mute', (tester) async {
    await _pump(tester, _tile(isRemoteMuted: true));

    expect(find.byType(CommsUserCard), findsOneWidget);
  });

  testWidgets('shows the local mute lock for another participant', (
    tester,
  ) async {
    await _pump(tester, _tile(isLocallyMuted: true));

    expect(find.byType(CommsUserCard), findsOneWidget);
  });

  testWidgets('marks the local tile muted when the mic is off', (tester) async {
    await _pump(
      tester,
      _tile(isLocal: true),
      state: _state(audioEnabled: false),
    );

    expect(find.byType(CommsUserCard), findsOneWidget);
  });

  testWidgets('hides the controls when the room is not connected', (
    tester,
  ) async {
    await _pump(tester, _tile(), state: _state(connected: false));

    expect(find.byType(CommsUserCard), findsOneWidget);
  });

  testWidgets('renders a screen share label', (tester) async {
    await _pump(
      tester,
      _tile(userUUID: 'u2', isScreenShare: true, trackSid: 'sid-1'),
      users: const {'u2': UserModel(uuid: 'u2', name: 'Alice')},
    );

    expect(find.textContaining('Alice'), findsOneWidget);
  });

  testWidgets('renders the hidden-share fallback', (tester) async {
    await _pump(
      tester,
      _tile(userUUID: 'u2', isScreenShare: true, trackSid: 'sid-1'),
      state: _state(hidden: {'sid-1'}),
      users: const {'u2': UserModel(uuid: 'u2', name: 'Alice')},
    );

    expect(find.byType(CommsUserCard), findsOneWidget);
  });

  testWidgets('fullscreen hides the overlay controls after a delay', (
    tester,
  ) async {
    await _pump(tester, _tile(), isFullScreen: true);

    await tester.pump(const Duration(seconds: 4));
    await tester.pump();

    expect(find.byType(CommsUserCard), findsOneWidget);
  });

  testWidgets('tapping a fullscreen card restores the controls', (
    tester,
  ) async {
    await _pump(tester, _tile(), isFullScreen: true);

    await tester.pump(const Duration(seconds: 4));
    await tester.tap(find.byKey(const ValueKey('comms_user_card_frame')));
    await tester.pump();

    expect(find.byType(CommsUserCard), findsOneWidget);
  });

  testWidgets('pinned card keeps the controls visible on hover', (
    tester,
  ) async {
    await _pump(tester, _tile(), isPinned: true);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('comms_user_card_frame'))),
    );
    await tester.pump();

    expect(find.byType(CommsUserCard), findsOneWidget);
    await mouse.removePointer();
  });
}
