import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/devices/screen_share_preset.dart';
import 'package:novyse/core/l10n/l10n.dart';

void main() {
  final l10n = lookupAppL10n(const Locale('en'));

  group('ScreenSharePreset.fromId', () {
    test('resolves every current id', () {
      expect(ScreenSharePreset.fromId('smooth'), ScreenSharePreset.smooth);
      expect(ScreenSharePreset.fromId('text'), ScreenSharePreset.text);
      expect(ScreenSharePreset.fromId('gaming'), ScreenSharePreset.gaming);
      expect(ScreenSharePreset.fromId('custom'), ScreenSharePreset.custom);
    });

    test('resolves legacy ids', () {
      expect(ScreenSharePreset.fromId('fluid_60'), ScreenSharePreset.smooth);
      expect(ScreenSharePreset.fromId('clarity'), ScreenSharePreset.text);
    });

    test('defaults to smooth for null and unknown ids', () {
      expect(ScreenSharePreset.fromId(null), ScreenSharePreset.smooth);
      expect(ScreenSharePreset.fromId('nope'), ScreenSharePreset.smooth);
    });
  });

  group('preset metadata', () {
    test('exposes the frame rate and bitrate budgets', () {
      expect(ScreenSharePreset.smooth.fps, 60);
      expect(ScreenSharePreset.text.fps, 5);
      expect(ScreenSharePreset.gaming.fps, 120);
      expect(ScreenSharePreset.gaming.quality, '720p');
      expect(ScreenSharePreset.smooth.defaultBitrateKbps, 4000);
      expect(ScreenSharePreset.gaming.maxBitrateKbps, 10000);
    });

    test('only custom is flagged custom', () {
      expect(ScreenSharePreset.custom.isCustom, isTrue);
      expect(ScreenSharePreset.smooth.isCustom, isFalse);
    });

    test('gaming hides the cursor, the others show it', () {
      expect(ScreenSharePreset.gaming.showCursor, isFalse);
      expect(ScreenSharePreset.smooth.showCursor, isTrue);
    });

    test('lists every selectable id', () {
      expect(
        ScreenSharePreset.ids,
        ['smooth', 'text', 'gaming', 'custom'],
      );
    });
  });

  group('videoParameters', () {
    test('converts the bitrate budget to bits per second', () {
      final params = ScreenSharePreset.gaming.videoParameters;

      expect(params.encoding?.maxBitrate, 10000000);
      expect(params.encoding?.maxFramerate, 120);
      expect(params.dimensions.width, 1280);
      expect(params.dimensions.height, 720);
    });

    test('uses the 1080p dimensions for full-quality presets', () {
      final params = ScreenSharePreset.smooth.videoParameters;

      expect(params.dimensions.width, 1920);
      expect(params.dimensions.height, 1080);
      expect(params.encoding?.maxBitrate, 10000000);
    });
  });

  group('label', () {
    test('returns the localized preset name', () {
      expect(
        ScreenSharePreset.smooth.label(l10n),
        l10n.settingsOptionShareQualitySmoothLabel,
      );
      expect(
        ScreenSharePreset.text.label(l10n),
        l10n.settingsOptionShareQualityTextLabel,
      );
      expect(
        ScreenSharePreset.gaming.label(l10n),
        l10n.settingsOptionShareQualityGamingLabel,
      );
      expect(
        ScreenSharePreset.custom.label(l10n),
        l10n.settingsOptionShareQualityCustomLabel,
      );
    });
  });
}
