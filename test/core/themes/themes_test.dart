import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/themes/themes.dart';

void main() {
  group('AppPalette', () {
    test('resolves every preset by id', () {
      expect(AppPalette.byId('novyse'), AppPalette.novyse);
      expect(AppPalette.byId('forest'), AppPalette.forest);
      expect(AppPalette.byId('sunset'), AppPalette.sunset);
      expect(AppPalette.byId('iris'), AppPalette.iris);
    });

    test('falls back to novyse for unknown and null ids', () {
      expect(AppPalette.byId('nope'), AppPalette.novyse);
      expect(AppPalette.byId(null), AppPalette.novyse);
    });

    test('builds a custom palette from a seed', () {
      final custom = AppPalette.custom(const Color(0xFF112233));

      expect(custom.id, AppPalette.customId);
      expect(custom.seed, const Color(0xFF112233));
    });
  });

  group('colorFromStored', () {
    test('parses ints and numeric strings', () {
      expect(colorFromStored(0xFF112233), const Color(0xFF112233));
      expect(colorFromStored('4279374387'), isNotNull);
      expect(colorFromStored('${0xFF112233}'), const Color(0xFF112233));
    });

    test('rejects invalid values', () {
      expect(colorFromStored(null), isNull);
      expect(colorFromStored('abc'), isNull);
      expect(colorFromStored(1.5), isNull);
    });
  });

  group('paletteFromSettings', () {
    test('resolves a preset id', () {
      expect(
        paletteFromSettings({'appearance.palette': 'forest'}),
        AppPalette.forest,
      );
    });

    test('resolves a stored custom seed', () {
      final palette = paletteFromSettings({
        'appearance.palette': 'custom',
        'appearance.customSeed': 0xFF445566,
      });

      expect(palette.id, AppPalette.customId);
      expect(palette.seed, const Color(0xFF445566));
    });

    test('falls back to novyse without a usable custom seed', () {
      expect(
        paletteFromSettings({'appearance.palette': 'custom'}),
        AppPalette.novyse,
      );
      expect(
        paletteFromSettings({
          'appearance.palette': 'custom',
          'appearance.customSeed': 'nope',
        }),
        AppPalette.novyse,
      );
    });
  });

  group('themeModeFromSetting', () {
    test('maps the known modes', () {
      expect(themeModeFromSetting('light'), ThemeMode.light);
      expect(themeModeFromSetting('dark'), ThemeMode.dark);
    });

    test('defaults to system', () {
      expect(themeModeFromSetting('system'), ThemeMode.system);
      expect(themeModeFromSetting(null), ThemeMode.system);
      expect(themeModeFromSetting(42), ThemeMode.system);
    });
  });

  group('surfaceFromSetting', () {
    test('maps the known treatments', () {
      expect(surfaceFromSetting('amoled'), SurfaceTreatment.amoled);
      expect(
        surfaceFromSetting('amoled_extreme'),
        SurfaceTreatment.amoledExtreme,
      );
    });

    test('defaults to standard', () {
      expect(surfaceFromSetting(null), SurfaceTreatment.standard);
      expect(surfaceFromSetting('nope'), SurfaceTreatment.standard);
    });
  });

  group('AppTheme.build', () {
    test('builds a light theme with the brand tint', () {
      final theme = AppTheme.build(
        brightness: Brightness.light,
        palette: AppPalette.novyse,
        surface: SurfaceTreatment.standard,
      );

      expect(theme.brightness, Brightness.light);
      expect(theme.useMaterial3, isTrue);
      expect(theme.colorScheme.primary, AppPalette.novyse.seed);
      expect(theme.scaffoldBackgroundColor, theme.colorScheme.surface);
      expect(
        theme.extension<AppStatusColors>(),
        AppStatusColors.fallback,
      );
      expect(theme.appBarTheme.surfaceTintColor, Colors.transparent);
      expect(theme.inputDecorationTheme.filled, isTrue);
      expect(theme.cardTheme.elevation, 0);
      expect(theme.bottomSheetTheme.elevation, 0);
      expect(theme.dialogTheme.elevation, 0);
    });

    test('builds a dark theme that is not pure black by default', () {
      final theme = AppTheme.build(
        brightness: Brightness.dark,
        palette: AppPalette.iris,
        surface: SurfaceTreatment.standard,
      );

      expect(theme.brightness, Brightness.dark);
      expect(theme.colorScheme.surface, isNot(const Color(0xFF000000)));
      expect(theme.colorScheme.primary, isNot(AppPalette.iris.seed));
    });

    test('keeps light surfaces when amoled is requested', () {
      final theme = AppTheme.build(
        brightness: Brightness.light,
        palette: AppPalette.novyse,
        surface: SurfaceTreatment.amoled,
      );

      expect(theme.colorScheme.surface, isNot(const Color(0xFF000000)));
    });

    test('applies the amoled treatment to the dark surfaces', () {
      final theme = AppTheme.build(
        brightness: Brightness.dark,
        palette: AppPalette.novyse,
        surface: SurfaceTreatment.amoled,
      );
      final scheme = theme.colorScheme;

      expect(scheme.surface, const Color(0xFF000000));
      expect(scheme.surfaceDim, const Color(0xFF000000));
      expect(scheme.surfaceContainerLowest, const Color(0xFF000000));
      expect(scheme.surfaceContainerLow, const Color(0xFF0C0C0C));
      expect(scheme.surfaceContainer, const Color(0xFF121212));
      expect(scheme.surfaceContainerHigh, const Color(0xFF1A1A1A));
      expect(scheme.surfaceContainerHighest, const Color(0xFF222222));
    });

    test('applies the extreme amoled treatment', () {
      final theme = AppTheme.build(
        brightness: Brightness.dark,
        palette: AppPalette.novyse,
        surface: SurfaceTreatment.amoledExtreme,
      );
      final scheme = theme.colorScheme;

      expect(scheme.surface, const Color(0xFF000000));
      expect(scheme.surfaceContainerHighest, const Color(0xFF0A0A0A));
      expect(scheme.outline, const Color(0xFF2C2C2C));
      expect(scheme.outlineVariant, const Color(0xFF1A1A1A));
    });

    test('exposes the page transitions for every platform', () {
      final builders = AppTheme.pageTransitionsTheme.builders;

      expect(
        builders.keys,
        containsAll([
          TargetPlatform.android,
          TargetPlatform.iOS,
          TargetPlatform.macOS,
          TargetPlatform.linux,
          TargetPlatform.windows,
        ]),
      );
    });
  });

  group('AppStatusColors', () {
    test('exposes the fixed status palette', () {
      const colors = AppStatusColors.fallback;

      expect(colors.success, AppColors.success);
      expect(colors.warning, AppColors.warning);
      expect(colors.danger, AppColors.danger);
      expect(colors.info, AppColors.info);
    });

    test('copyWith replaces only the supplied colors', () {
      const base = AppStatusColors.fallback;
      final copy = base.copyWith(success: const Color(0xFF00FF00));

      expect(copy.success, const Color(0xFF00FF00));
      expect(copy.warning, base.warning);
      expect(copy.danger, base.danger);
      expect(copy.info, base.info);
    });

    test('lerp returns itself against null', () {
      const base = AppStatusColors.fallback;

      expect(base.lerp(null, 0.5), same(base));
    });

    test('lerp interpolates every color', () {
      const base = AppStatusColors.fallback;
      final other = base.copyWith(success: Colors.black);
      final half = base.lerp(other, 0.5);

      expect(half.success, isNot(base.success));
      expect(half.success, isNot(other.success));
      expect(half.warning, base.warning);
    });
  });
}
