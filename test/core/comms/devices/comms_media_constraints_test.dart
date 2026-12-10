import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/devices/comms_media_constraints.dart';

void main() {
  group('CommsMediaConstraints', () {
    test('readBool and readString', () {
      final s = <String, Object?>{'b': true, 'str': 'x', 'empty': ''};
      expect(CommsMediaConstraints.readBool(s, 'b', false), isTrue);
      expect(CommsMediaConstraints.readBool(s, 'missing', true), isTrue);
      expect(CommsMediaConstraints.readString(s, 'str', 'fb'), 'x');
      expect(CommsMediaConstraints.readString(s, 'empty', 'fb'), 'fb');
      expect(CommsMediaConstraints.readString(s, 'missing', 'fb'), 'fb');
    });

    test('normalizeQualityId falls back on unknown', () {
      expect(
        CommsMediaConstraints.normalizeQualityId('nope'),
        CommsMediaConstraints.defaultVideoQuality,
      );
      expect(
        CommsMediaConstraints.normalizeQualityId(CommsMediaConstraints.video720p),
        CommsMediaConstraints.video720p,
      );
    });

    test('resolveVideoQuality clamps 4k to 2k', () {
      expect(
        CommsMediaConstraints.resolveVideoQuality(CommsMediaConstraints.video4k),
        CommsMediaConstraints.video2k,
      );
    });

    test('dimensionsFor returns dimensions for every quality', () {
      for (final q in [
        CommsMediaConstraints.video240p,
        CommsMediaConstraints.video360p,
        CommsMediaConstraints.video480p,
        CommsMediaConstraints.video720p,
        CommsMediaConstraints.video1080p,
        CommsMediaConstraints.video2k,
        CommsMediaConstraints.video4k,
      ]) {
        expect(CommsMediaConstraints.dimensionsFor(q), isNotNull);
      }
    });

    test('bitrateFor scales with fps', () {
      final at30 = CommsMediaConstraints.bitrateFor(
        CommsMediaConstraints.video1080p,
        30,
      );
      final at60 = CommsMediaConstraints.bitrateFor(
        CommsMediaConstraints.video1080p,
        60,
      );
      expect(at60, greaterThan(at30));
    });

    test('resolveVideoFps maps known ids and defaults', () {
      expect(
        CommsMediaConstraints.resolveVideoFps('q', CommsMediaConstraints.fps30),
        30,
      );
      expect(
        CommsMediaConstraints.resolveVideoFps('q', 'nope'),
        60,
      );
    });

    test('resolveShareMode maps legacy aliases', () {
      expect(
        CommsMediaConstraints.resolveShareMode('fluid_60'),
        CommsMediaConstraints.shareSmooth,
      );
      expect(
        CommsMediaConstraints.resolveShareMode('clarity'),
        CommsMediaConstraints.shareText,
      );
    });

    test('simulcastSubLayersFor returns medium/low pair', () {
      final (med, low) = CommsMediaConstraints.simulcastSubLayersFor(
        CommsMediaConstraints.video1080p,
      );
      expect(med, CommsMediaConstraints.video720p);
      expect(low, CommsMediaConstraints.video480p);
    });

    test('clampQualityToResolution clamps down', () {
      expect(
        CommsMediaConstraints.clampQualityToResolution(
          CommsMediaConstraints.video1080p,
          800,
          600,
        ),
        CommsMediaConstraints.video480p,
      );
      expect(
        CommsMediaConstraints.clampQualityToResolution(
          CommsMediaConstraints.video1080p,
          1920,
          1080,
        ),
        CommsMediaConstraints.video1080p,
      );
    });

    test('resolveVideoParams and shareParamsFor produce params', () {
      final vp = CommsMediaConstraints.resolveVideoParams(
        CommsMediaConstraints.video720p,
        CommsMediaConstraints.fps60,
      );
      expect(vp.encoding!.maxFramerate, 60);
      final sp = CommsMediaConstraints.shareParamsFor(
        CommsMediaConstraints.video720p,
        60,
        maxBitrateKbps: 3000,
      );
      expect(sp.encoding!.maxBitrate, 3000 * 1000);
    });
  });
}
