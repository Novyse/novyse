import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/ui/components/window/window_style.dart';

void main() {
  group('WindowDefaults', () {
    test('defines the initial and minimum window sizes', () {
      expect(WindowDefaults.initialSize, const Size(1280, 720));
      expect(WindowDefaults.minimumSize, const Size(360, 600));
      expect(WindowDefaults.logoAsset, endsWith('.png'));
      expect(WindowDefaults.trayIconAsset, endsWith('.png'));
    });
  });

  group('WindowChromeStyle', () {
    test('exposes the same chrome on every desktop OS', () {
      expect(WindowChromeStyle.windows.titleBarHeight, 40);
      expect(WindowChromeStyle.macos.titleBarHeight, 40);
      expect(WindowChromeStyle.linux.titleBarHeight, 40);
      expect(WindowChromeStyle.windows.buttonWidth, 46);
      expect(WindowChromeStyle.macos.buttonHeight, 40);
    });

    test('resolve returns a style for the current OS', () {
      final style = WindowChromeStyle.resolve();

      expect(style.titleBarHeight, greaterThan(0));
      expect(style.resizeEdgeSize, greaterThan(style.resizeSideEdgeSize));
      expect(style.resizeSideEdgeSize, 2);
      expect(style.iconOpacity, 0.85);
      expect(style.hoverBackgroundAlpha, 0.12);
    });

    test('copyWith replaces only the supplied values', () {
      const base = WindowChromeStyle.windows;
      final copy = base.copyWith(
        titleBarHeight: 64,
        iconOpacity: 0.5,
      );

      expect(copy.titleBarHeight, 64);
      expect(copy.iconOpacity, 0.5);
      expect(copy.buttonWidth, base.buttonWidth);
      expect(copy.closeHoverColor, base.closeHoverColor);
    });
  });

  group('WindowChromeColors.fromScheme', () {
    test('derives the colors and opacities from the scheme', () {
      final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF0F6FFF));
      final colors = WindowChromeColors.fromScheme(
        scheme,
        WindowChromeStyle.windows,
      );

      expect(colors.titleBarBackground, scheme.surface);
      expect(colors.logoFallbackColor, scheme.primary);
      expect(colors.iconColor.a, closeTo(0.85, 0.01));
      expect(colors.buttonHoverBackground.a, closeTo(0.12, 0.01));
    });
  });

  group('WindowButtonStyle', () {
    test('exposes the window control icons', () {
      expect(WindowButtonStyle.minimizeIcon, isNotEmpty);
      expect(WindowButtonStyle.maximizeIcon, isNotEmpty);
      expect(WindowButtonStyle.restoreIcon, isNotEmpty);
      expect(WindowButtonStyle.closeIcon, isNotEmpty);
      expect(WindowButtonStyle.logoFallbackIcon, isNotEmpty);
    });

    test('reads the localized tooltips', () {
      final l10n = lookupAppL10n(const Locale('en'));

      expect(WindowButtonStyle.minimizeTooltip(l10n), l10n.windowMinimize);
      expect(WindowButtonStyle.maximizeTooltip(l10n), l10n.windowMaximize);
      expect(WindowButtonStyle.restoreTooltip(l10n), l10n.windowRestore);
      expect(WindowButtonStyle.closeTooltip(l10n), l10n.windowClose);
    });
  });

  group('platform helpers', () {
    tearDown(() => debugOverridePlatform = null);

    test('desktop override reports the desktop platform', () {
      debugOverridePlatform = AppPlatform.desktop;

      expect(isDesktop, isTrue);
      expect(isMobile, isFalse);
      expect(isWeb, isFalse);
    });
  });
}
