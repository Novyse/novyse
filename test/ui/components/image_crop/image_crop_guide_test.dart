import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/image_crop/image_crop_encode.dart';
import 'package:novyse/ui/components/image_crop/image_crop_geometry.dart';
import 'package:novyse/ui/components/image_crop/image_crop_guide.dart';

/// 1x1 transparent PNG.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData.light(),
      home: Scaffold(body: child),
    ),
  );
}

Future<void> _decode(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump();
}

void main() {
  group('cropHandleCursor', () {
    test('maps each handle to its resize cursor', () {
      expect(
        cropHandleCursor(ImageCropHandle.northWest),
        SystemMouseCursors.resizeUpLeftDownRight,
      );
      expect(
        cropHandleCursor(ImageCropHandle.southEast),
        SystemMouseCursors.resizeUpLeftDownRight,
      );
      expect(
        cropHandleCursor(ImageCropHandle.northEast),
        SystemMouseCursors.resizeUpRightDownLeft,
      );
      expect(
        cropHandleCursor(ImageCropHandle.southWest),
        SystemMouseCursors.resizeUpRightDownLeft,
      );
      expect(
        cropHandleCursor(ImageCropHandle.north),
        SystemMouseCursors.resizeUpDown,
      );
      expect(
        cropHandleCursor(ImageCropHandle.south),
        SystemMouseCursors.resizeUpDown,
      );
      expect(
        cropHandleCursor(ImageCropHandle.east),
        SystemMouseCursors.resizeLeftRight,
      );
      expect(
        cropHandleCursor(ImageCropHandle.west),
        SystemMouseCursors.resizeLeftRight,
      );
      expect(cropHandleCursor(ImageCropHandle.move), SystemMouseCursors.move);
      expect(cropHandleCursor(null), SystemMouseCursors.basic);
    });
  });

  testWidgets('shows a loader until the image decodes', (tester) async {
    await _pump(
      tester,
      ImageCropGuide(bytes: _png, height: 200),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('decodes the image and reports the initial crop', (
    tester,
  ) async {
    ImageCropSelection? selection;
    await _pump(
      tester,
      ImageCropGuide(
        bytes: _png,
        height: 200,
        onChanged: (value) => selection = value,
      ),
    );
    await _decode(tester);

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(CustomPaint), findsWidgets);
    expect(selection, isNotNull);
    expect(selection!.sourceWidth, 1);
    expect(selection!.sourceHeight, 1);
    expect(selection!.shape, ImageCropShape.rectangle);
    expect(selection!.normalized, const Rect.fromLTWH(0, 0, 1, 1));
  });

  testWidgets('a square guide starts with a square crop', (tester) async {
    ImageCropSelection? selection;
    await _pump(
      tester,
      ImageCropGuide(
        bytes: _png,
        shape: ImageCropShape.square,
        onChanged: (value) => selection = value,
      ),
    );
    await _decode(tester);

    expect(selection!.shape, ImageCropShape.square);
    expect(selection!.normalized.width, closeTo(1, 0.001));
    expect(selection!.normalized.height, closeTo(1, 0.001));
  });

  testWidgets('an invalid image reports the error', (tester) async {
    var failed = false;
    await _pump(
      tester,
      ImageCropGuide(
        bytes: Uint8List.fromList([1, 2, 3, 4]),
        onError: () => failed = true,
      ),
    );
    await _decode(tester);

    expect(failed, isTrue);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('changing the shape resets the crop', (tester) async {
    final selections = <ImageCropSelection>[];
    await _pump(
      tester,
      ImageCropGuide(
        bytes: _png,
        key: const ValueKey('guide'),
        onChanged: selections.add,
      ),
    );
    await _decode(tester);
    expect(selections.last.shape, ImageCropShape.rectangle);

    await _pump(
      tester,
      ImageCropGuide(
        bytes: _png,
        key: const ValueKey('guide'),
        shape: ImageCropShape.circle,
        onChanged: selections.add,
      ),
    );
    await _decode(tester);

    expect(selections.last.shape, ImageCropShape.circle);
  });

  testWidgets('a new image resets the crop', (tester) async {
    final selections = <ImageCropSelection>[];
    await _pump(
      tester,
      ImageCropGuide(
        bytes: _png,
        key: const ValueKey('guide'),
        onChanged: selections.add,
      ),
    );
    await _decode(tester);
    final count = selections.length;

    await _pump(
      tester,
      ImageCropGuide(
        bytes: Uint8List.fromList(_png),
        key: const ValueKey('guide'),
        onChanged: selections.add,
      ),
    );
    await _decode(tester);

    expect(selections.length, greaterThan(count));
  });

  testWidgets('a disabled guide ignores pointers but still shows the image', (
    tester,
  ) async {
    await _pump(
      tester,
      ImageCropGuide(bytes: _png, enabled: false),
    );
    await _decode(tester);

    final region = tester.widget<MouseRegion>(
      find
          .descendant(
            of: find.byType(ImageCropGuide),
            matching: find.byType(MouseRegion),
          )
          .first,
    );
    expect(region.cursor, SystemMouseCursors.basic);
    expect(region.onHover, isNull);
    expect(region.onExit, isNull);
  });

  testWidgets('hovering inside the crop uses the move cursor', (tester) async {
    await _pump(
      tester,
      ImageCropGuide(bytes: _png, height: 200),
    );
    await _decode(tester);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    await gesture.moveTo(tester.getCenter(find.byType(ImageCropGuide)));
    await tester.pumpAndSettle();

    final region = tester.widget<MouseRegion>(
      find
          .descendant(
            of: find.byType(ImageCropGuide),
            matching: find.byType(MouseRegion),
          )
          .first,
    );
    expect(region.cursor, SystemMouseCursors.move);
  });
}
