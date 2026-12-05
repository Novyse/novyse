import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/plugins/ui/plugin_native_player.dart';

/// The player owns a real media_kit `Player`, so the tests drive the chrome and
/// the callbacks instead of decoding anything: no test asserts on pixels.
Future<void> _pump(
  WidgetTester tester, {
  String url = 'https://cdn.test/movie.mp4',
  bool interactive = true,
  Stream<({bool playing, double position})>? commands,
  void Function(bool playing, double position)? onIntent,
  VoidCallback? onBack,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 400,
          height: 300,
          child: PluginNativePlayer(
            url: url,
            interactive: interactive,
            commands: commands,
            onIntent: onIntent,
            onBack: onBack ?? () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  final back = find.byTooltip('Back to the plugin');

  testWidgets('renders the back button and the transport', (tester) async {
    await _pump(tester);

    expect(back, findsOneWidget);
    expect(find.byTooltip('Play'), findsOneWidget);
    expect(find.byTooltip('Mute'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.text('0:00'), findsWidgets);
  });

  testWidgets('the back button hands the tile back to the plugin', (
    tester,
  ) async {
    var taps = 0;
    await _pump(tester, onBack: () => taps++);

    await tester.tap(back);
    await tester.pump();

    expect(taps, 1);
  });

  testWidgets('a non-interactive player has no transport', (tester) async {
    await _pump(tester, interactive: false);

    expect(back, findsOneWidget);
    expect(find.byTooltip('Play'), findsNothing);
    expect(find.byTooltip('Pause'), findsNothing);
    expect(find.byType(Slider), findsNothing);
    // Mute stays available: the audio is the host's, not the room's.
    expect(find.byTooltip('Mute'), findsOneWidget);
  });

  testWidgets('play reports the intent to the plugin', (tester) async {
    final intents = <(bool, double)>[];
    await _pump(tester, onIntent: (playing, position) {
      intents.add((playing, position));
    });

    await tester.tap(find.byTooltip('Play'));
    await tester.pump();

    expect(intents, hasLength(1));
    expect(intents.single.$1, isTrue);
  });

  testWidgets('a non-interactive player reports no intent', (tester) async {
    var calls = 0;
    await _pump(
      tester,
      interactive: false,
      onIntent: (_, _) => calls++,
    );

    await tester.tap(find.byTooltip('Mute'));
    await tester.pump();

    expect(calls, 0);
  });

  testWidgets('muting swaps the icon and the tooltip', (tester) async {
    await _pump(tester);

    await tester.tap(find.byTooltip('Mute'));
    await tester.pump();
    await tester.pump();

    expect(find.byTooltip('Unmute'), findsOneWidget);
    expect(find.byTooltip('Mute'), findsNothing);

    await tester.tap(find.byTooltip('Unmute'));
    await tester.pump();
    await tester.pump();

    expect(find.byTooltip('Mute'), findsOneWidget);
  });

  testWidgets('dragging the slider reports a seek intent', (tester) async {
    final intents = <(bool, double)>[];
    await _pump(tester, onIntent: (playing, position) {
      intents.add((playing, position));
    });

    await tester.drag(find.byType(Slider), const Offset(40, 0));
    await tester.pump();

    expect(intents, isNotEmpty);
    expect(intents.last.$2, greaterThanOrEqualTo(0));
  });

  testWidgets('room commands drive the player', (tester) async {
    final controller = StreamController<({bool playing, double position})>();

    await _pump(tester, commands: controller.stream);
    // A command the room sends is followed: no exception, no user intent.
    controller.add((playing: true, position: 12.5));
    await tester.pump();
    controller.add((playing: false, position: 40));
    await tester.pump();

    await controller.close();
    await tester.pump();

    expect(back, findsOneWidget);
  });

  testWidgets('a new url reopens the player', (tester) async {
    await _pump(tester);

    await _pump(tester, url: 'https://cdn.test/other.mp4');

    expect(find.byType(PluginNativePlayer), findsOneWidget);
  });
}
