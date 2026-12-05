import 'package:material_ui/material_ui.dart';

/// Frosted-glass blur that samples only pixels under the filter's layout bounds.
///
/// Unbounded backdrop blur averages neighboring pixels outside the clipped
/// region, so nearby UI bleeds into the glass. Bounded mode treats those
/// samples as transparent and normalizes the result — pair with [ClipRect] /
/// [ClipRRect] as usual.
ImageFilterConfig appBackdropBlur([double sigma = 18.0]) {
  return ImageFilterConfig.blur(
    sigmaX: sigma,
    sigmaY: sigma,
  );
}
