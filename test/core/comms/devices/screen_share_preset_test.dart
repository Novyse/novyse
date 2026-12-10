import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/devices/screen_share_preset.dart';
import 'package:novyse/core/l10n/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppLocalizations l10n;

  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  group('ScreenSharePreset', () {
    test('fromId maps legacy aliases', () {
      expect(ScreenSharePreset.fromId('fluid_60'), ScreenSharePreset.smooth);
      expect(ScreenSharePreset.fromId('clarity'), ScreenSharePreset.text);
      expect(ScreenSharePreset.fromId('gaming'), ScreenSharePreset.gaming);
      expect(ScreenSharePreset.fromId('custom'), ScreenSharePreset.custom);
      expect(ScreenSharePreset.fromId(null), ScreenSharePreset.smooth);
      expect(ScreenSharePreset.fromId('nope'), ScreenSharePreset.smooth);
    });

    test('ids lists every value', () {
      expect(ScreenSharePreset.ids, hasLength(ScreenSharePreset.values.length));
    });

    test('label returns a non-empty localized string', () {
      for (final preset in ScreenSharePreset.values) {
        expect(preset.label(l10n), isNotEmpty);
      }
    });

    test('videoParameters carries the preset fps and dimensions', () {
      const p = ScreenSharePreset.gaming;
      expect(p.videoParameters.encoding!.maxFramerate, p.fps);
      expect(p.videoParameters.dimensions, p.dimensions);
    });
  });
}
