import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/ui/components/image_crop/image_crop_geometry.dart';

void main() {
  group('cropAspectRatio', () {
    test('circle and square are always square', () {
      expect(cropAspectRatio(ImageCropShape.circle, 2), 1);
      expect(cropAspectRatio(ImageCropShape.square, null), 1);
    });

    test('rectangle keeps a valid ratio and frees the rest', () {
      expect(cropAspectRatio(ImageCropShape.rectangle, 1.5), 1.5);
      expect(cropAspectRatio(ImageCropShape.rectangle, null), isNull);
      expect(cropAspectRatio(ImageCropShape.rectangle, 0), isNull);
      expect(cropAspectRatio(ImageCropShape.rectangle, -1), isNull);
      expect(cropAspectRatio(ImageCropShape.rectangle, double.infinity), isNull);
    });
  });

  group('cropHandlePoint', () {
    const rect = Rect.fromLTWH(10, 20, 100, 50);

    test('maps every handle to its point', () {
      expect(cropHandlePoint(rect, ImageCropHandle.move), rect.center);
      expect(cropHandlePoint(rect, ImageCropHandle.north), rect.topCenter);
      expect(cropHandlePoint(rect, ImageCropHandle.east), rect.centerRight);
      expect(cropHandlePoint(rect, ImageCropHandle.south), rect.bottomCenter);
      expect(cropHandlePoint(rect, ImageCropHandle.west), rect.centerLeft);
      expect(cropHandlePoint(rect, ImageCropHandle.northEast), rect.topRight);
      expect(cropHandlePoint(rect, ImageCropHandle.northWest), rect.topLeft);
      expect(cropHandlePoint(rect, ImageCropHandle.southEast), rect.bottomRight);
      expect(cropHandlePoint(rect, ImageCropHandle.southWest), rect.bottomLeft);
    });

    test('exposes the four corner handles', () {
      expect(cropHandles, [
        ImageCropHandle.northEast,
        ImageCropHandle.northWest,
        ImageCropHandle.southEast,
        ImageCropHandle.southWest,
      ]);
    });
  });

  group('initialNormalizedCrop', () {
    test('a free rectangle starts as the whole image', () {
      expect(
        initialNormalizedCrop(
          const Size(200, 100),
          shape: ImageCropShape.rectangle,
        ),
        const Rect.fromLTWH(0, 0, 1, 1),
      );
    });

    test('an empty image falls back to the whole image', () {
      expect(
        initialNormalizedCrop(
          Size.zero,
          shape: ImageCropShape.circle,
        ),
        const Rect.fromLTWH(0, 0, 1, 1),
      );
    });

    test('a wide image is cropped on the sides for a square', () {
      final crop = initialNormalizedCrop(
        const Size(200, 100),
        shape: ImageCropShape.square,
      );

      expect(crop.left, 0.25);
      expect(crop.width, 0.5);
      expect(crop.top, 0);
      expect(crop.height, 1);
    });

    test('a tall image is cropped on the top and bottom', () {
      final crop = initialNormalizedCrop(
        const Size(100, 200),
        shape: ImageCropShape.square,
      );

      expect(crop.left, 0);
      expect(crop.width, 1);
      expect(crop.top, 0.25);
      expect(crop.height, 0.5);
    });

    test('a locked rectangle uses the requested ratio', () {
      final crop = initialNormalizedCrop(
        const Size(400, 100),
        shape: ImageCropShape.rectangle,
        aspectRatio: 2,
      );

      expect(crop.width, 0.5);
      expect(crop.height, 1);
      expect(crop.left, 0.25);
    });
  });

  group('applyCropDrag', () {
    const bounds = Size(200, 100);

    test('handles an empty bounds', () {
      const crop = Rect.fromLTWH(0, 0, 10, 10);
      expect(
        applyCropDrag(
          crop: crop,
          bounds: Size.zero,
          handle: ImageCropHandle.move,
          delta: const Offset(5, 5),
        ),
        crop,
      );
    });

    test('moves the crop without leaving the bounds', () {
      final moved = applyCropDrag(
        crop: const Rect.fromLTWH(10, 10, 40, 20),
        bounds: bounds,
        handle: ImageCropHandle.move,
        delta: const Offset(20, 5),
      );

      expect(moved, const Rect.fromLTWH(30, 15, 40, 20));

      final clamped = applyCropDrag(
        crop: const Rect.fromLTWH(10, 10, 40, 20),
        bounds: bounds,
        handle: ImageCropHandle.move,
        delta: const Offset(-100, -100),
      );
      expect(clamped, const Rect.fromLTWH(0, 0, 40, 20));
    });

    test('resizes from the south east corner with a free ratio', () {
      final resized = applyCropDrag(
        crop: const Rect.fromLTWH(10, 10, 40, 30),
        bounds: bounds,
        handle: ImageCropHandle.southEast,
        delta: const Offset(10, 10),
        minWidth: 5,
        minHeight: 5,
      );

      expect(resized.width, 50);
      expect(resized.height, 40);
      expect(resized.left, 10);
      expect(resized.top, 10);
    });

    test('resizes from the north west corner', () {
      final resized = applyCropDrag(
        crop: const Rect.fromLTWH(50, 40, 40, 30),
        bounds: bounds,
        handle: ImageCropHandle.northWest,
        delta: const Offset(-10, -10),
        minWidth: 5,
        minHeight: 5,
      );

      expect(resized.width, 50);
      expect(resized.height, 40);
      expect(resized.right, 90);
      expect(resized.bottom, 70);
    });

    test('edge drags keep the other axis', () {
      final east = applyCropDrag(
        crop: const Rect.fromLTWH(10, 10, 40, 30),
        bounds: bounds,
        handle: ImageCropHandle.east,
        delta: const Offset(10, 50),
        minWidth: 5,
        minHeight: 5,
      );
      expect(east.width, 50);
      expect(east.height, 30);

      final south = applyCropDrag(
        crop: const Rect.fromLTWH(10, 10, 40, 30),
        bounds: bounds,
        handle: ImageCropHandle.south,
        delta: const Offset(50, 10),
        minWidth: 5,
        minHeight: 5,
      );
      expect(south.width, 40);
      expect(south.height, 40);

      final north = applyCropDrag(
        crop: const Rect.fromLTWH(10, 20, 40, 30),
        bounds: bounds,
        handle: ImageCropHandle.north,
        delta: const Offset(0, -10),
        minWidth: 5,
        minHeight: 5,
      );
      expect(north.height, 40);

      final west = applyCropDrag(
        crop: const Rect.fromLTWH(20, 10, 40, 30),
        bounds: bounds,
        handle: ImageCropHandle.west,
        delta: const Offset(-10, 0),
        minWidth: 5,
        minHeight: 5,
      );
      expect(west.width, 50);
    });

    test('a locked ratio stays locked on a corner drag', () {
      final resized = applyCropDrag(
        crop: const Rect.fromLTWH(10, 10, 40, 40),
        bounds: bounds,
        handle: ImageCropHandle.southEast,
        delta: const Offset(20, 0),
        aspectRatio: 1,
        minWidth: 5,
        minHeight: 5,
      );

      expect(resized.width, closeTo(resized.height, 0.001));
    });

    test('a locked ratio on a horizontal edge derives the height', () {
      final resized = applyCropDrag(
        crop: const Rect.fromLTWH(10, 10, 40, 20),
        bounds: bounds,
        handle: ImageCropHandle.east,
        delta: const Offset(10, 0),
        aspectRatio: 2,
        minWidth: 5,
        minHeight: 5,
      );

      expect(resized.width, closeTo(resized.height * 2, 0.001));
    });

    test('a locked ratio on a vertical edge derives the width', () {
      final resized = applyCropDrag(
        crop: const Rect.fromLTWH(10, 10, 40, 20),
        bounds: bounds,
        handle: ImageCropHandle.south,
        delta: const Offset(0, 10),
        aspectRatio: 2,
        minWidth: 5,
        minHeight: 5,
      );

      expect(resized.width, closeTo(resized.height * 2, 0.001));
    });

    test('honours the minimum size', () {
      final resized = applyCropDrag(
        crop: const Rect.fromLTWH(10, 10, 40, 30),
        bounds: bounds,
        handle: ImageCropHandle.southEast,
        delta: const Offset(-100, -100),
        minWidth: 20,
        minHeight: 15,
      );

      expect(resized.width, greaterThanOrEqualTo(20));
      expect(resized.height, greaterThanOrEqualTo(15));
    });

    test('honours the maximum size and stays inside', () {
      final resized = applyCropDrag(
        crop: const Rect.fromLTWH(150, 50, 40, 40),
        bounds: bounds,
        handle: ImageCropHandle.southEast,
        delta: const Offset(500, 500),
        minWidth: 5,
        minHeight: 5,
      );

      expect(resized.right, lessThanOrEqualTo(bounds.width));
      expect(resized.bottom, lessThanOrEqualTo(bounds.height));
    });
  });

  group('cropMinSide', () {
    test('falls back to one for an empty image', () {
      expect(cropMinSide(Size.zero), 1);
      expect(cropMinSide(const Size(-1, 10)), 1);
    });

    test('uses a fraction of the shortest side', () {
      expect(cropMinSide(const Size(100, 50), fraction: 0.2), 10);
      expect(cropMinSide(const Size(100, 50), fraction: 0), 1);
    });
  });

  group('fittedImageRect', () {
    test('lays a wide image across the viewport', () {
      final rect = fittedImageRect(const Size(200, 100), const Size(400, 100));

      expect(rect.width, 200);
      expect(rect.height, 50);
      expect(rect.center, const Offset(100, 50));
    });

    test('lays a tall image down the viewport', () {
      final rect = fittedImageRect(const Size(200, 100), const Size(100, 400));

      expect(rect.width, 25);
      expect(rect.height, 100);
    });

    test('respects the padding', () {
      final rect = fittedImageRect(
        const Size(200, 100),
        const Size(100, 100),
        padding: 10,
      );

      expect(rect.left, greaterThanOrEqualTo(10));
      expect(rect.top, greaterThanOrEqualTo(10));
      expect(rect.right, lessThanOrEqualTo(190));
      expect(rect.bottom, lessThanOrEqualTo(90));
    });

    test('returns the inset bounds for an empty image', () {
      final rect = fittedImageRect(
        const Size(200, 100),
        Size.zero,
        padding: 10,
      );

      expect(rect, const Rect.fromLTWH(10, 10, 180, 80));
    });

    test('returns the bounds when the padding swallows it', () {
      final rect = fittedImageRect(
        const Size(10, 10),
        const Size(100, 100),
        padding: 100,
      );

      expect(rect.width, 0);
      expect(rect.height, 0);
    });
  });

  group('coordinate conversions', () {
    const space = Rect.fromLTWH(10, 20, 200, 100);

    test('normalizedToSpace maps into the target rect', () {
      expect(
        normalizedToSpace(const Rect.fromLTWH(0.5, 0.5, 0.25, 0.25), space),
        const Rect.fromLTWH(110, 70, 50, 25),
      );
    });

    test('imagePixelsToNormalized and back round-trip', () {
      const image = Size(400, 200);
      const pixels = Rect.fromLTWH(100, 50, 200, 100);

      final normalized = imagePixelsToNormalized(pixels, image);
      expect(normalized, const Rect.fromLTWH(0.25, 0.25, 0.5, 0.5));
      expect(normalizedToImagePixels(normalized, image), pixels);
    });

    test('empty images fall back to the whole normalized rect', () {
      expect(
        imagePixelsToNormalized(const Rect.fromLTWH(1, 1, 1, 1), Size.zero),
        const Rect.fromLTWH(0, 0, 1, 1),
      );
    });
  });

  group('pixelCropRect', () {
    test('floors the origin and ceils the end', () {
      final rect = pixelCropRect(
        const Rect.fromLTWH(0.25, 0.3, 0.5, 0.4),
        400,
        200,
      );

      expect(rect, const Rect.fromLTRB(100, 60, 300, 140));
    });

    test('keeps a degenerate crop at least one pixel wide', () {
      final rect = pixelCropRect(Rect.zero, 100, 100);

      expect(rect.width, greaterThanOrEqualTo(1));
      expect(rect.height, greaterThanOrEqualTo(1));
    });

    test('clamps to the image bounds', () {
      final rect = pixelCropRect(
        const Rect.fromLTWH(-1, -1, 3, 3),
        50,
        50,
      );

      expect(rect.left, 0);
      expect(rect.top, 0);
      expect(rect.right, lessThanOrEqualTo(50));
      expect(rect.bottom, lessThanOrEqualTo(50));
    });

    test('copes with empty dimensions', () {
      final rect = pixelCropRect(const Rect.fromLTWH(0, 0, 1, 1), 0, 0);

      expect(rect.width, greaterThanOrEqualTo(1));
      expect(rect.height, greaterThanOrEqualTo(1));
    });
  });

  group('crop drags on the other corners', () {
    const bounds = Size(100, 100);

    test('north east and south west resize from their corners', () {
      final ne = applyCropDrag(
        crop: const Rect.fromLTWH(50, 40, 40, 30),
        bounds: bounds,
        handle: ImageCropHandle.northEast,
        delta: const Offset(10, -10),
        minWidth: 5,
        minHeight: 5,
      );
      expect(ne, const Rect.fromLTWH(50, 30, 50, 40));

      final sw = applyCropDrag(
        crop: const Rect.fromLTWH(50, 40, 40, 30),
        bounds: bounds,
        handle: ImageCropHandle.southWest,
        delta: const Offset(-10, 10),
        minWidth: 5,
        minHeight: 5,
      );
      expect(sw, const Rect.fromLTWH(40, 40, 50, 40));
    });

    test('move shifts the crop inside the bounds', () {
      final moved = applyCropDrag(
        crop: const Rect.fromLTWH(60, 70, 40, 30),
        bounds: bounds,
        handle: ImageCropHandle.move,
        delta: const Offset(100, 100),
        minWidth: 5,
        minHeight: 5,
      );
      expect(moved, const Rect.fromLTWH(60, 70, 40, 30));

      final free = applyCropDrag(
        crop: const Rect.fromLTWH(10, 10, 40, 30),
        bounds: bounds,
        handle: ImageCropHandle.move,
        delta: const Offset(10, 10),
        minWidth: 5,
        minHeight: 5,
      );
      expect(free, const Rect.fromLTWH(20, 20, 40, 30));
    });

    test('locked ratios clamp to max width and max height', () {
      final wide = applyCropDrag(
        crop: const Rect.fromLTWH(10, 10, 40, 30),
        bounds: bounds,
        handle: ImageCropHandle.southEast,
        delta: const Offset(0, 40),
        aspectRatio: 2,
        minWidth: 5,
        minHeight: 5,
      );
      expect(wide.width, closeTo(wide.height * 2, 0.001));
      expect(wide.right, lessThanOrEqualTo(100));
      expect(wide.bottom, lessThanOrEqualTo(100));

      final tall = applyCropDrag(
        crop: const Rect.fromLTWH(10, 10, 40, 30),
        bounds: bounds,
        handle: ImageCropHandle.southEast,
        delta: const Offset(0, 100),
        aspectRatio: 0.2,
        minWidth: 5,
        minHeight: 5,
      );
      expect(tall.width / tall.height, closeTo(0.2, 0.001));
      expect(tall.top, greaterThanOrEqualTo(0));
      expect(tall.bottom, lessThanOrEqualTo(100));
      expect(tall.right, lessThanOrEqualTo(100));
    });
  });
}
