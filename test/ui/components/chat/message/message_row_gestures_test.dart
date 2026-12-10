import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/ui/components/chat/message/message_row_gestures.dart';

void main() {
  tearDown(() => debugOverridePlatform = null);

  group('MessageRowGestures logic', () {
    late List<String> calls;

    MessageRowGestures gestures({
      bool selectionMode = false,
      AppPlatform platform = AppPlatform.desktop,
    }) {
      debugOverridePlatform = platform;
      return MessageRowGestures(
        isSelectionMode: selectionMode,
        onSelectionToggle: () => calls.add('toggle'),
        onTap: () => calls.add('tap'),
        onLongPress: () => calls.add('long'),
        onOpenContextMenu: (position, text) =>
            calls.add('menu:$text@${position.dx}'),
      );
    }

    setUp(() => calls = []);

    test('a tap in selection mode toggles the selection', () {
      gestures(selectionMode: true).handleTap(
        position: Offset.zero,
        selectedText: null,
      );

      expect(calls, ['toggle']);
    });

    test('a tap on mobile opens the context menu', () {
      gestures(platform: AppPlatform.mobile).handleTap(
        position: const Offset(4, 0),
        selectedText: 'quoted',
      );

      expect(calls, ['menu:quoted@4.0']);
    });

    test('a tap on desktop calls onTap', () {
      gestures().handleTap(position: Offset.zero, selectedText: null);

      expect(calls, ['tap']);
    });

    test('a long press prefers the selection toggle', () {
      gestures().handleLongPress();
      expect(calls, ['toggle']);
    });

    test('a long press falls back to onLongPress', () {
      debugOverridePlatform = AppPlatform.desktop;
      final g = MessageRowGestures(
        isSelectionMode: false,
        onSelectionToggle: null,
        onTap: null,
        onLongPress: () => calls.add('long'),
        onOpenContextMenu: null,
      );

      g.handleLongPress();

      expect(calls, ['long']);
    });

    test('a secondary tap always opens the context menu', () {
      gestures().handleSecondaryTap(
        position: const Offset(7, 0),
        selectedText: 'x',
      );

      expect(calls, ['menu:x@7.0']);
    });

    test('missing callbacks are tolerated', () {
      const g = MessageRowGestures(
        isSelectionMode: true,
        onSelectionToggle: null,
        onTap: null,
        onLongPress: null,
        onOpenContextMenu: null,
      );
      debugOverridePlatform = AppPlatform.mobile;

      g.handleTap(position: Offset.zero, selectedText: null);
      g.handleLongPress();
      g.handleSecondaryTap(position: Offset.zero, selectedText: null);
    });
  });

  group('MessageRowBackground', () {
    testWidgets('records the tap position and routes the tap', (tester) async {
      final calls = <String>[];
      final gestures = MessageRowGestures(
        isSelectionMode: false,
        onSelectionToggle: () => calls.add('toggle'),
        onTap: () => calls.add('tap'),
        onLongPress: () => calls.add('long'),
        onOpenContextMenu: (position, text) => calls.add('menu'),
      );
      Offset position = Offset.zero;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 100,
              child: Stack(
                children: [
                  MessageRowBackground(
                    gestures: gestures,
                    onRecordPosition: (value) => position = value,
                    readPosition: () => position,
                    readSelectedText: () => null,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tapAt(const Offset(20, 20));
      await tester.pump();

      expect(position, const Offset(20, 20));
      expect(calls, ['tap']);
    });

    testWidgets('routes a long press', (tester) async {
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 100,
              child: Stack(
                children: [
                  MessageRowBackground(
                    gestures: MessageRowGestures(
                      isSelectionMode: false,
                      onSelectionToggle: () => calls.add('toggle'),
                      onTap: null,
                      onLongPress: null,
                      onOpenContextMenu: null,
                    ),
                    onRecordPosition: (_) {},
                    readPosition: () => Offset.zero,
                    readSelectedText: () => null,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.longPressAt(const Offset(20, 20));

      expect(calls, ['toggle']);
    });

    testWidgets('routes a secondary tap with the selected text', (tester) async {
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 100,
              child: Stack(
                children: [
                  MessageRowBackground(
                    gestures: MessageRowGestures(
                      isSelectionMode: false,
                      onSelectionToggle: null,
                      onTap: null,
                      onLongPress: null,
                      onOpenContextMenu: (position, text) =>
                          calls.add('menu:$text'),
                    ),
                    onRecordPosition: (_) {},
                    readPosition: () => Offset.zero,
                    readSelectedText: () => 'quoted',
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      final gesture = await tester.startGesture(
        const Offset(20, 20),
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await tester.pump();

      expect(calls, ['menu:quoted']);
    });
  });
}
