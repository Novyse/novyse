import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/plugins/plugin_theme.dart';

final _hexColor = RegExp(r'^#[0-9A-F]{6}$');

void main() {
  group('pluginThemePayload', () {
    test('uses the explicit dark theme mode', () {
      final payload = pluginThemePayload(
        {'appearance.themeMode': 'dark'},
        Brightness.light,
      );

      expect(payload['theme'], 'dark');
    });

    test('follows the platform brightness in system mode', () {
      expect(
        pluginThemePayload(
          {'appearance.themeMode': 'system'},
          Brightness.dark,
        )['theme'],
        'dark',
      );
      expect(
        pluginThemePayload(
          {},
          Brightness.light,
        )['theme'],
        'light',
      );
    });

    test('emits 15 hex colors and an rgba tint', () {
      final payload = pluginThemePayload(const {}, Brightness.light);
      final colors = payload['themeColors']! as List<Object?>;

      expect(colors, hasLength(15));
      for (final color in colors.take(10)) {
        expect(color, isA<String>());
        expect(_hexColor.hasMatch(color! as String), isTrue, reason: '$color');
      }
      expect(
        colors[10],
        matches(RegExp(r'^rgba\(\d+, \d+, \d+, 0\.16\)$')),
      );
      for (final color in colors.skip(11)) {
        expect(_hexColor.hasMatch(color! as String), isTrue);
      }
    });

    test('emits the corner radii in pixels', () {
      final payload = pluginThemePayload(const {}, Brightness.light);
      final radii = payload['themeRadii']! as Map<String, Object?>;

      expect(radii.keys, containsAll(['sm', 'md', 'lg']));
      expect(radii['sm'], isA<num>());
      expect(radii['md'], isA<num>());
      expect(radii['lg'], isA<num>());
      expect(
        (radii['sm']! as num) < (radii['md']! as num),
        isTrue,
      );
      expect(
        (radii['md']! as num) < (radii['lg']! as num),
        isTrue,
      );
    });

    test('changes when the theme mode changes', () {
      final light = pluginThemePayload(
        {'appearance.themeMode': 'light'},
        Brightness.light,
      );
      final dark = pluginThemePayload(
        {'appearance.themeMode': 'dark'},
        Brightness.light,
      );

      expect(
        pluginThemeSignature(light),
        isNot(pluginThemeSignature(dark)),
      );
    });
  });

  group('pluginThemeSignature', () {
    test('is stable for equal payloads', () {
      final first = pluginThemePayload(const {}, Brightness.dark);
      final second = pluginThemePayload(const {}, Brightness.dark);

      expect(
        pluginThemeSignature(first),
        pluginThemeSignature(second),
      );
    });

    test('tolerates missing colors and radii', () {
      expect(pluginThemeSignature(const {}), 'null||');
      expect(
        pluginThemeSignature(const {'theme': 'dark', 'themeColors': 'nope'}),
        'dark||',
      );
    });

    test('includes the radii when present', () {
      final payload = pluginThemePayload(const {}, Brightness.light);

      expect(pluginThemeSignature(payload), contains('|'));
      expect(
        pluginThemeSignature(payload).split('|').last.split(','),
        hasLength(3),
      );
    });
  });

  group('fallbackPluginThemeColors', () {
    test('is a complete light palette', () {
      expect(fallbackPluginThemeColors, hasLength(15));
      expect(
        fallbackPluginThemeColors
            .take(10)
            .every((c) => _hexColor.hasMatch(c)),
        isTrue,
      );
    });
  });
}
