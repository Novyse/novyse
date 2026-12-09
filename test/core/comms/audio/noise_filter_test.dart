import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/audio/noise_filter.dart';
import 'package:novyse/core/comms/audio/noise_filter_method_channel.dart';
import 'package:novyse_audio/novyse_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('fromSetting', () {
    test('reads every persisted node name', () {
      for (final node in NoiseNode.values) {
        expect(NoiseFilter.fromSetting(node.name), node);
      }
    });

    test('falls back to off for unknown strings', () {
      expect(NoiseFilter.fromSetting('loud'), NoiseNode.off);
      expect(NoiseFilter.fromSetting(''), NoiseNode.off);
    });

    test('falls back to off for non-string values', () {
      expect(NoiseFilter.fromSetting(null), NoiseNode.off);
      expect(NoiseFilter.fromSetting(3), NoiseNode.off);
      expect(NoiseFilter.fromSetting(true), NoiseNode.off);
    });
  });

  group('settingValue', () {
    test('persists the enum name', () {
      expect(NoiseFilter.settingValue(NoiseNode.light), 'light');
      expect(NoiseFilter.settingValue(NoiseNode.strong), 'strong');
      expect(NoiseFilter.settingValue(NoiseNode.heavy), 'heavy');
      expect(NoiseFilter.settingValue(NoiseNode.off), 'off');
    });
  });

  group('apply', () {
    test('off is never applied and reports false', () async {
      final applied = await NoiseFilter.apply(NoiseNode.off);

      expect(applied, isFalse);
    });

    test('the reported node matches the accepted result', () async {
      final accepted = await NoiseFilter.apply(NoiseNode.light);

      expect(NoiseFilter.applied, accepted ? NoiseNode.light : NoiseNode.off);
    });

    test('repeating the applied node is a no-op success', () async {
      final accepted = await NoiseFilter.apply(NoiseNode.light);
      if (!accepted) return;

      expect(await NoiseFilter.apply(NoiseNode.light), isTrue);
      expect(NoiseFilter.applied, NoiseNode.light);
    });
  });

  group('applyCaptureProcessor', () {
    test('never throws when the native node is unavailable', () async {
      final applied = await applyCaptureProcessor(NoiseNode.heavy);

      expect(applied, isA<bool>());
    });
  });
}
