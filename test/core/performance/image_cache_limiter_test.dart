import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/performance/image_cache_limiter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('caps the cache on mobile platforms', () {
    final cache = ImageCache();
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      ImageCacheLimiter.configure(cache: cache, platform: platform);
      expect(cache.maximumSizeBytes, ImageCacheLimiter.mobileMaxSizeBytes);
      expect(cache.maximumSize, ImageCacheLimiter.mobileMaxSize);
    }
  });

  test('keeps desktop limits on desktop platforms', () {
    final cache = ImageCache();
    for (final platform in [
      TargetPlatform.linux,
      TargetPlatform.macOS,
      TargetPlatform.windows,
    ]) {
      ImageCacheLimiter.configure(cache: cache, platform: platform);
      expect(cache.maximumSizeBytes, ImageCacheLimiter.desktopMaxSizeBytes);
      expect(cache.maximumSize, ImageCacheLimiter.desktopMaxSize);
    }
  });

  testWidgets('install applies limits and trims on memory pressure', (
    tester,
  ) async {
    addTearDown(ImageCacheLimiter.instance.uninstallForTesting);
    ImageCacheLimiter.instance.install(platform: TargetPlatform.android);

    expect(ImageCacheLimiter.instance.isInstalled, isTrue);
    final cache = PaintingBinding.instance.imageCache;
    expect(cache.maximumSizeBytes, ImageCacheLimiter.mobileMaxSizeBytes);
    expect(cache.maximumSize, ImageCacheLimiter.mobileMaxSize);

    ImageCacheLimiter.instance.didHaveMemoryPressure();
    expect(cache.currentSize, 0);
  });
}
