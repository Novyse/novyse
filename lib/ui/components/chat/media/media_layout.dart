import 'package:material_ui/material_ui.dart';

/// Sizing rules for one chat media bubble (image or video).
class MediaLayout {
  const MediaLayout({
    required this.maxWidth,
    required this.maxHeight,
    this.width,
    this.height,
    this.aspectRatio,
    required this.fallbackAspect,
  });

  final double maxWidth;
  final double maxHeight;
  final int? width;
  final int? height;
  final double? aspectRatio;
  final double fallbackAspect;

  /// Maximum bubble media width, leaving room for avatar and margins.
  double capWidth(BuildContext context) {
    return (MediaQuery.sizeOf(context).width * 0.6 - 32).clamp(120.0, maxWidth);
  }

  /// Width of a single media box, scaled down to fit when metadata exists.
  double boxWidth(BuildContext context) {
    final w = width;
    final h = height;
    if (w != null && h != null && h > 0) {
      final cap = capWidth(context);
      final wScale = cap / w;
      final hScale = maxHeight / h;
      final scale = [1.0, wScale, hScale].reduce((a, b) => a < b ? a : b);
      return w * scale;
    }
    return capWidth(context);
  }

  /// Aspect ratio from explicit metadata, if available.
  double? get metadataAspect {
    if (aspectRatio != null) return aspectRatio;
    final w = width;
    final h = height;
    if (w != null && h != null && h > 0) {
      return w / h;
    }
    return null;
  }

  /// Aspect ratio for the bubble: metadata, then [resolvedAspect], then the
  /// fallback.
  double effectiveAspect([double? resolvedAspect]) =>
      metadataAspect ?? resolvedAspect ?? fallbackAspect;

  /// Aspect ratio used inside a two-column media grid.
  double gridAspect([double? resolvedAspect]) =>
      effectiveAspect(resolvedAspect).clamp(0.5, 2.0);
}
