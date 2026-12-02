import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/avatar/avatar.dart';

Widget _app(Widget child) =>
    ProviderScope(child: MaterialApp(home: Scaffold(body: child)));

void main() {
  test('maps a seed to a stable gradient', () {
    final first = Avatar.gradientColorsFor(seed: 'alice');
    final second = Avatar.gradientColorsFor(seed: 'alice');
    final other = Avatar.gradientColorsFor(seed: 'bob');

    expect(first, second);
    expect(Avatar.colorSchemes, contains(first));
    expect(other, Avatar.gradientColorsFor(seed: 'bob'));
  });

  test('uses the saved messages gradient regardless of the seed', () {
    expect(
      Avatar.gradientColorsFor(seed: 'alice', isSavedMessages: true),
      Avatar.savedMessagesGradient,
    );
    expect(Avatar.gradientColorsFor(), isNotNull);
    expect(Avatar.gradientColorsFor(seed: ''), isNotNull);
  });

  testWidgets('falls back to the initial of the name', (tester) async {
    await tester.pumpWidget(_app(const Avatar(name: 'alice')));

    expect(find.text('A'), findsOneWidget);
  });

  testWidgets('falls back to a question mark without a name', (tester) async {
    await tester.pumpWidget(_app(const Avatar()));
    expect(find.text('?'), findsOneWidget);

    await tester.pumpWidget(_app(const Avatar(name: '   ')));
    expect(find.text('?'), findsOneWidget);
  });

  testWidgets('shows the bookmark for saved messages', (tester) async {
    await tester.pumpWidget(_app(const Avatar(isSavedMessages: true)));

    expect(find.text('?'), findsNothing);
  });

  testWidgets('shows the online indicator only for users', (tester) async {
    await tester.pumpWidget(_app(const Avatar(name: 'a', isOnline: true)));
    expect(find.byType(CustomPaint), findsWidgets);

    await tester.pumpWidget(
      _app(const Avatar(name: 'a', isOnline: true, type: 'CHAT')),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('invokes the tap callback', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(Avatar(name: 'a', onTap: () => taps++)),
    );

    await tester.tap(find.byType(Avatar));
    expect(taps, 1);
  });

  testWidgets('shows the edit overlay on hover', (tester) async {
    var edits = 0;
    await tester.pumpWidget(
      _app(Avatar(name: 'a', onEdit: () => edits++)),
    );

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: tester.getCenter(find.byType(Avatar)));
    await tester.pump();

    await tester.tap(find.byType(Avatar));
    expect(edits, 1);
    await gesture.removePointer();
  });

  testWidgets('falls back to the placeholder when the image fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const Avatar(name: 'alice', uri: 'https://invalid.test/a.png')),
    );
    await tester.pumpAndSettle();

    expect(find.text('A'), findsOneWidget);
  });
}
