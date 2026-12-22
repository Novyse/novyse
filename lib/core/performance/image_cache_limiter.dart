import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Bounds the in-memory image cache to keep RAM under control on all devices.
///
/// Flutter defaults to 100 MiB / 1000 images. Mobile uses a smaller budget;
/// desktop keeps the default budget. On memory pressure the cache is trimmed.
class ImageCacheLimiter with WidgetsBindingObserver {
  ImageCacheLimiter._();

  static final ImageCacheLimiter instance = ImageCacheLimiter._();

  static const int mobileMaxSizeBytes = 48 * 1024 * 1024;
  static const int mobileMaxSize = 400;
  static const int desktopMaxSizeBytes = 100 * 1024 * 1024;
  static const int desktopMaxSize = 1000;

  bool _installed = false;

  bool get isInstalled => _installed;

  /// Applies cache limits for [platform] and starts listening for memory
  /// pressure events.
  void install({TargetPlatform? platform, ImageCache? cache}) {
    configure(platform: platform, cache: cache);
    if (_installed) return;
    _installed = true;
    WidgetsBinding.instance.addObserver(this);
  }

  /// Applies cache limits without touching the lifecycle observer.
  static void configure({TargetPlatform? platform, ImageCache? cache}) {
    final target = platform ?? defaultTargetPlatform;
    final imageCache = cache ?? PaintingBinding.instance.imageCache;
    final useMobileLimits =
        kIsWeb ||
        target == TargetPlatform.android ||
        target == TargetPlatform.iOS ||
        target == TargetPlatform.fuchsia;
    if (useMobileLimits) {
      imageCache.maximumSizeBytes = mobileMaxSizeBytes;
      imageCache.maximumSize = mobileMaxSize;
    } else {
      imageCache.maximumSizeBytes = desktopMaxSizeBytes;
      imageCache.maximumSize = desktopMaxSize;
    }
  }

  /// Drops cached and live images to reclaim memory.
  static void trim() {
    final imageCache = PaintingBinding.instance.imageCache;
    imageCache.clear();
    imageCache.clearLiveImages();
  }

  @override
  void didHaveMemoryPressure() {
    trim();
  }

  @visibleForTesting
  void uninstallForTesting() {
    if (!_installed) return;
    _installed = false;
    WidgetsBinding.instance.removeObserver(this);
  }
}
