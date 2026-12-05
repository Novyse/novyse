import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_models.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/comms/comms_user_context_menu.dart';

final l10n = lookupAppL10n(const Locale('en'));

/// A notifier seeded with the state the menu reads; the menu's own actions
/// mutate that state, so the assertions can look at it afterwards.
class _Comms extends CommsNotifier {
  _Comms(this.seed);

  final CommsState seed;

  @override
  CommsState build() => seed;
}

CommsTileItem _tile({
  bool isLocal = false,
  bool isScreenShare = false,
  String? trackSid,
}) => CommsTileItem(
  id: isScreenShare ? 'share:$trackSid' : 'u2',
  userUUID: 'u2',
  isLocal: isLocal,
  isScreenShare: isScreenShare,
  trackSid: trackSid,
);

Future<void> _openMenu(
  WidgetTester tester, {
  required CommsTileItem tile,
  bool isPinned = false,
  bool isFullScreen = false,
  VoidCallback? onPin,
  VoidCallback? onFullScreen,
  ProviderContainer? container,
}) async {
  final scope = container ?? ProviderContainer();

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: scope,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showCommsUserContextMenu(
                  context: context,
                  tile: tile,
                  displayName: 'Alice',
                  isPinned: isPinned,
                  isFullScreen: isFullScreen,
                  anchor: const Offset(120, 140),
                  onPin: onPin ?? () {},
                  onFullScreen: onFullScreen ?? () {},
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the header, the mute row and the pin row', (tester) async {
    final container = ProviderContainer(
      overrides: [
        commsProvider.overrideWith(() => _Comms(const CommsState())),
      ],
    );
    addTearDown(container.dispose);

    await _openMenu(tester, tile: _tile(), container: container);

    expect(find.text('Alice'), findsOneWidget);
    expect(find.text(l10n.commsMuteUser), findsOneWidget);
    expect(find.text(l10n.commsPin), findsOneWidget);
    expect(find.text(l10n.commsFullScreen), findsOneWidget);
  });

  testWidgets('the local tile has no volume section', (tester) async {
    final container = ProviderContainer(
      overrides: [
        commsProvider.overrideWith(() => _Comms(const CommsState())),
      ],
    );
    addTearDown(container.dispose);

    await _openMenu(tester, tile: _tile(isLocal: true), container: container);

    expect(find.text(l10n.commsMuteUser), findsNothing);
    expect(find.text(l10n.commsUnmuteUser), findsNothing);
    // The pin row is still there for a local tile.
    expect(find.text(l10n.commsPin), findsOneWidget);
  });

  testWidgets('muting flips the row to unmute', (tester) async {
    final container = ProviderContainer(
      overrides: [
        commsProvider.overrideWith(() => _Comms(const CommsState())),
      ],
    );
    addTearDown(container.dispose);

    await _openMenu(tester, tile: _tile(), container: container);

    await tester.tap(find.text(l10n.commsMuteUser));
    await tester.pumpAndSettle();

    expect(find.text(l10n.commsUnmuteUser), findsOneWidget);
  });

  testWidgets('an already muted user offers unmute', (tester) async {
    final container = ProviderContainer(
      overrides: [
        commsProvider.overrideWith(
          () => _Comms(const CommsState(localMuted: {'u2': true})),
        ),
      ],
    );
    addTearDown(container.dispose);

    await _openMenu(tester, tile: _tile(), container: container);

    expect(find.text(l10n.commsUnmuteUser), findsOneWidget);
  });

  testWidgets('pin closes the menu and calls back', (tester) async {
    var pinned = 0;
    final container = ProviderContainer(
      overrides: [
        commsProvider.overrideWith(() => _Comms(const CommsState())),
      ],
    );
    addTearDown(container.dispose);

    await _openMenu(
      tester,
      tile: _tile(),
      container: container,
      onPin: () => pinned++,
    );

    await tester.tap(find.text(l10n.commsPin));
    await tester.pumpAndSettle();

    expect(pinned, 1);
    expect(find.text(l10n.commsPin), findsNothing);
  });

  testWidgets('a pinned tile offers unpin', (tester) async {
    final container = ProviderContainer(
      overrides: [
        commsProvider.overrideWith(() => _Comms(const CommsState())),
      ],
    );
    addTearDown(container.dispose);

    await _openMenu(
      tester,
      tile: _tile(),
      container: container,
      isPinned: true,
    );

    expect(find.text(l10n.commsUnpin), findsOneWidget);
  });

  testWidgets('fullscreen hides the pin row and offers the exit', (
    tester,
  ) async {
    var fullscreen = 0;
    final container = ProviderContainer(
      overrides: [
        commsProvider.overrideWith(() => _Comms(const CommsState())),
      ],
    );
    addTearDown(container.dispose);

    await _openMenu(
      tester,
      tile: _tile(),
      container: container,
      isFullScreen: true,
      onFullScreen: () => fullscreen++,
    );

    expect(find.text(l10n.commsPin), findsNothing);
    expect(find.text(l10n.commsUnpin), findsNothing);

    await tester.tap(find.text(l10n.commsExitFullScreen));
    await tester.pumpAndSettle();

    expect(fullscreen, 1);
  });

  testWidgets('a screen share offers the video toggle', (tester) async {
    final container = ProviderContainer(
      overrides: [
        commsProvider.overrideWith(() => _Comms(const CommsState())),
      ],
    );
    addTearDown(container.dispose);

    await _openMenu(
      tester,
      tile: _tile(isScreenShare: true, trackSid: 'sid-1'),
      container: container,
    );

    expect(find.text(l10n.screenShareDisableVideo), findsOneWidget);
  });

  testWidgets('a hidden share offers to show the video again', (tester) async {
    final container = ProviderContainer(
      overrides: [
        commsProvider.overrideWith(
          () => _Comms(const CommsState(hiddenShareVideoSids: {'sid-1'})),
        ),
      ],
    );
    addTearDown(container.dispose);

    await _openMenu(
      tester,
      tile: _tile(isScreenShare: true, trackSid: 'sid-1'),
      container: container,
    );

    expect(find.text(l10n.screenShareEnableVideo), findsOneWidget);
  });

  testWidgets('toggling the share video updates the state', (tester) async {
    final container = ProviderContainer(
      overrides: [
        commsProvider.overrideWith(() => _Comms(const CommsState())),
      ],
    );
    addTearDown(container.dispose);

    await _openMenu(
      tester,
      tile: _tile(isScreenShare: true, trackSid: 'sid-1'),
      container: container,
    );

    await tester.tap(find.text(l10n.screenShareDisableVideo));
    await tester.pumpAndSettle();

    expect(
      container.read(commsProvider).hiddenShareVideoSids.contains('sid-1'),
      isTrue,
    );
  });
}
