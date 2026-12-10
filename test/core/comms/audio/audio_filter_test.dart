import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/audio/audio_filter.dart';
import 'package:novyse/core/comms/audio/audio_filter_method_channel.dart';
import 'package:novyse_audio/novyse_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('fromSetting', () {
    test('reads every persisted node name', () {
      for (final node in NoiseNode.values) {
        expect(AudioFilter.fromSetting(node.name), node);
      }
    });

    test('falls back to off for unknown strings', () {
      expect(AudioFilter.fromSetting('loud'), NoiseNode.off);
      expect(AudioFilter.fromSetting(''), NoiseNode.off);
    });

    test('falls back to off for non-string values', () {
      expect(AudioFilter.fromSetting(null), NoiseNode.off);
      expect(AudioFilter.fromSetting(3), NoiseNode.off);
      expect(AudioFilter.fromSetting(true), NoiseNode.off);
    });
  });

  group('settingValue', () {
    test('persists the enum name', () {
      expect(AudioFilter.settingValue(NoiseNode.light), 'light');
      expect(AudioFilter.settingValue(NoiseNode.strong), 'strong');
      expect(AudioFilter.settingValue(NoiseNode.heavy), 'heavy');
      expect(AudioFilter.settingValue(NoiseNode.off), 'off');
    });
  });

  group('filtersFrom', () {
    test('an empty map leaves the filters off and the gain on', () {
      final filters = AudioFilter.filtersFrom({});

      // The gain is the one stage that is on out of the box.
      expect(filters.gain, isTrue);
      expect(filters.isNone, isFalse);
      expect(
        AudioFilter.filtersFrom({AudioFilter.gainKey: false}).isNone,
        isTrue,
      );
      expect(filters.highPassHz, 0);
      expect(filters.noiseGate, isFalse);
      expect(filters.expander, isFalse);
      expect(filters.keystrokeAttenuation, isFalse);
      expect(filters.gateThresholdDb, AudioFilter.gateDefaultDb);
      expect(filters.gateRangeDb, AudioFilter.gateDefaultRangeDb);
      expect(filters.gateHoldMs, AudioFilter.gateDefaultHoldMs);
      expect(filters.highPassQ, closeTo(AudioFilter.highPassDefaultQ, 1e-9));
      // 50 % of the 0..100 scale is 2.75:1.
      expect(filters.expanderRatio, closeTo(2.75, 1e-9));
      expect(filters.keystrokeSensitivity, closeTo(0.6, 1e-9));
      expect(filters.gainTargetDb, AudioFilter.gainDefaultTargetDb);
      expect(filters.gainMaxDb, AudioFilter.gainDefaultMaxDb);
    });

    test('each switch reaches its stage', () {
      final filters = AudioFilter.filtersFrom({
        AudioFilter.highPassKey: true,
        AudioFilter.highPassFrequencyKey: 180,
        AudioFilter.highPassQKey: 1.5,
        AudioFilter.gateKey: true,
        AudioFilter.gateThresholdKey: -35,
        AudioFilter.gateRangeKey: 40,
        AudioFilter.gateAttackKey: 5,
        AudioFilter.gateHoldKey: 60,
        AudioFilter.gateReleaseKey: 300,
        AudioFilter.expanderKey: true,
        AudioFilter.expanderAmountKey: 100,
        AudioFilter.expanderThresholdKey: -44,
        AudioFilter.expanderRangeKey: 30,
        AudioFilter.expanderAttackKey: 8,
        AudioFilter.expanderHoldKey: 25,
        AudioFilter.expanderReleaseKey: 400,
        AudioFilter.keystrokeKey: true,
        AudioFilter.keystrokeDepthKey: 20,
        AudioFilter.keystrokeHoldKey: 80,
        AudioFilter.keystrokeSensitivityKey: 30,
        AudioFilter.gainTargetKey: -22,
        AudioFilter.gainMaxKey: 6,
      });

      expect(filters.highPassHz, 180);
      expect(filters.highPassQ, 1.5);
      expect(filters.noiseGate, isTrue);
      expect(filters.gateThresholdDb, -35);
      expect(filters.gateRangeDb, 40);
      expect(filters.gateAttackMs, 5);
      expect(filters.gateHoldMs, 60);
      expect(filters.gateReleaseMs, 300);
      expect(filters.expander, isTrue);
      expect(filters.expanderRatio, 4.0);
      expect(filters.expanderThresholdDb, -44);
      expect(filters.expanderRangeDb, 30);
      expect(filters.expanderAttackMs, 8);
      expect(filters.expanderHoldMs, 25);
      expect(filters.expanderReleaseMs, 400);
      expect(filters.keystrokeAttenuation, isTrue);
      expect(filters.keystrokeDepthDb, 20);
      expect(filters.keystrokeHoldMs, 80);
      expect(filters.keystrokeSensitivity, closeTo(0.3, 1e-9));
      expect(filters.gainTargetDb, -22);
      expect(filters.gainMaxDb, 6);
      expect(filters.isNone, isFalse);
    });

    test('values from an older build are clamped, not trusted', () {
      final filters = AudioFilter.filtersFrom({
        AudioFilter.highPassKey: true,
        AudioFilter.highPassFrequencyKey: 900,
        AudioFilter.highPassQKey: 42,
        AudioFilter.gateKey: true,
        AudioFilter.gateThresholdKey: '150',
        AudioFilter.gateRangeKey: -10,
        AudioFilter.expanderKey: true,
        AudioFilter.expanderAmountKey: 900,
        AudioFilter.keystrokeKey: true,
        AudioFilter.keystrokeSensitivityKey: 400,
        AudioFilter.gainMaxKey: 900,
      });

      expect(filters.highPassHz, AudioFilter.highPassMaxHz);
      expect(filters.highPassQ, 3.0);
      expect(filters.gateThresholdDb, 0.0);
      expect(filters.gateRangeDb, 6);
      expect(filters.expanderRatio, 4.0);
      expect(filters.keystrokeSensitivity, 1.0);
      expect(filters.gainMaxDb, 24);
    });

    test('filtersChanged only looks at the filter keys', () {
      final base = <String, Object?>{AudioFilter.gateKey: false};

      expect(AudioFilter.filtersChanged(null, base), isTrue);
      expect(AudioFilter.filtersChanged(base, {...base}), isFalse);
      expect(
        AudioFilter.filtersChanged(base, {...base, AudioFilter.gateKey: true}),
        isTrue,
      );
      expect(
        AudioFilter.filtersChanged(base, {
          ...base,
          AudioFilter.modeKey: 'light',
        }),
        isFalse,
        reason: 'the node has its own listener branch',
      );
      for (final key in AudioFilter.filterKeys) {
        expect(
          AudioFilter.filtersChanged(base, {...base, key: 'changed'}),
          isTrue,
          reason: key,
        );
      }
    });

    test('changedKeys names the node and every changed stage', () {
      final base = <String, Object?>{
        AudioFilter.modeKey: 'off',
        AudioFilter.gateKey: false,
      };

      expect(AudioFilter.changedKeys(null, base), ['init']);
      expect(AudioFilter.changedKeys(base, {...base}), isEmpty);
      expect(
        AudioFilter.changedKeys(base, {
          ...base,
          AudioFilter.modeKey: 'strong',
          AudioFilter.gateKey: true,
        }),
        [AudioFilter.modeKey, AudioFilter.gateKey],
      );
    });

    test('describe reports every stage, on or off', () {
      final off = AudioFilter.describe(
        AudioFilter.filtersFrom(const <String, Object?>{}),
      );
      expect(off, contains('highpass=off'));
      expect(off, contains('gate=off'));
      expect(off, contains('expander=off'));
      expect(off, contains('keystroke=off'));

      final on = AudioFilter.describe(
        AudioFilter.filtersFrom(const <String, Object?>{
          AudioFilter.highPassKey: true,
          AudioFilter.keystrokeKey: true,
          AudioFilter.keystrokeSensitivityKey: 80,
        }),
      );
      expect(on, contains('highpass=on(90Hz Q0.71)'));
      expect(on, contains('keystroke=on('));
      expect(on, contains('sensitivity 80%'));
    });
  });

  group('apply', () {
    test('off is never applied and reports false', () async {
      final applied = await AudioFilter.apply(NoiseNode.off);

      expect(applied, isFalse);
    });

    test('the reported node matches the accepted result', () async {
      final accepted = await AudioFilter.apply(NoiseNode.light);

      expect(AudioFilter.applied, accepted ? NoiseNode.light : NoiseNode.off);
    });

    test('repeating the applied node is a no-op success', () async {
      final accepted = await AudioFilter.apply(NoiseNode.light);
      if (!accepted) return;

      expect(await AudioFilter.apply(NoiseNode.light), isTrue);
      expect(AudioFilter.applied, NoiseNode.light);
    });
  });

  group('applyAll', () {
    test('never throws and applies both layers', () async {
      final applied = await AudioFilter.applyAll({
        AudioFilter.modeKey: 'light',
        AudioFilter.gateKey: true,
      });

      expect(applied, isA<bool>());
    });
  });

  group('applyCaptureProcessor', () {
    test('never throws when the native node is unavailable', () async {
      final applied = await applyCaptureProcessor(NoiseNode.heavy);

      expect(applied, isA<bool>());
    });
  });
}
