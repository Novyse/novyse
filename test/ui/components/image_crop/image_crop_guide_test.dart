import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/image_crop/image_crop_encode.dart';
import 'package:novyse/ui/components/image_crop/image_crop_geometry.dart';
import 'package:novyse/ui/components/image_crop/image_crop_guide.dart';

/// A 1x1 PNG: small enough to decode instantly, real enough for the codec.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  ImageCropSelection? selection;
  var errors = 0;

  Future<void> pump(
    WidgetTester tester, {
    Uint8List? bytes,
    ImageCropShape shape = ImageCropShape.rectangle,
    double? aspectRatio,
    bool enabled = true,
    double height = 260,
  }) async {
    selection = null;
    errors = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: ImageCropGuide(
                bytes: bytes ?? _png,
                shape: shape,
                aspectRatio: aspectRatio,
                enabled: enabled,
                height: height,
                onChanged: (value) => selection = value,
                onError: () => errors++,
              ),
            ),
          ),
        ),
      ),
    );
    // Decoding the image goes through the engine, not the fake clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    await tester.pump();
  }

  test('cropHandleCursor maps every handle', () {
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
    expect(cropHandleCursor(ImageCropHandle.north), SystemMouseCursors.resizeUpDown);
    expect(cropHandleCursor(ImageCropHandle.south), SystemMouseCursors.resizeUpDown);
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

  testWidgets('loads the image and reports the initial crop', (tester) async {
    await pump(tester);

    expect(selection, isNotNull);
    expect(selection!.sourceWidth, 1);
    expect(selection!.sourceHeight, 1);
    expect(find.byType(CustomPaint), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a square guide is reported as such', (tester) async {
    await pump(tester, shape: ImageCropShape.square);

    expect(selection!.shape, ImageCropShape.square);
  });

  testWidgets('a circle guide is reported as such', (tester) async {
    await pump(tester, shape: ImageCropShape.circle);

    expect(selection!.shape, ImageCropShape.circle);
  });

  testWidgets('a fixed aspect ratio is honoured', (tester) async {
    await pump(tester, aspectRatio: 16 / 9);

    final crop = selection!.normalized;
    expect(crop.width / crop.height, closeTo(16 / 9, 0.01));
  });

  testWidgets('hovering the crop switches the cursor to move', (tester) async {
    await pump(tester);

    final region = find
        .descendant(
          of: find.byType(ImageCropGuide),
          matching: find.byType(MouseRegion),
        )
        .first;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    final center = tester.getCenter(find.byType(ImageCropGuide));
    await mouse.moveTo(center);
    await tester.pump();

    final cursor = tester.widget<MouseRegion>(region).cursor;
    expect(cursor, SystemMouseCursors.move);

    // Leaving the guide drops the cursor back to the default.
    await mouse.moveTo(const Offset(1, 1));
    await tester.pump();
    await mouse.removePointer();
    await tester.pump();

    expect(
      tester.widget<MouseRegion>(region).cursor,
      SystemMouseCursors.basic,
    );
  });

  testWidgets('dragging inside the crop moves it', (tester) async {
    await pump(tester);
    final initial = selection!.normalized;

    final center = tester.getCenter(find.byType(ImageCropGuide));
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(6, 4));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(selection, isNotNull);
    expect(selection!.normalized, isNot(initial));
  });

  testWidgets('a drag that ends leaves the crop where it landed', (
    tester,
  ) async {
    await pump(tester);

    final center = tester.getCenter(find.byType(ImageCropGuide));
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(5, 5));
    await tester.pump();
    final whileDragging = selection!.normalized;
    await gesture.up();
    await tester.pump();

    expect(selection!.normalized, whileDragging);
  });

  testWidgets('a disabled guide ignores the pointer', (tester) async {
    await pump(tester, enabled: false);
    final initial = selection!.normalized;

    final center = tester.getCenter(find.byType(ImageCropGuide));
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(8, 8));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(selection!.normalized, initial);
  });

  testWidgets('a new shape is reported on the selection', (tester) async {
    await pump(tester);
    expect(selection!.shape, ImageCropShape.rectangle);

    await pump(tester, shape: ImageCropShape.square);

    expect(selection!.shape, ImageCropShape.square);
  });

  testWidgets('undecodable bytes report the error', (tester) async {
    await pump(tester, bytes: Uint8List.fromList([1, 2, 3, 4]));

    expect(errors, 1);
    expect(selection, isNull);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
  });
}
