import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/image_crop/image_crop.dart';

void main() {
  testWidgets('the guide plays a GIF frame by frame while cropping', (
    tester,
  ) async {
    final key = GlobalKey();
    final gif = Uint8List.fromList(_animatedGif());

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RepaintBoundary(
            key: key,
            child: ImageCropGuide(bytes: gif, shape: ImageCropShape.circle),
          ),
        ),
      ),
    );

    await tester.runAsync(_decoding);
    await tester.pump();

    // Frame one is red and the guide is already usable on it.
    final first = await _centerColor(tester, key);
    expect(first.red, greaterThan(first.blue));

    // Pump past the first frame's duration, then let the engine decode it.
    await tester.pump(const Duration(milliseconds: 150));
    await tester.runAsync(_decoding);
    await tester.pump();

    // Frame two is blue: the guide kept the animation, not just one frame.
    final second = await _centerColor(tester, key);
    expect(second.blue, greaterThan(second.red));
    expect(tester.takeException(), isNull);
  });
}

/// Gives the engine time to decode the next frame, outside the fake clock.
Future<void> _decoding() =>
    Future<void>.delayed(const Duration(milliseconds: 200));

/// Red and blue channels of the pixel in the middle of the guide, where the
/// image shows through the opening instead of the scrim.
Future<({int red, int blue})> _centerColor(
  WidgetTester tester,
  GlobalKey key,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final sample = await tester.runAsync<({int red, int blue})>(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final offset = (image.height ~/ 2 * image.width + image.width ~/ 2) * 4;
    final red = data!.getUint8(offset);
    final blue = data.getUint8(offset + 2);
    image.dispose();
    return (red: red, blue: blue);
  });
  return sample!;
}

/// A 40×20 animated GIF: two frames with different colors and durations.
Uint8List _animatedGif() {
  final first = img.Image(width: 40, height: 20);
  img.fill(first, color: img.ColorRgb8(255, 0, 0));
  first.frameDuration = 60;
  final second = img.Image(width: 40, height: 20);
  img.fill(second, color: img.ColorRgb8(0, 0, 255));
  second.frameDuration = 90;
  first.addFrame(second);
  return Uint8List.fromList(img.encodeGif(first));
}
