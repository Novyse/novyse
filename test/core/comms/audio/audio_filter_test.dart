import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/audio/audio_filter.dart';
import 'package:novyse_audio/novyse_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AudioFilter', () {
    test('fromSetting and settingValue round-trip', () {
      for (final node in NoiseNode.values) {
        expect(AudioFilter.fromSetting(node.name), node);
      }
      expect(AudioFilter.fromSetting('nope'), NoiseNode.off);
      expect(AudioFilter.fromSetting(42), NoiseNode.off);
      expect(AudioFilter.settingValue(NoiseNode.off), NoiseNode.off.name);
    });

    test('filtersChanged detects differences', () {
      final a = <String, Object?>{AudioFilter.highPassKey: true};
      final b = <String, Object?>{AudioFilter.highPassKey: false};
      expect(AudioFilter.filtersChanged(null, b), isTrue);
      expect(AudioFilter.filtersChanged(a, a), isFalse);
      expect(AudioFilter.filtersChanged(a, b), isTrue);
    });

    test('changedKeys returns init for null previous', () {
      expect(
        AudioFilter.changedKeys(null, const {}),
        const ['init'],
      );
    });

    test('changedKeys lists changed filter keys', () {
      final prev = <String, Object?>{AudioFilter.modeKey: 'off'};
      final next = <String, Object?>{AudioFilter.modeKey: 'on'};
      final keys = AudioFilter.changedKeys(prev, next);
      expect(keys, contains(AudioFilter.modeKey));
    });

    test('filtersFrom builds a filters object', () {
      final filters = AudioFilter.filtersFrom(const {
        AudioFilter.gateKey: true,
        AudioFilter.expanderKey: true,
        AudioFilter.keystrokeKey: true,
        AudioFilter.gainKey: true,
        AudioFilter.highPassKey: true,
      });
      expect(filters.noiseGate, isTrue);
      expect(filters.expander, isTrue);
      expect(filters.keystrokeAttenuation, isTrue);
      expect(filters.gain, isTrue);
      expect(filters.highPassHz, greaterThan(0));
    });

    test('describe returns a non-empty string', () {
      final filters = AudioFilter.filtersFrom(const {});
      expect(AudioFilter.describe(filters), isNotEmpty);
    });

    test('describe lists every enabled stage with its parameters', () {
      final filters = AudioFilter.filtersFrom(const {
        AudioFilter.highPassKey: true,
        AudioFilter.highPassFrequencyKey: 90,
        AudioFilter.highPassQKey: 0.9,
        AudioFilter.gateKey: true,
        AudioFilter.expanderKey: true,
        AudioFilter.keystrokeKey: true,
        AudioFilter.gainKey: true,
      });

      final text = AudioFilter.describe(filters);
      expect(text, contains('highpass=on('));
      expect(text, contains('gate=on('));
      expect(text, contains('expander=on('));
      expect(text, contains('keystroke=on('));
      expect(text, contains('gain=on('));
    });

    test('apply is idempotent and applyAll composes node and filters', () async {
      final enabled = NoiseNode.values.firstWhere((n) => n != NoiseNode.off);

      expect(AudioFilter.applied, NoiseNode.off);
      expect(await AudioFilter.apply(NoiseNode.off), isFalse);
      expect(await AudioFilter.apply(enabled), isFalse);
      expect(AudioFilter.applied, NoiseNode.off);
      expect(
        await AudioFilter.applyAll(const {
          AudioFilter.modeKey: 'low',
          AudioFilter.gateKey: true,
          AudioFilter.highPassKey: true,
        }),
        isFalse,
      );
    });
  });
}
