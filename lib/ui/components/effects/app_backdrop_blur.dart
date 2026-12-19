import 'package:material_ui/material_ui.dart';

/// frosted glass tokens.

abstract final class AppGlass {
  static const double sigma = 28.0;

  static const double saturation = 2.0;

  static const double fillOpacity = 0.76;

  static const double menuFillOpacity = 0.85;
}

ImageFilterConfig appBackdropBlur([double sigma = AppGlass.sigma]) {
  return ImageFilterConfig.compose(
    outer: ImageFilterConfig.blur(
      sigmaX: sigma,
      sigmaY: sigma,
      tileMode: TileMode.decal,
      bounded: true,
    ),
    inner: ImageFilterConfig(
      ColorFilter.matrix(_saturationMatrix(AppGlass.saturation)),
    ),
  );
}

/// Settings-row fill used over [appBackdropBlur].
///
/// [ColorScheme.surface] matches the page, so glass would disappear into
/// the background. Settings sections use [ColorScheme.surfaceContainerHighest].
Color appGlassFill(
  ColorScheme scheme, [
  double opacity = AppGlass.fillOpacity,
]) => scheme.surfaceContainerHighest.withValues(alpha: opacity);

/// Android [ColorMatrix.setSaturation] coefficients.
List<double> _saturationMatrix(double s) {
  const lumR = 0.213;
  const lumG = 0.715;
  const lumB = 0.072;
  final inv = 1 - s;
  return <double>[
    inv * lumR + s,
    inv * lumG,
    inv * lumB,
    0,
    0,
    inv * lumR,
    inv * lumG + s,
    inv * lumB,
    0,
    0,
    inv * lumR,
    inv * lumG,
    inv * lumB + s,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];
}
